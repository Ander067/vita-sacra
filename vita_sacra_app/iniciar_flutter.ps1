
param(
    [string]$ApiBaseUrl
)

# ============================================================
# VITA SACRA - INICIAR FLUTTER
# Compatible con USB, depuracion inalambrica y API por LAN
# ============================================================

Write-Host ""
Write-Host "========================================"
Write-Host "       VITA SACRA - FLUTTER"
Write-Host "========================================"
Write-Host ""

function Get-TailscaleExecutable {
    foreach ($commandName in @('tailscale.exe', 'tailscale')) {
        $tailscaleCommand = Get-Command $commandName -ErrorAction SilentlyContinue
        if ($tailscaleCommand -and
            $tailscaleCommand.CommandType -eq 'Application' -and
            $tailscaleCommand.Source) {
            return $tailscaleCommand.Source
        }
    }

    $tailscaleExe = Join-Path $env:ProgramFiles 'Tailscale\tailscale.exe'
    if (Test-Path -LiteralPath $tailscaleExe -PathType Leaf) {
        return $tailscaleExe
    }

    return $null
}

function Resolve-TailscaleServeApiUrl {
    param(
        [AllowNull()]
        [object]$ServeConfig,
        [Parameter(Mandatory = $true)]
        [string]$DnsName
    )

    $dnsName = $DnsName.TrimEnd([char[]]@('.'))
    if ([string]::IsNullOrWhiteSpace($dnsName) -or $null -eq $ServeConfig) {
        return $null
    }

    $hostPort = "$dnsName`:443"
    $httpsListener = @(
        $ServeConfig.TCP.PSObject.Properties |
            Where-Object { $_.Name -eq '443' }
    )
    if ($httpsListener.Count -ne 1 -or
        $httpsListener[0].Value.HTTPS -ne $true -or
        $httpsListener[0].Value.HTTP -eq $true -or
        $httpsListener[0].Value.TCPForward) {
        return $null
    }

    $funnel = @(
        $ServeConfig.AllowFunnel.PSObject.Properties |
            Where-Object { $_.Name -ieq $hostPort -and $_.Value -eq $true }
    )
    if ($funnel.Count -gt 0) {
        return $null
    }

    $webConfig = @(
        $ServeConfig.Web.PSObject.Properties |
            Where-Object { $_.Name -ieq $hostPort }
    )
    if ($webConfig.Count -ne 1 -or $null -eq $webConfig[0].Value.Handlers) {
        return $null
    }

    $handler = @(
        $webConfig[0].Value.Handlers.PSObject.Properties |
            Where-Object { $_.Name -eq '/' }
    )
    if ($handler.Count -ne 1) {
        return $null
    }

    $proxyUri = $null
    $proxyValid = [Uri]::TryCreate(
        [string]$handler[0].Value.Proxy,
        [UriKind]::Absolute,
        [ref]$proxyUri
    )
    if (-not $proxyValid -or
        $proxyUri.Scheme -ne 'http' -or
        $proxyUri.Host -ne '127.0.0.1' -or
        $proxyUri.Port -ne 8000 -or
        $proxyUri.AbsolutePath -notin @('', '/') -or
        $proxyUri.Query -or
        $proxyUri.Fragment) {
        return $null
    }

    return "https://$dnsName"
}

function Get-TailscaleApiUrl {
    param(
        [Parameter(Mandatory = $true)]
        [string]$Executable
    )

    $statusOutput = & $Executable status --json 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "No se pudo consultar Tailscale. Se conservará ADB Reverse. $($statusOutput | Out-String)"
        return $null
    }

    try {
        $tailscaleStatus = ($statusOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        Write-Warning "Tailscale devolvió un estado no válido; se conservará ADB Reverse. $($_.Exception.Message)"
        return $null
    }

    if ($tailscaleStatus.BackendState -ne 'Running') {
        Write-Host "Tailscale no está conectada (estado: $($tailscaleStatus.BackendState)); se usará ADB Reverse."
        return $null
    }

    $dnsName = ([string]$tailscaleStatus.Self.DNSName).TrimEnd([char[]]@('.'))
    if ([string]::IsNullOrWhiteSpace($dnsName)) {
        Write-Warning 'Tailscale está conectada, pero no tiene nombre MagicDNS; se conservará ADB Reverse.'
        return $null
    }

    $serveOutput = & $Executable serve status --json 2>&1
    if ($LASTEXITCODE -ne 0) {
        Write-Warning "No se pudo consultar la configuración de Tailscale Serve; se conservará ADB Reverse. $($serveOutput | Out-String)"
        return $null
    }

    try {
        $serveConfig = ($serveOutput | Out-String | ConvertFrom-Json -ErrorAction Stop)
    } catch {
        Write-Warning "Tailscale Serve devolvió una configuración no válida; se conservará ADB Reverse. $($_.Exception.Message)"
        return $null
    }

    $urlMagicDns = Resolve-TailscaleServeApiUrl -ServeConfig $serveConfig -DnsName $dnsName
    if (-not $urlMagicDns) {
        Write-Host 'La ruta principal de Serve no apunta a http://127.0.0.1:8000; se usará ADB Reverse.'
        return $null
    }

    return $urlMagicDns
}

# Obtener dispositivos conectados mediante ADB.
$dispositivos = adb devices | Select-Object -Skip 1 |
    Where-Object { $_ -match "^\S+\s+device$" }

if (-not $dispositivos) {
    Write-Host "No se encontro ningun dispositivo conectado."
    Write-Host "Conecta el celular por USB o activa la depuracion inalambrica."
    exit 1
}

# Mostrar dispositivos disponibles.
Write-Host "Dispositivos detectados:"
Write-Host ""

$lista = @()

foreach ($dispositivo in $dispositivos) {
    $partes = $dispositivo -split "\s+"
    $id = $partes[0]

    $tipo = if ($id -match ":") {
        "Inalambrico"
    } else {
        "USB"
    }

    $lista += [PSCustomObject]@{
        ID = $id
        Conexion = $tipo
    }
}

for ($i = 0; $i -lt $lista.Count; $i++) {
    Write-Host "[$($i + 1)] $($lista[$i].ID) - $($lista[$i].Conexion)"
}

Write-Host ""

# Seleccionar dispositivo.
if ($lista.Count -eq 1) {
    $seleccion = 0
    Write-Host "Se utilizara el unico dispositivo disponible."
} else {
    $opcion = Read-Host "Selecciona el numero del dispositivo"

    if ($opcion -notmatch '^\d+$' -or
        [int]$opcion -lt 1 -or
        [int]$opcion -gt $lista.Count) {
        Write-Host "Seleccion no valida."
        exit 1
    }

    $seleccion = [int]$opcion - 1
}

$dispositivoID = $lista[$seleccion].ID

Write-Host ""
Write-Host "Dispositivo seleccionado: $dispositivoID"
Write-Host "Tipo de conexion: $($lista[$seleccion].Conexion)"

# Priorizar URL explícita; si no se indicó, usar Tailscale Serve disponible
# y conservar ADB Reverse como fallback de desarrollo.
if (-not [string]::IsNullOrWhiteSpace($ApiBaseUrl)) {
    $direccionApi = $null
    $urlValida = [Uri]::TryCreate(
        $ApiBaseUrl.Trim(),
        [UriKind]::Absolute,
        [ref]$direccionApi
    )
    if (-not $urlValida -or $direccionApi.Scheme -notin @('http', 'https') -or $direccionApi.IsLoopback) {
        Write-Error "La dirección API debe ser una URL HTTP/HTTPS válida y accesible por LAN: $ApiBaseUrl"
        exit 1
    }

    $url = $ApiBaseUrl.Trim().TrimEnd('/')
    Write-Host "Usando la URL API proporcionada; no se configurara ADB Reverse."
} else {
    $tailscaleExe = Get-TailscaleExecutable
    $urlTailscale = if ($tailscaleExe) {
        Get-TailscaleApiUrl -Executable $tailscaleExe
    } else {
        $null
    }

    if ($urlTailscale) {
        $url = $urlTailscale
        Write-Host "Usando Tailscale Serve en $url; no se configurara ADB Reverse."
    } else {
        if (-not $tailscaleExe) {
            Write-Host "No se encontro el CLI de Tailscale; se usara ADB Reverse."
        }
        Write-Host ""
        Write-Host "Configurando conexion con FastAPI mediante ADB Reverse..."

        adb -s $dispositivoID reverse tcp:8000 tcp:8000

        if ($LASTEXITCODE -ne 0) {
            Write-Host "No se pudo configurar ADB Reverse."
            exit 1
        }

        $url = "http://127.0.0.1:8000"
    }
}

Write-Host "Conexion configurada correctamente."
Write-Host "API: $url"

# Ejecutar Flutter.
Write-Host ""
Write-Host "Iniciando aplicacion Vita Sacra..."
Write-Host ""

flutter run -d $dispositivoID --dart-define="API_BASE_URL=$url"