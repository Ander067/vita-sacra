$ErrorActionPreference = 'Stop'

$launcherPath = Join-Path $PSScriptRoot '..\start_vita_sacra.ps1'
$tokens = $null
$parseErrors = $null
$launcherAst = [System.Management.Automation.Language.Parser]::ParseFile(
    $launcherPath,
    [ref]$tokens,
    [ref]$parseErrors
)
if ($parseErrors.Count -gt 0) {
    throw "El lanzador no compila: $($parseErrors[0].Message)"
}

$functionAst = $launcherAst.Find(
    {
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Get-TailscaleServeConfigState'
    },
    $true
)
if (-not $functionAst) {
    throw 'No se encontró Get-TailscaleServeConfigState en el lanzador.'
}
. ([ScriptBlock]::Create($functionAst.Extent.Text))

$foregroundFunctionAst = $launcherAst.Find(
    {
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Test-TailscaleForegroundServeCommand'
    },
    $true
)
if (-not $foregroundFunctionAst) {
    throw 'No se encontró Test-TailscaleForegroundServeCommand en el lanzador.'
}
. ([ScriptBlock]::Create($foregroundFunctionAst.Extent.Text))

function Assert-ServeState {
    param(
        [string]$Name,
        [object]$Config,
        [string]$DnsName,
        [string]$Expected
    )

    $actual = Get-TailscaleServeConfigState -Config $Config -DnsName $DnsName
    if ($actual -ne $Expected) {
        throw "${Name}: se esperaba '$Expected', se obtuvo '$actual'."
    }
}

Assert-ServeState -Name 'Sin configuración' -Config $null -DnsName 'laptop.example.ts.net' -Expected 'Empty'
Assert-ServeState -Name 'Sin MagicDNS' -Config $null -DnsName '' -Expected 'Unavailable'

# Mirrors the ipn.ServeConfig JSON emitted by `tailscale serve status --json`.
$rutaEsperada = ConvertFrom-Json @'
{
  "TCP": { "443": { "HTTPS": true } },
  "Web": {
    "laptop.example.ts.net:443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:8000" } }
    }
  }
}
'@
Assert-ServeState -Name 'Ruta Vita Sacra existente' -Config $rutaEsperada -DnsName 'laptop.example.ts.net.' -Expected 'Ready'

$rutaAjena = ConvertFrom-Json @'
{
  "TCP": { "443": { "HTTPS": true } },
  "Web": {
    "laptop.example.ts.net:443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:3000" } }
    }
  }
}
'@
Assert-ServeState -Name 'Proxy distinto' -Config $rutaAjena -DnsName 'laptop.example.ts.net' -Expected 'Conflict'

$configuracionExistente = ConvertFrom-Json @'
{
  "TCP": { "443": { "HTTPS": true } },
  "Web": {
    "otra-maquina.example.ts.net:443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:3000" } }
    }
  }
}
'@
Assert-ServeState -Name 'Ruta ajena existente' -Config $configuracionExistente -DnsName 'laptop.example.ts.net' -Expected 'Conflict'

$rutaAdicional = ConvertFrom-Json @'
{
  "TCP": { "443": { "HTTPS": true } },
  "Web": {
    "laptop.example.ts.net:443": {
      "Handlers": {
        "/": { "Proxy": "http://127.0.0.1:8000" },
        "/other": { "Proxy": "http://127.0.0.1:3000" }
      }
    }
  }
}
'@
Assert-ServeState -Name 'Ruta adicional' -Config $rutaAdicional -DnsName 'laptop.example.ts.net' -Expected 'Conflict'

$funnel = ConvertFrom-Json @'
{
  "TCP": { "443": { "HTTPS": true } },
  "Web": {
    "laptop.example.ts.net:443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:8000" } }
    }
  },
  "AllowFunnel": { "laptop.example.ts.net:443": true }
}
'@
Assert-ServeState -Name 'Configuración Funnel' -Config $funnel -DnsName 'laptop.example.ts.net' -Expected 'Conflict'

$servicio = ConvertFrom-Json @'
{
  "Services": {
    "svc:api": { "TCP": { "443": { "TCPForward": "127.0.0.1:8000" } } }
  }
}
'@
Assert-ServeState -Name 'Servicio Tailscale existente' -Config $servicio -DnsName 'laptop.example.ts.net' -Expected 'Conflict'

$configuracionForeground = ConvertFrom-Json @'
{
  "Foreground": {
    "session-id": {
      "TCP": { "443": { "HTTPS": true } }
    }
  }
}
'@
Assert-ServeState -Name 'Configuración Serve foreground' -Config $configuracionForeground -DnsName 'laptop.example.ts.net' -Expected 'Conflict'

if (-not (Test-TailscaleForegroundServeCommand -CommandLine '"C:\Program Files\Tailscale\tailscale.exe" serve 8000')) {
    throw 'No se detectó una sesión Serve foreground.'
}
if (Test-TailscaleForegroundServeCommand -CommandLine '"C:\Program Files\Tailscale\tailscale.exe" serve --bg 8000') {
    throw 'Una sesión Serve background se detectó como foreground.'
}
if (Test-TailscaleForegroundServeCommand -CommandLine '"C:\Program Files\Tailscale\tailscale.exe" serve status --json') {
    throw 'El comando de consulta status se detectó como una sesión foreground.'
}

Write-Host 'Pruebas de Tailscale Serve completadas.'
