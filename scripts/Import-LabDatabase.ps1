[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidatePattern('^[a-z0-9-]+\.database\.windows\.net$')][string]$TargetServer,
    [Parameter(Mandatory)][string]$Bacpac,
    [Parameter(Mandatory)][guid]$TenantId,
    [string]$OutputDirectory = '.lab/import'
)
$ErrorActionPreference = 'Stop'
Get-Command SqlPackage -ErrorAction Stop | Out-Null
$file = (Resolve-Path -LiteralPath $Bacpac).Path
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$record = Join-Path $OutputDirectory 'import-result.json'
if (Test-Path -LiteralPath $record) { throw 'Use a new rehearsal output directory.' }
# SqlPackage requires an empty target database. Entra interactive auth supports MFA.
# Public access on the Terraform SQL server is disabled; connect the VPN first.
$connection = "Server=tcp:$TargetServer,1433;Initial Catalog=OmsLab;Encrypt=True;TrustServerCertificate=False;Connection Timeout=30;"
$started = [DateTimeOffset]::UtcNow
& SqlPackage '/Action:Import' "/SourceFile:$file" "/TargetConnectionString:$connection" '/UniversalAuthentication:True' "/TenantId:$TenantId"
if ($LASTEXITCODE -ne 0) { throw "SqlPackage import failed with exit code $LASTEXITCODE. Preserve logs and inspect the target before retrying." }
[pscustomobject]@{
    started_utc = $started.ToString('o')
    completed_utc = [DateTimeOffset]::UtcNow.ToString('o')
    elapsed_seconds = ([DateTimeOffset]::UtcNow - $started).TotalSeconds
    bacpac_sha256 = (Get-FileHash -LiteralPath $file -Algorithm SHA256).Hash
    result = 'Import completed; row validation and write-enable decision still pending'
} | ConvertTo-Json | Set-Content $record -Encoding utf8
