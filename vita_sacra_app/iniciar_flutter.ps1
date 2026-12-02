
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

# Utilizar la API LAN indicada o conservar el flujo ADB Reverse existente.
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
    Write-Host "Usando API por red LAN; no se configurara ADB Reverse."
} else {
    Write-Host ""
    Write-Host "Configurando conexion con FastAPI mediante ADB Reverse..."

    adb -s $dispositivoID reverse tcp:8000 tcp:8000

    if ($LASTEXITCODE -ne 0) {
        Write-Host "No se pudo configurar ADB Reverse."
        exit 1
    }

    $url = "http://127.0.0.1:8000"
}

Write-Host "Conexion configurada correctamente."
Write-Host "API: $url"

# Ejecutar Flutter.
Write-Host ""
Write-Host "Iniciando aplicacion Vita Sacra..."
Write-Host ""

flutter run -d $dispositivoID --dart-define="API_BASE_URL=$url"