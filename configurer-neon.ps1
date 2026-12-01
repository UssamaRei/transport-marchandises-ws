param(
    [string]$CredentialsDirectory = (Join-Path ([Environment]::GetFolderPath('Desktop')) 'Neon-WS-Credentials')
)
$ErrorActionPreference = 'Stop'

function Read-Settings([string]$Path) {
    $settings = @{}
    foreach ($line in Get-Content -LiteralPath $Path) {
        $line = $line.Trim()
        if (-not $line -or $line.StartsWith('#')) { continue }
        $parts = $line.Split('=', 2)
        if ($parts.Count -ne 2) { continue }
        $value = $parts[1].Trim()
        if ($value.StartsWith("'") -and $value.EndsWith("'")) {
            $value = $value.Substring(1, $value.Length - 2).Replace("\'", "'")
        } elseif ($value.StartsWith('"') -and $value.EndsWith('"')) {
            $value = $value.Substring(1, $value.Length - 2)
        }
        $settings[$parts[0].Trim()] = $value
    }
    return $settings
}

# Validate all input files before changing local configuration.
$database = [ordered]@{}
$commonDatabase = $null
foreach ($module in @('camions', 'chargements', 'bons', 'transports')) {
    $file = Join-Path $CredentialsDirectory ($module + '_app.env')
    if (-not (Test-Path -LiteralPath $file -PathType Leaf)) {
        throw "Fichier prive absent : $module`_app.env. Utiliser -CredentialsDirectory avec le dossier fourni en prive."
    }
    $settings = Read-Settings $file
    foreach ($field in @('URL', 'USERNAME', 'PASSWORD')) {
        $key = 'SPRING_DATASOURCE_' + $field
        if (-not $settings[$key]) { throw "Valeur $key absente du fichier $module`_app.env." }
        $database[($module.ToUpperInvariant() + '_DATABASE_' + $field)] = $settings[$key]
    }
    $url = $settings['SPRING_DATASOURCE_URL']
    if ($url -notmatch '^jdbc:postgresql://[^/]+\.neon\.tech(?::\d+)?/[^?]+\?.*sslmode=(require|verify-full)(?:&|$)') {
        throw "Le fichier $module`_app.env doit contenir une URL JDBC Neon avec sslmode=require ou verify-full."
    }
    $identity = $url.Split('?')[0]
    if ($commonDatabase -and $identity -ne $commonDatabase) {
        throw 'Les quatre fichiers doivent cibler le meme hote et la meme base Neon.'
    }
    $commonDatabase = $identity
}

$privateDirectory = Join-Path $PSScriptRoot '.secrets'
$authFile = Join-Path $privateDirectory 'auth.env'
$authExisted = Test-Path -LiteralPath $authFile
$auth = if ($authExisted) { Read-Settings $authFile } else { @{} }
$auth['AUTH_BASE_URL'] = 'http://localhost:8090'
$generator = [System.Security.Cryptography.RandomNumberGenerator]::Create()
try {
    foreach ($key in @('KEYCLOAK_ADMIN_PASSWORD', 'CHARGEMENTS_CLIENT_SECRET', 'CAMIONS_CLIENT_SECRET',
            'BONS_CLIENT_SECRET', 'TRANSPORTS_CLIENT_SECRET', 'WS_ADMIN_PASSWORD', 'WS_AGENT_PASSWORD', 'WS_LECTEUR_PASSWORD')) {
        if (-not $auth[$key]) {
            if ($authExisted) { throw "Secret $key absent de .secrets/auth.env. Restaurer le fichier prive correspondant au volume Keycloak existant." }
            $bytes = New-Object byte[] 32
            $generator.GetBytes($bytes)
            $auth[$key] = [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
        }
    }
} finally { $generator.Dispose() }

function Quote-Setting([string]$Value) {
    if ($Value.Contains("`n") -or $Value.Contains("`r")) { throw 'Valeur multiligne non acceptee.' }
    return "'" + $Value.Replace("'", "\'") + "'"
}

$envFile = Join-Path $PSScriptRoot '.env'
$merged = if (Test-Path -LiteralPath $envFile) { Read-Settings $envFile } else { @{} }
foreach ($key in $auth.Keys) { $merged[$key] = $auth[$key] }
foreach ($key in $database.Keys) { $merged[$key] = $database[$key] }
$lines = @('# Configuration privee Neon et Keycloak. Ne pas transmettre dans Git.')
foreach ($key in ($merged.Keys | Sort-Object)) { $lines += $key + '=' + (Quote-Setting $merged[$key]) }
$authLines = @('# Secrets prives Keycloak ; conserver avec son volume de donnees.')
foreach ($key in ($auth.Keys | Sort-Object)) { $authLines += $key + '=' + $auth[$key] }
New-Item -ItemType Directory -Force -Path $privateDirectory | Out-Null
if (-not $authExisted) {
    [System.IO.File]::WriteAllLines($authFile, $authLines, (New-Object System.Text.UTF8Encoding $false))
}
[System.IO.File]::WriteAllLines($envFile, $lines, (New-Object System.Text.UTF8Encoding $false))
Write-Host 'Configuration prete. Les identifiants restent dans .env et .secrets/auth.env (ignores par Git).'
Write-Host 'Lancer : docker compose up --build -d'
Write-Host 'Application : http://localhost:5173'
Write-Host 'Compte AGENT : agent-ws ; son mot de passe est WS_AGENT_PASSWORD dans le fichier prive .env.'
