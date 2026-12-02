$ErrorActionPreference = 'Stop'

$launcherPath = Join-Path $PSScriptRoot '..\iniciar_flutter.ps1'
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

$functionAst = $launcherAst.FindAll(
    {
        param($node)
        $node -is [System.Management.Automation.Language.FunctionDefinitionAst] -and
        $node.Name -eq 'Resolve-TailscaleServeApiUrl'
    },
    $true
) | Select-Object -First 1
if (-not $functionAst) {
    throw 'No se encontró Resolve-TailscaleServeApiUrl en el lanzador.'
}
. ([ScriptBlock]::Create($functionAst.Extent.Text))

function Assert-TailscaleUrl {
    param(
        [string]$Name,
        [object]$Config,
        [string]$DnsName,
        [AllowNull()]
        [object]$Expected
    )

    $actual = Resolve-TailscaleServeApiUrl -ServeConfig $Config -DnsName $DnsName
    if (($null -eq $Expected -and $null -ne $actual) -or
        ($null -ne $Expected -and $actual -ne $Expected)) {
        throw "${Name}: se esperaba '$Expected', se obtuvo '$actual'."
    }
}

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
Assert-TailscaleUrl -Name 'URL privada de Vita Sacra' -Config $rutaEsperada -DnsName 'laptop.example.ts.net.' -Expected 'https://laptop.example.ts.net'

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
Assert-TailscaleUrl -Name 'Proxy diferente' -Config $rutaAjena -DnsName 'laptop.example.ts.net' -Expected $null

$publica = ConvertFrom-Json @'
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
Assert-TailscaleUrl -Name 'Funnel no se usa como URL privada' -Config $publica -DnsName 'laptop.example.ts.net' -Expected $null

$sinHttps = ConvertFrom-Json @'
{
  "TCP": { "443": { "TCPForward": "127.0.0.1:8000" } },
  "Web": {
    "laptop.example.ts.net:443": {
      "Handlers": { "/": { "Proxy": "http://127.0.0.1:8000" } }
    }
  }
}
'@
Assert-TailscaleUrl -Name 'Puerto sin TLS HTTPS' -Config $sinHttps -DnsName 'laptop.example.ts.net' -Expected $null

Assert-TailscaleUrl -Name 'Sin Serve config' -Config $null -DnsName 'laptop.example.ts.net' -Expected $null

Write-Host 'Pruebas del lanzador Flutter/Tailscale completadas.'
