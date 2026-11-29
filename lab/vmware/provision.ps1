# Runs only inside the disposable Vagrant guest. Reruns preserve OmsLab data.
$ErrorActionPreference = 'Stop'
$ProgressPreference = 'SilentlyContinue'
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12
$labRoot = 'C:\Lab'
$media = Join-Path $labRoot 'media'
New-Item -ItemType Directory -Path $media,(Join-Path $labRoot 'evidence') -Force | Out-Null
if (!(Test-Path C:\Lab\evidence\certificates\vpn-root-public.txt)) {
    & C:\Lab\scripts\New-LabVpnCertificate.ps1 -OutputDirectory C:\Lab\evidence\certificates
}

function Get-LabDownload {
    param([string]$Uri, [string]$Destination)
    if (!(Test-Path -LiteralPath $Destination)) {
        Write-Output "Downloading $(Split-Path $Destination -Leaf)..."
        Invoke-WebRequest -Uri $Uri -OutFile "$Destination.partial" -UseBasicParsing -TimeoutSec 1800
        Move-Item -LiteralPath "$Destination.partial" -Destination $Destination
    }
}

function Assert-MicrosoftSignature {
    param([string]$Path)
    $signature = Get-AuthenticodeSignature -FilePath $Path
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Subject -notmatch 'O=Microsoft Corporation') {
        throw "The installer does not have a valid Microsoft signature: $Path"
    }
}

function Invoke-LabInstaller {
    param([string]$Path, [string[]]$Arguments)
    $process = Start-Process -FilePath $Path -ArgumentList $Arguments -WindowStyle Hidden -PassThru
    if (!$process.WaitForExit(1800000)) {
        throw "Installer exceeded 30 minutes: $Path. Inspect the guest before retrying."
    }
    $process.Refresh()
    if ($process.ExitCode -notin @(0,3010)) { throw "Installer failed: $Path (exit $($process.ExitCode))." }
    if ($process.ExitCode -eq 3010) {
        'A guest reboot was requested by an installer.' | Set-Content C:\Lab\reboot-required.txt
    }
}

# Management is via WinRM through the NAT adapter; no SQL/SSH port forwarding.
$ssh = Get-Service sshd -ErrorAction SilentlyContinue
if ($ssh) {
    Stop-Service sshd -ErrorAction SilentlyContinue
    Set-Service sshd -StartupType Disabled
}

if (!(Get-Service MSSQLSERVER -ErrorAction SilentlyContinue)) {
    $bootstrap = Join-Path $media 'SQL2022-SSEI-Dev.exe'
    Get-LabDownload 'https://go.microsoft.com/fwlink/?linkid=2215158' $bootstrap
    Assert-MicrosoftSignature $bootstrap
    # Read the ISO URL and size from the signed Microsoft bootstrap's embedded
    # manifest. Its GUI downloader can stall under WinRM; never execute it here.
    $bootstrapText = [Text.Encoding]::UTF8.GetString([IO.File]::ReadAllBytes($bootstrap))
    $isoManifest = [regex]::Matches($bootstrapText, '(?s)<ReliableFile>.*?</ReliableFile>') |
        Where-Object { $_.Value.Contains('<FileName>SQLServer2022-x64-ENU-Dev.iso</FileName>') } |
        Select-Object -First 1
    if (!$isoManifest) { throw 'SQL Developer ISO not found in signed Microsoft manifest.' }
    [xml]$metadata = $isoManifest.Value
    $isoUri = "$($metadata.ReliableFile.DownloadRoot)/$($metadata.ReliableFile.FileName)"
    if (([uri]$isoUri).Host -ne 'download.microsoft.com' -or ([uri]$isoUri).Scheme -ne 'https') {
        throw 'Unexpected SQL media origin.'
    }
    $isoPath = Join-Path $media 'SQLServer2022-x64-ENU-Dev.iso'
    Get-LabDownload $isoUri $isoPath
    $iso = Get-Item -LiteralPath $isoPath
    if ($iso.Length -ne [long]$metadata.ReliableFile.FileSize) { throw 'SQL ISO size does not match the Microsoft manifest.' }
    Get-FileHash -LiteralPath $isoPath -Algorithm SHA256 |
        Select-Object Algorithm,Hash | ConvertTo-Json | Set-Content C:\Lab\evidence\sql-media-hash.json
    $image = Mount-DiskImage -ImagePath $iso.FullName -PassThru
    try {
        $volume = $image | Get-Volume
        $setup = "$($volume.DriveLetter):\setup.exe"
        Assert-MicrosoftSignature $setup
        @'
[OPTIONS]
ACTION="Install"
FEATURES=SQLENGINE
INSTANCENAME="MSSQLSERVER"
SQLSVCACCOUNT="NT Service\MSSQLSERVER"
SQLSYSADMINACCOUNTS="BUILTIN\Administrators"
SQLSVCSTARTUPTYPE="Automatic"
TCPENABLED="0"
NPENABLED="0"
SQLMAXMEMORY="4096"
SQLSVCINSTANTFILEINIT="True"
UPDATEENABLED="False"
USEMICROSOFTUPDATE="False"
'@ | Set-Content C:\Lab\sql-install.ini -Encoding ascii
        Invoke-LabInstaller $setup @('/Q','/IACCEPTSQLSERVERLICENSETERMS','/ConfigurationFile=C:\Lab\sql-install.ini')
    } finally {
        Dismount-DiskImage -ImagePath $iso.FullName | Out-Null
    }
}
Start-Service MSSQLSERVER

if (!(Get-Module -ListAvailable SqlServer | Where-Object Version -ge ([version]'22.0'))) {
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Force | Out-Null
    Install-Module SqlServer -Scope AllUsers -Force -AllowClobber -Confirm:$false
}
Import-Module SqlServer -MinimumVersion 22.0

$sqlPackageDirectory = 'C:\Lab\tools\SqlPackage'
if (!(Test-Path (Join-Path $sqlPackageDirectory 'SqlPackage.exe'))) {
    $zip = Join-Path $media 'sqlpackage.zip'
    Get-LabDownload 'https://aka.ms/sqlpackage-windows' $zip
    Expand-Archive -LiteralPath $zip -DestinationPath $sqlPackageDirectory -Force
}
$machinePath = [Environment]::GetEnvironmentVariable('Path','Machine')
if ($machinePath -notlike "*$sqlPackageDirectory*") {
    [Environment]::SetEnvironmentVariable('Path',"$machinePath;$sqlPackageDirectory",'Machine')
}
$env:Path = "$env:Path;$sqlPackageDirectory"

if (!(Test-Path 'C:\Program Files\Microsoft SDKs\Azure\CLI2\wbin\az.cmd')) {
    $azureInstaller = Join-Path $media 'azure-cli.msi'
    Get-LabDownload 'https://aka.ms/installazurecliwindowsx64' $azureInstaller
    Assert-MicrosoftSignature $azureInstaller
    Invoke-LabInstaller 'msiexec.exe' @('/i',$azureInstaller,'/qn','/norestart')
}

$sqlParameters = @{
    ServerInstance = 'localhost'
    Encrypt = 'Mandatory'
    TrustServerCertificate = $true
    AbortOnError = $true
    ErrorAction = 'Stop'
}
$exists = Invoke-Sqlcmd @sqlParameters -Database master -Query "SELECT DB_ID(N'OmsLab') AS DatabaseId;"
if ($exists.DatabaseId -is [DBNull] -or $null -eq $exists.DatabaseId) {
    Invoke-Sqlcmd @sqlParameters -Database master -Query 'CREATE DATABASE OmsLab;'
    Invoke-Sqlcmd @sqlParameters -Database OmsLab -InputFile C:\Lab\sql\01-seed.sql
    Invoke-Sqlcmd @sqlParameters -Database OmsLab -InputFile C:\Lab\sql\02-process-invoices.sql
    & C:\Lab\scripts\Get-LabSnapshot.ps1 -Server localhost -OutputFile C:\Lab\evidence\batch-first.json -TrustSourceCertificate
    Invoke-Sqlcmd @sqlParameters -Database OmsLab -InputFile C:\Lab\sql\02-process-invoices.sql
    & C:\Lab\scripts\Get-LabSnapshot.ps1 -Server localhost -OutputFile C:\Lab\evidence\batch-second.json -TrustSourceCertificate
    if ((Get-FileHash C:\Lab\evidence\batch-first.json).Hash -ne (Get-FileHash C:\Lab\evidence\batch-second.json).Hash) {
        throw 'Running the invoice batch twice changed the data.'
    }
    'Passed: identical full-row JSON snapshots before/after the second invoice run.' |
        Set-Content C:\Lab\evidence\batch-idempotency.txt
} else {
    Write-Output 'OmsLab already exists. Preserving its data and earlier evidence.'
}

$summary = Invoke-Sqlcmd @sqlParameters -Database OmsLab -Query @'
SELECT CONVERT(nvarchar(128), SERVERPROPERTY('ProductVersion')) AS SqlVersion,
       CONVERT(nvarchar(128), SERVERPROPERTY('Edition')) AS SqlEdition,
       (SELECT COUNT(*) FROM dbo.Customers) AS Customers,
       (SELECT COUNT(*) FROM dbo.Orders) AS Orders,
       (SELECT COUNT(*) FROM dbo.Invoices) AS Invoices;
'@
if ($summary.Customers -ne 100 -or $summary.Orders -ne 1000 -or $summary.Invoices -ne 1000) {
    throw 'Unexpected OmsLab row counts. Inspect the existing database; provisioning will not overwrite it.'
}
[pscustomobject]@{
    timestamp_utc = [DateTimeOffset]::UtcNow.ToString('o')
    sql_version = [string]$summary.SqlVersion
    sql_edition = [string]$summary.SqlEdition
    customers = [int]$summary.Customers
    orders = [int]$summary.Orders
    invoices = [int]$summary.Invoices
    sqlserver_module = (Get-Module SqlServer).Version.ToString()
    sqlpackage_version = (& "$sqlPackageDirectory\SqlPackage.exe" /Version | Out-String).Trim()
    batch_idempotency_evidence = (Test-Path C:\Lab\evidence\batch-idempotency.txt)
    source_tcp = 'Disabled; use local Windows integrated authentication'
} | ConvertTo-Json | Set-Content C:\Lab\evidence\provision-result.json -Encoding utf8
Get-Content C:\Lab\evidence\provision-result.json
