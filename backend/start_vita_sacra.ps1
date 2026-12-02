$ErrorActionPreference = 'Stop'

$backendRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$appRoot = Join-Path (Split-Path -Parent $backendRoot) 'vita_sacra_app'
$apiConfigPath = Join-Path $appRoot 'lib\config\api_config.dart'
$flutterLauncherPath = Join-Path $appRoot 'iniciar_flutter.ps1'
$serverProcess = $null
$tailscaleServeCreatedByScript = $false
$tailscaleServeCliPath = $null
$tailscaleServeDnsName = $null

function Get-ActiveLanAddress {
    $adaptadores = Get-NetAdapter -Physical -ErrorAction SilentlyContinue |
        Where-Object {
            $_.Status -eq 'Up' -and
            $_.HardwareInterface -and
            $_.Name -notmatch 'virtual|vpn|loopback|bluetooth|wsl|hyper-v|docker|vmware|virtualbox|tap|tun' -and
            $_.InterfaceDescription -notmatch 'virtual|vpn|loopback|bluetooth|wsl|hyper-v|docker|vmware|virtualbox|tap|tun'
        } |
        Sort-Object @{
            Expression = {
                if ($_.Name -match 'wi-?fi|wireless|wlan') { 0 }
                elseif ($_.Name -match 'ethernet') { 1 }
                else { 2 }
            }
        }

    foreach ($adaptador in $adaptadores) {
        $direcciones = Get-NetIPAddress `
            -InterfaceIndex $adaptador.ifIndex `
            -AddressFamily IPv4 `
            -ErrorAction SilentlyContinue |
            Where-Object {
                $_.AddressState -eq 'Preferred' -and
                $_.IPAddress -notmatch '^(0\.|127\.|169\.254\.|224\.|255\.)'
            }

        foreach ($direccion in $direcciones) {
            return [PSCustomObject]@{
                Nombre = $adaptador.Name
                IPv4 = $direccion.IPAddress
                Mac = $adaptador.MacAddress
                InterfaceIndex = $adaptador.ifIndex
            }
        }
    }

    return $null
}

function Get-UrlConfiguredInFile {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Path,
        [Parameter(Mandatory = $true)]
        [string]$Pattern
    )

    if (-not (Test-Path -LiteralPath $Path -PathType Leaf)) {
        Write-Warning "No se encontró el archivo esperado: $Path"
        return $null
    }

    $contenido = Get-Content -LiteralPath $Path -Raw
    $coincidencia = [regex]::Match($contenido, $Pattern)
    if ($coincidencia.Success) {
        return $coincidencia.Groups['url'].Value
    }

    return $null
}

function Get-TailscaleServeConfigState {
    param(
        [AllowNull()]
        [object]$Config,
        [string]$DnsName
    )

    if ([string]::IsNullOrWhiteSpace($DnsName)) {
        return 'Unavailable'
    }
    if ($null -eq $Config) {
        return 'Empty'
    }

    $knownFields = @('TCP', 'Web', 'Services', 'AllowFunnel', 'Foreground')
    $unknownFields = @(
        $Config.PSObject.Properties |
            Where-Object { $_.Name -notin $knownFields }
    )
    if ($unknownFields.Count -gt 0) {
        return 'Conflict'
    }

    $tcpEntries = if ($null -ne $Config.TCP) {
        @($Config.TCP.PSObject.Properties)
    } else {
        @()
    }
    $webEntries = if ($null -ne $Config.Web) {
        @($Config.Web.PSObject.Properties)
    } else {
        @()
    }
    $serviceEntries = if ($null -ne $Config.Services) {
        @($Config.Services.PSObject.Properties)
    } else {
        @()
    }
    $funnelEntries = if ($null -ne $Config.AllowFunnel) {
        @($Config.AllowFunnel.PSObject.Properties)
    } else {
        @()
    }
    $foregroundEntries = if ($null -ne $Config.Foreground) {
        @($Config.Foreground.PSObject.Properties)
    } else {
        @()
    }

    if ($tcpEntries.Count -eq 0 -and
        $webEntries.Count -eq 0 -and
        $serviceEntries.Count -eq 0 -and
        $funnelEntries.Count -eq 0 -and
        $foregroundEntries.Count -eq 0) {
        return 'Empty'
    }

    if ($tcpEntries.Count -ne 1 -or
        $webEntries.Count -ne 1 -or
        $serviceEntries.Count -ne 0 -or
        $funnelEntries.Count -ne 0 -or
        $foregroundEntries.Count -ne 0) {
        return 'Conflict'
    }

    if ($tcpEntries[0].Name -ne '443') {
        return 'Conflict'
    }
    $tcpHandlerProperties = @($tcpEntries[0].Value.PSObject.Properties)
    if ($tcpHandlerProperties.Count -ne 1 -or
        $tcpHandlerProperties[0].Name -ne 'HTTPS' -or
        $tcpHandlerProperties[0].Value -ne $true) {
        return 'Conflict'
    }

    $expectedHostPort = "$($DnsName.TrimEnd([char[]]@('.'))):443"
    if ($webEntries[0].Name -ine $expectedHostPort) {
        return 'Conflict'
    }
    $handlers = $webEntries[0].Value.Handlers
    if ($null -eq $handlers) {
        return 'Conflict'
    }
    $handlerEntries = @($handlers.PSObject.Properties)
    if ($handlerEntries.Count -ne 1 -or $handlerEntries[0].Name -ne '/') {
        return 'Conflict'
    }

    $handlerProperties = @($handlerEntries[0].Value.PSObject.Properties)
    if ($handlerProperties.Count -ne 1 -or $handlerProperties[0].Name -ne 'Proxy') {
        return 'Conflict'
    }
    $proxyUri = $null
    $proxyIsValid = [Uri]::TryCreate(
        [string]$handlerProperties[0].Value,
        [UriKind]::Absolute,
        [ref]$proxyUri
    )
    if (-not $proxyIsValid -or
        $proxyUri.Scheme -ne 'http' -or
        $proxyUri.Host -ne '127.0.0.1' -or
        $proxyUri.Port -ne 8000 -or
        $proxyUri.AbsolutePath -notin @('', '/') -or
        $proxyUri.Query -or
        $proxyUri.Fragment) {
        return 'Conflict'
    }

    return 'Ready'
}

function Get-TailscaleExecutable {
    $tailscaleCommand = Get-Command tailscale.exe -ErrorAction SilentlyContinue
    if (-not $tailscaleCommand -or $tailscaleCommand.CommandType -ne 'Application') {
        $tailscaleCommand = Get-Command tailscale -ErrorAction SilentlyContinue
    }
    if ($tailscaleCommand -and
        $tailscaleCommand.CommandType -eq 'Application' -and
        $tailscaleCommand.Source) {
        return $tailscaleCommand.Source
    }

    $tailscaleExe = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
    if (Test-Path -LiteralPath $tailscaleExe -PathType Leaf) {
        return $tailscaleExe
    }

    return $null
}

function Invoke-TailscaleCommand {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Executable,
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $previousErrorActionPreference = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = & $Executable @Arguments 2>&1
        $exitCode = $LASTEXITCODE
        return [PSCustomObject]@{
            ExitCode = $exitCode
            Output = @($output | ForEach-Object { [string]$_ })
        }
    } finally {
        $ErrorActionPreference = $previousErrorActionPreference
    }
}

function Read-TailscaleJson {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Executable,
        [Parameter(Mandatory = $true)]
        [string[]]$Arguments
    )

    $commandResult = Invoke-TailscaleCommand -Executable $Executable -Arguments $Arguments
    if ($commandResult.ExitCode -ne 0) {
        throw (($commandResult.Output -join [Environment]::NewLine).Trim())
    }

    $json = ($commandResult.Output -join [Environment]::NewLine).Trim()
    if ([string]::IsNullOrWhiteSpace($json)) {
        throw 'El comando no devolvió JSON.'
    }

    return ConvertFrom-Json -InputObject $json -ErrorAction Stop
}

function Test-TailscaleForegroundServeCommand {
    param([string]$CommandLine)

    return -not [string]::IsNullOrWhiteSpace($CommandLine) -and
        $CommandLine -match '(?i)(?:^|\s)serve(?:\s|$)' -and
        $CommandLine -notmatch '(?i)(?:^|\s)--bg(?:=true)?(?:\s|$)' -and
        $CommandLine -notmatch '(?i)(?:^|\s)serve\s+(?:status|get-config)(?:\s|$)'
}

function Get-TailscaleForegroundServeProcesses {
    $tailscaleProcesses = @(
        Get-CimInstance `
            -ClassName Win32_Process `
            -Filter "Name = 'tailscale.exe'" `
            -ErrorAction Stop
    )
    $uninspectableProcesses = @(
        $tailscaleProcesses |
            Where-Object { [string]::IsNullOrWhiteSpace($_.CommandLine) }
    )
    if ($uninspectableProcesses.Count -gt 0) {
        throw 'No se pudo leer la línea de comandos de un proceso tailscale.exe.'
    }

    return @(
        $tailscaleProcesses |
            Where-Object { Test-TailscaleForegroundServeCommand -CommandLine $_.CommandLine }
    )
}

function Initialize-TailscaleServe {
    $tailscaleExe = Get-TailscaleExecutable
    if (-not $tailscaleExe) {
        Write-Warning 'Tailscale CLI no encontrado. La API seguirá disponible por LAN; instala y conecta Tailscale manualmente, luego vuelve a iniciar este script.'
        return
    }

    try {
        $tailscaleStatus = Read-TailscaleJson -Executable $tailscaleExe -Arguments @('status', '--json')
    } catch {
        Write-Warning "No se pudo comprobar el estado de Tailscale. La API seguirá disponible por LAN. Revisa la instalación y ejecuta 'tailscale status' manualmente. Detalle: $($_.Exception.Message)"
        return
    }

    if ($tailscaleStatus.BackendState -ne 'Running') {
        $estado = if ($tailscaleStatus.BackendState) { $tailscaleStatus.BackendState } else { 'desconocido' }
        Write-Warning "Tailscale no está conectada (estado: $estado). La API seguirá disponible por LAN; conecta Tailscale en Windows y vuelve a iniciar este script."
        return
    }

    try {
        $foregroundServeProcesses = @(Get-TailscaleForegroundServeProcesses)
    } catch {
        Write-Warning "No se pudo comprobar si hay una sesión Serve foreground. No se modificó Serve; revisa 'tailscale serve status' y las terminales abiertas de Tailscale. Detalle: $($_.Exception.Message)"
        return
    }
    if ($foregroundServeProcesses.Count -gt 0) {
        Write-Warning 'Hay un proceso Tailscale Serve foreground activo, que `tailscale serve status --json` puede no mostrar. No se modificó Serve; detén o inspecciona esa sesión manualmente antes de volver a iniciar.'
        return
    }

    $dnsName = [string]$tailscaleStatus.Self.DNSName
    if ([string]::IsNullOrWhiteSpace($dnsName)) {
        Write-Warning 'Tailscale está conectada, pero no se obtuvo un nombre MagicDNS. Revisa MagicDNS en la tailnet; no se modificó Serve.'
        return
    }
    $dnsName = $dnsName.TrimEnd([char[]]@('.'))

    try {
        $serveConfig = Read-TailscaleJson -Executable $tailscaleExe -Arguments @('serve', 'status', '--json')
    } catch {
        Write-Warning "No se pudo inspeccionar la configuración de Tailscale Serve. No se modificó Serve. Revisa 'tailscale serve status' o actualiza Tailscale. Detalle: $($_.Exception.Message)"
        return
    }

    $configState = Get-TailscaleServeConfigState -Config $serveConfig -DnsName $dnsName
    if ($configState -eq 'Conflict') {
        Write-Warning "Tailscale Serve ya tiene una configuración distinta. No se modificó. Revisa 'tailscale serve status'; conserva o resuelve manualmente las rutas existentes antes de volver a iniciar."
        return
    }
    if ($configState -eq 'Unavailable') {
        Write-Warning 'No se pudo verificar el nombre MagicDNS. Tailscale Serve no se modificó.'
        return
    }

    if ($configState -eq 'Empty') {
        Write-Host 'Configurando Tailscale Serve privado hacia http://127.0.0.1:8000 ...'
        $serveResult = Invoke-TailscaleCommand -Executable $tailscaleExe -Arguments @('serve', '--bg', '8000')
        if ($serveResult.Output.Count -gt 0) {
            $serveResult.Output | ForEach-Object { Write-Host $_ }
        }
        if ($serveResult.ExitCode -ne 0) {
            Write-Warning "No se pudo configurar Tailscale Serve (código $($serveResult.ExitCode)). La API local/LAN sigue activa. Revisa HTTPS/MagicDNS y 'tailscale serve status'; no uses Funnel ni abras el puerto 8000."
            return
        }
        $script:tailscaleServeCliPath = $tailscaleExe
        $script:tailscaleServeDnsName = $dnsName
        $script:tailscaleServeCreatedByScript = $true

        try {
            $serveConfig = Read-TailscaleJson -Executable $tailscaleExe -Arguments @('serve', 'status', '--json')
        } catch {
            Write-Warning "Serve informó que terminó, pero no se pudo verificar su configuración. Revisa 'tailscale serve status'. Detalle: $($_.Exception.Message)"
            return
        }

        $configState = Get-TailscaleServeConfigState -Config $serveConfig -DnsName $dnsName
        if ($configState -ne 'Ready') {
            Write-Warning "La configuración de Serve posterior al inicio no coincide con la ruta esperada. No se realizarán más cambios; revisa 'tailscale serve status'."
            return
        }
    }

    $urlMagicDns = "https://$dnsName"
    Write-Host "API remota privada por Tailscale: $urlMagicDns"
    Write-Host "  Verificación: $urlMagicDns/  |  Docs: $urlMagicDns/docs"
    Write-Host "  URL de API para Flutter Run: $urlMagicDns"
}

function Stop-TailscaleServeCreatedByScript {
    if (-not $script:tailscaleServeCreatedByScript) {
        return
    }

    try {
        $serveConfig = Read-TailscaleJson `
            -Executable $script:tailscaleServeCliPath `
            -Arguments @('serve', 'status', '--json')
    } catch {
        Write-Warning "No se pudo verificar Serve al detener el backend. No se modificó; si sigue activo, revisa 'tailscale serve status'. Detalle: $($_.Exception.Message)"
        return
    }

    $configState = Get-TailscaleServeConfigState `
        -Config $serveConfig `
        -DnsName $script:tailscaleServeDnsName
    if ($configState -ne 'Ready') {
        Write-Warning 'La configuración de Serve cambió durante esta ejecución y se dejó intacta.'
        return
    }

    $serveResult = Invoke-TailscaleCommand `
        -Executable $script:tailscaleServeCliPath `
        -Arguments @('serve', '--bg', '--https=443', '8000', 'off')
    if ($serveResult.ExitCode -ne 0) {
        Write-Warning "No se pudo retirar la ruta de Serve configurada por este script. Revisa 'tailscale serve status' y retírala solo si sigue siendo la ruta de Vita Sacra. $($serveResult.Output -join [Environment]::NewLine)"
        return
    }

    Write-Host 'Se retiró la ruta de Tailscale Serve creada por este script.'
}

Write-Host ''
Write-Host 'Vita Sacra - iniciar backend'
Write-Host 'Directorio de trabajo: backend'
Write-Host ''

$adaptadorLan = Get-ActiveLanAddress
if ($adaptadorLan) {
    Write-Host "Interfaz activa: $($adaptadorLan.Nombre)"
    Write-Host "IPv4 LAN: $($adaptadorLan.IPv4)"
} else {
    Write-Warning 'No se encontró una IPv4 LAN en un adaptador físico Wi-Fi/Ethernet conectado.'
}

$urlPorDefecto = Get-UrlConfiguredInFile `
    -Path $apiConfigPath `
    -Pattern "defaultValue\s*:\s*'(?<url>https?://[^']+)'"
$urlIniciarFlutter = Get-UrlConfiguredInFile `
    -Path $flutterLauncherPath `
    -Pattern '\$url\s*=\s*"(?<url>https?://[^"]+)"'

if ($urlPorDefecto) {
    Write-Host "API_BASE_URL por defecto en api_config.dart: $urlPorDefecto"
} else {
    Write-Warning 'No se pudo identificar la URL por defecto de api_config.dart.'
}
if ($urlIniciarFlutter) {
    Write-Host "URL que define iniciar_flutter.ps1: $urlIniciarFlutter"
}

if ($adaptadorLan -and $urlPorDefecto) {
    $urlCompilada = [Uri]$urlPorDefecto
    if ($urlCompilada.Host -ne $adaptadorLan.IPv4) {
        Write-Host "API_BASE_URL por defecto ($urlPorDefecto) no coincide con la IP LAN actual ($($adaptadorLan.IPv4)); iniciar_flutter.ps1 selecciona la conexión de desarrollo en cada ejecución."
    }
}
if ($adaptadorLan -and $urlIniciarFlutter) {
    $urlDesarrollo = [Uri]$urlIniciarFlutter
    if ($urlDesarrollo.IsLoopback -or $urlDesarrollo.Host -ne $adaptadorLan.IPv4) {
        Write-Host 'iniciar_flutter.ps1 configura la URL de desarrollo por ejecución; no depende de la IP LAN guardada en la aplicación.'
    }
}

$pythonExe = $null
$entornosVirtuales = @(
    (Join-Path $backendRoot '.venv'),
    (Join-Path $backendRoot 'venv')
)
foreach ($entorno in $entornosVirtuales) {
    if (Test-Path -LiteralPath $entorno -PathType Container) {
        $pythonEntorno = Join-Path $entorno 'Scripts\python.exe'
        if (-not (Test-Path -LiteralPath $pythonEntorno -PathType Leaf)) {
            throw "Se encontró el entorno '$entorno', pero no contiene Scripts\python.exe. No se modificó ni recreó."
        }
        $pythonExe = $pythonEntorno
        break
    }
}
if (-not $pythonExe) {
    $pythonComando = Get-Command python -ErrorAction SilentlyContinue
    if (-not $pythonComando) {
        throw 'No se encontró Python ni un entorno .venv/venv existente.'
    }
    $pythonExe = $pythonComando.Source
}

if (-not (Test-Path -LiteralPath (Join-Path $backendRoot 'main.py') -PathType Leaf)) {
    throw "No se encontró main.py dentro de '$backendRoot'. Ejecuta este lanzador desde backend."
}

Push-Location $backendRoot
try {
    & $pythonExe -c 'import fastapi, uvicorn, sqlalchemy, dotenv; import main' *> $null
    if ($LASTEXITCODE -ne 0) {
        throw 'Faltan dependencias del backend o main no puede importarse. Revisa el entorno Python existente y backend\requirements.txt; este script no instala paquetes.'
    }
} finally {
    Pop-Location
}

$puertoOcupado = Get-NetTCPConnection `
    -LocalPort 8000 `
    -State Listen `
    -ErrorAction SilentlyContinue |
    Select-Object -First 1
if ($puertoOcupado) {
    $pidPuerto = [int]$puertoOcupado.OwningProcess
    $procesoPuerto = Get-Process -Id $pidPuerto -ErrorAction SilentlyContinue
    $nombreProceso = if ($procesoPuerto) { $procesoPuerto.ProcessName } else { 'desconocido' }
    Write-Error "El puerto 8000 ya está ocupado por PID $pidPuerto ($nombreProceso). No se detuvo ese proceso. Identifícalo y detenlo manualmente si corresponde; después vuelve a ejecutar este script."
    exit 1
}

Write-Host ''
Write-Host 'Iniciando: python -m uvicorn main:app --host 0.0.0.0 --port 8000'
Write-Host 'Sin --reload. Este proceso permanecerá activo hasta Ctrl+C.'

try {
    $serverProcess = Start-Process `
        -FilePath $pythonExe `
        -ArgumentList '-m uvicorn main:app --host 0.0.0.0 --port 8000' `
        -WorkingDirectory $backendRoot `
        -NoNewWindow `
        -PassThru

    $urlSalud = 'http://127.0.0.1:8000/'
    $saludOk = $false
    for ($intento = 0; $intento -lt 30; $intento++) {
        Start-Sleep -Seconds 1
        $serverProcess.Refresh()
        if ($serverProcess.HasExited) {
            throw "Uvicorn terminó durante el inicio (código $($serverProcess.ExitCode))."
        }
        try {
            $respuesta = Invoke-WebRequest `
                -Uri $urlSalud `
                -UseBasicParsing `
                -TimeoutSec 3
            if ($respuesta.StatusCode -eq 200) {
                $saludOk = $true
                break
            }
        } catch {
            # El servidor aún puede estar iniciando; se reintenta durante el plazo.
        }
    }
    if (-not $saludOk) {
        throw 'La API no respondió correctamente en http://127.0.0.1:8000/ dentro de 30 segundos.'
    }

    Write-Host ''
    Write-Host 'API disponible:'
    Write-Host '  Local: http://127.0.0.1:8000/'
    Write-Host '  Docs:  http://127.0.0.1:8000/docs'
    if ($adaptadorLan) {
        Write-Host "  LAN:   http://$($adaptadorLan.IPv4):8000/"
        Write-Host "  Docs:  http://$($adaptadorLan.IPv4):8000/docs"
    }

    try {
        Invoke-WebRequest `
            -Uri 'http://127.0.0.1:8000/verificar-conexion' `
            -UseBasicParsing `
            -TimeoutSec 5 *> $null
        Write-Host 'Base de datos: conexión confirmada por /verificar-conexion.'
    } catch {
        Write-Warning 'La API está activa, pero /verificar-conexion no confirmó la base de datos. Revisa MariaDB y su configuración local.'
    }

    Initialize-TailscaleServe

    Write-Host ''
    Write-Host 'Firewall: este script no crea reglas. Para LAN, revisa solo reglas existentes del perfil Privado; no habilites el perfil Público.'
    Write-Host 'Android: inicia la app de desarrollo con vita_sacra_app\iniciar_flutter.ps1; no es necesario compilar una APK para cambiar de red.'
    Write-Host 'Monitoreando la IP LAN; un cambio se informa sin reiniciar Uvicorn. Ctrl+C detiene este servidor.'
    Write-Host ''

    $ultimaIp = if ($adaptadorLan) { $adaptadorLan.IPv4 } else { '' }
    while ($true) {
        Start-Sleep -Seconds 5
        $serverProcess.Refresh()
        if ($serverProcess.HasExited) {
            Write-Warning "Uvicorn terminó (código $($serverProcess.ExitCode))."
            break
        }

        $adaptadorActual = Get-ActiveLanAddress
        $ipActual = if ($adaptadorActual) { $adaptadorActual.IPv4 } else { '' }
        if ($ipActual -ne $ultimaIp) {
            if ($adaptadorActual) {
                Write-Warning "La IP LAN cambió a $ipActual en $($adaptadorActual.Nombre). Uvicorn sigue activo; reinicia solo si lo necesitas."
            } else {
                Write-Warning 'La interfaz LAN dejó de tener una IPv4 activa. Uvicorn sigue escuchando; no se reinició.'
            }
            $ultimaIp = $ipActual
        }
    }
} finally {
    Stop-TailscaleServeCreatedByScript
    if ($serverProcess) {
        $serverProcess.Refresh()
        if (-not $serverProcess.HasExited) {
            Write-Host "Deteniendo únicamente el proceso Uvicorn iniciado aquí (PID $($serverProcess.Id))..."
            Stop-Process -Id $serverProcess.Id -ErrorAction SilentlyContinue
            $serverProcess.WaitForExit(5000) | Out-Null
        }
    }
    Write-Host 'Backend Vita Sacra detenido.'
}
