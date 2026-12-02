$ErrorActionPreference = 'Stop'

$backendRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$appRoot = Join-Path (Split-Path -Parent $backendRoot) 'vita_sacra_app'
$apiConfigPath = Join-Path $appRoot 'lib\config\api_config.dart'
$flutterLauncherPath = Join-Path $appRoot 'iniciar_flutter.ps1'
$serverProcess = $null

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
        Write-Warning "API_BASE_URL por defecto ($urlPorDefecto) no coincide con la IP LAN actual ($($adaptadorLan.IPv4)). Una APK instalada puede conservar una dirección anterior. Para compilar con esta IP usa --dart-define=API_BASE_URL=http://$($adaptadorLan.IPv4):8000. No se modifica la app ni la APK y no se configura ADB Reverse."
    }
}
if ($adaptadorLan -and $urlIniciarFlutter) {
    $urlDesarrollo = [Uri]$urlIniciarFlutter
    if ($urlDesarrollo.IsLoopback -or $urlDesarrollo.Host -ne $adaptadorLan.IPv4) {
        Write-Warning 'La URL del lanzador Flutter no apunta a esta IP LAN. No se cambiará iniciar_flutter.ps1; para una conexión Android por Wi-Fi usa la IP LAN como API_BASE_URL.'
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

    Write-Host ''
    Write-Host 'Firewall: permite Python o TCP 8000 solo en el perfil Privado; este script no crea reglas.'
    Write-Host 'Android por Wi-Fi: reserva la IP del equipo en DHCP y compila el APK con API_BASE_URL=http://<IPv4-LAN>:8000.'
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
