[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$SubscriptionId,
    [Parameter(Mandatory)][string]$ResourceGroup,
    [Parameter(Mandatory)][string]$ServerName,
    [Parameter(Mandatory)][ValidatePattern('^OmsLab-restore-[a-zA-Z0-9-]+$')][string]$DestinationName,
    [Parameter(Mandatory)][DateTimeOffset]$RestoreTime,
    [string]$OutputDirectory = '.lab/restore'
)
$ErrorActionPreference = 'Stop'
if ($RestoreTime -ge [DateTimeOffset]::UtcNow) { throw 'Restore time must be in the past and within the available retention window.' }
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
$record = Join-Path $OutputDirectory 'restore-result.json'
if (Test-Path -LiteralPath $record) { throw 'Use a new output directory to preserve previous results.' }
$started = [DateTimeOffset]::UtcNow
$result = & az sql db restore --subscription $SubscriptionId --resource-group $ResourceGroup `
    --server $ServerName --name OmsLab --dest-name $DestinationName `
    --time $RestoreTime.UtcDateTime.ToString('yyyy-MM-ddTHH:mm:ssZ') --output json
if ($LASTEXITCODE -ne 0) { throw 'Restore failed. Preserve the Azure error and check available restore points.' }
$database = ($result -join "`n") | ConvertFrom-Json
[pscustomobject]@{
    started_utc = $started.ToString('o')
    completed_utc = [DateTimeOffset]::UtcNow.ToString('o')
    elapsed_seconds = ([DateTimeOffset]::UtcNow - $started).TotalSeconds
    requested_restore_point_utc = $RestoreTime.UtcDateTime.ToString('o')
    restored_database = $database.name
    result = 'Restore request completed; verify known records before declaring recovery successful'
} | ConvertTo-Json | Set-Content $record -Encoding utf8
