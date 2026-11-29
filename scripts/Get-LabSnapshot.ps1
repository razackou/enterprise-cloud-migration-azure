[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Server,
    [Parameter(Mandatory)][string]$OutputFile,
    [string]$Database = 'OmsLab',
    [switch]$Entra,
    [switch]$TrustSourceCertificate
)
$ErrorActionPreference = 'Stop'
Import-Module SqlServer -MinimumVersion 22.0 -ErrorAction Stop
if ($Entra -and $TrustSourceCertificate) { throw 'Do not bypass certificate validation for Azure SQL.' }
if (Test-Path -LiteralPath $OutputFile) { throw 'Snapshot file already exists. Preserve the earlier evidence.' }
$parameters = @{
    ServerInstance = $Server
    Database = $Database
    InputFile = (Join-Path $PSScriptRoot '../sql/03-snapshot.sql')
    Encrypt = 'Mandatory'
    TrustServerCertificate = [bool]$TrustSourceCertificate
    MaxCharLength = 10000000
    AbortOnError = $true
    QueryTimeout = 120
    ErrorAction = 'Stop'
}
if ($Entra) {
    $token = & az account get-access-token --resource https://database.windows.net/ --query accessToken -o tsv
    if ($LASTEXITCODE -ne 0) { throw 'Azure CLI authentication failed.' }
    $parameters.AccessToken = $token
}
try {
    $rows = @(Invoke-Sqlcmd @parameters)
    if ($rows.Count -ne 1) { throw 'Expected exactly one snapshot result row.' }
    $json = [string]$rows[0].SnapshotJson
    $json | ConvertFrom-Json | Out-Null
    $directory = Split-Path -Parent ([IO.Path]::GetFullPath($OutputFile))
    New-Item -ItemType Directory -Path $directory -Force | Out-Null
    $json | Set-Content -LiteralPath $OutputFile -Encoding utf8
} finally {
    $token = $null
    $parameters.Remove('AccessToken')
}
