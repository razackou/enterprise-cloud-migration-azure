# Requires SqlServer PowerShell module v22+ and SqlPackage on the source VM.
[CmdletBinding()]
param(
    [string]$SourceServer = 'localhost',
    [string]$OutputDirectory = '.lab/migration',
    [switch]$TrustSourceCertificate
)
$ErrorActionPreference = 'Stop'
Import-Module SqlServer -MinimumVersion 22.0 -ErrorAction Stop
Get-Command SqlPackage -ErrorAction Stop | Out-Null
$sql = @{
    ServerInstance = $SourceServer
    Database = 'OmsLab'
    Encrypt = 'Mandatory'
    TrustServerCertificate = [bool]$TrustSourceCertificate
    AbortOnError = $true
    ErrorAction = 'Stop'
}
$result = Invoke-Sqlcmd @sql -Query "SELECT CONVERT(nvarchar(128), DATABASEPROPERTYEX(DB_NAME(), 'Updateability')) AS Updateability;"
if ($result.Updateability -ne 'READ_ONLY') {
    throw 'OmsLab must be READ_ONLY before export. Stop/drain all writers and apply the source fence in the runbook.'
}
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$bacpac = Join-Path (Resolve-Path $OutputDirectory).Path 'OmsLab.bacpac'
if (Test-Path -LiteralPath $bacpac) { throw 'Export already exists; use a new rehearsal directory.' }
$started = [DateTimeOffset]::UtcNow
$arguments = @('/Action:Export', "/SourceServerName:$SourceServer", '/SourceDatabaseName:OmsLab',
    '/SourceEncryptConnection:True', "/SourceTrustServerCertificate:$([bool]$TrustSourceCertificate)",
    "/TargetFile:$bacpac", '/OverwriteFiles:False', '/p:VerifyExtraction=True')
& SqlPackage @arguments
if ($LASTEXITCODE -ne 0) { throw "SqlPackage export failed with exit code $LASTEXITCODE." }
[pscustomobject]@{
    started_utc = $started.ToString('o')
    completed_utc = [DateTimeOffset]::UtcNow.ToString('o')
    elapsed_seconds = ([DateTimeOffset]::UtcNow - $started).TotalSeconds
    bacpac_sha256 = (Get-FileHash -LiteralPath $bacpac -Algorithm SHA256).Hash
    source_read_only_verified = $true
    result = 'Export completed; migration and business validation still pending'
} | ConvertTo-Json | Set-Content (Join-Path $OutputDirectory 'export-result.json') -Encoding utf8
