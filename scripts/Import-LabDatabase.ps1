[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+\.database\.windows\.net$')][string]$TargetServer,
    [Parameter(Mandatory)][string]$Bacpac,
    [Parameter(Mandatory)][guid]$TenantId,
    [string]$OutputDirectory = '.lab/import',
    [switch]$UseAzureCli
)
$ErrorActionPreference = 'Stop'
Get-Command SqlPackage -ErrorAction Stop | Out-Null
$file = (Resolve-Path -LiteralPath $Bacpac).Path
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$record = Join-Path $OutputDirectory 'import-result.json'
if (Test-Path -LiteralPath $record) { throw 'Use a new rehearsal output directory.' }
$connection = "Server=tcp:$TargetServer,1433;Initial Catalog=OmsLab;Encrypt=True;TrustServerCertificate=False;Connection Timeout=30;"
$authArguments = @('/UniversalAuthentication:True', "/TenantId:$TenantId")
if ($UseAzureCli) {
    $activeTenant = & az account show --query tenantId -o tsv
    if ($LASTEXITCODE -ne 0 -or $activeTenant -ne $TenantId.ToString()) {
        throw 'Sign into the requested tenant with Azure CLI from the same Windows session.'
    }
    # The lab's SqlPackage build includes Azure.Identity 1.17.1.
    $connection += 'Authentication=Active Directory Default;'
    $authArguments = @()
}
$started = [DateTimeOffset]::UtcNow
$previousCredential = $env:AZURE_TOKEN_CREDENTIALS
try {
    if ($UseAzureCli) { $env:AZURE_TOKEN_CREDENTIALS = 'AzureCliCredential' }
    & SqlPackage '/Action:Import' "/SourceFile:$file" "/TargetConnectionString:$connection" @authArguments
    if ($LASTEXITCODE -ne 0) { throw "SqlPackage import failed with exit code $LASTEXITCODE. Preserve logs and inspect the target before retrying." }
} finally {
    if ($UseAzureCli) { $env:AZURE_TOKEN_CREDENTIALS = $previousCredential }
}
[pscustomobject]@{
    started_utc = $started.ToString('o')
    completed_utc = [DateTimeOffset]::UtcNow.ToString('o')
    elapsed_seconds = ([DateTimeOffset]::UtcNow - $started).TotalSeconds
    bacpac_sha256 = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    result = 'Import completed; row validation and write-enable decision still pending'
} | ConvertTo-Json | Set-Content $record -Encoding utf8
