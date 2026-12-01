$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$fixture = Join-Path $root ('.tools/neon-config-check-' + [Guid]::NewGuid().ToString('N'))
$credentials = Join-Path $fixture 'connections'
New-Item -ItemType Directory -Force -Path $credentials | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'configurer-neon.ps1') -Destination $fixture
$testPassword = 'test#dollar$and''quote'
foreach ($module in @('camions', 'chargements', 'bons', 'transports')) {
    $lines = @('SPRING_DATASOURCE_URL=jdbc:postgresql://configuration-test.neon.tech:5432/neondb?sslmode=require',
        "SPRING_DATASOURCE_USERNAME=$module`_app", "SPRING_DATASOURCE_PASSWORD=$testPassword")
    [System.IO.File]::WriteAllLines((Join-Path $credentials ($module + '_app.env')), $lines)
}
& (Join-Path $fixture 'configurer-neon.ps1') -CredentialsDirectory $credentials
$authFile = Join-Path $fixture '.secrets/auth.env'
$before = (Get-FileHash -LiteralPath $authFile).Hash
& (Join-Path $fixture 'configurer-neon.ps1') -CredentialsDirectory $credentials
if ((Get-FileHash -LiteralPath $authFile).Hash -ne $before) { throw 'Existing authentication secrets were changed.' }

$raw = & docker compose --env-file (Join-Path $fixture '.env') -f (Join-Path $root 'compose.yaml') config --format json
if ($LASTEXITCODE -ne 0) { throw 'Compose could not resolve the generated configuration.' }
$config = ($raw -join "`n") | ConvertFrom-Json
foreach ($module in @('camions', 'chargements', 'bons', 'transports')) {
    $service = $config.services.$module
    # Compose escapes dollar signs when serializing a reusable config document.
    if ($service.environment.SPRING_DATASOURCE_PASSWORD -cne $testPassword.Replace('$', '$$')) { throw "Password quoting failed for $module." }
    if ($service.environment.SPRING_DATASOURCE_USERNAME -cne ($module + '_app')) { throw 'Wrong SQL role.' }
}
if ($config.services.PSObject.Properties.Name -contains 'db') { throw 'The shared Neon stack must not initialize a local database.' }
if (@($config.services.PSObject.Properties).Count -ne 6) { throw 'Expected frontend, Keycloak and four backends.' }

$missing = Join-Path $fixture 'missing'
New-Item -ItemType Directory -Path $missing | Out-Null
Copy-Item -LiteralPath (Join-Path $root 'configurer-neon.ps1') -Destination $missing
$rejected = $false
try { & (Join-Path $missing 'configurer-neon.ps1') -CredentialsDirectory $missing } catch { $rejected = $true }
if (-not $rejected -or (Test-Path -LiteralPath (Join-Path $missing '.env'))) { throw 'Missing credentials must fail before writing configuration.' }
Write-Host 'PASS: private configuration, password quoting, stable secrets, six services and missing-input checks.'
