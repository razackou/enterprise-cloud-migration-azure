# Run inside the Windows VMware guest that will initiate the P2S tunnel.
[CmdletBinding()]
param([string]$OutputDirectory = '.lab/certificates')
$ErrorActionPreference = 'Stop'
if (Get-ChildItem Cert:\CurrentUser\My | Where-Object Subject -eq 'CN=ECMA-Lab-Root') {
    throw 'ECMA-Lab-Root already exists. Reuse its public certificate; do not silently create another root.'
}
$root = New-SelfSignedCertificate -Type Custom -Subject 'CN=ECMA-Lab-Root' `
    -KeySpec Signature -KeyExportPolicy NonExportable -KeyUsage CertSign `
    -KeyUsageProperty Sign -KeyLength 2048 -HashAlgorithm sha256 `
    -NotAfter (Get-Date).AddMonths(6) -CertStoreLocation Cert:\CurrentUser\My
$client = New-SelfSignedCertificate -Type Custom -Subject 'CN=ECMA-Lab-Client' `
    -DnsName 'ECMA-Lab-Client' -KeySpec Signature -KeyExportPolicy NonExportable `
    -KeyLength 2048 -HashAlgorithm sha256 -KeyUsage DigitalSignature `
    -NotAfter (Get-Date).AddMonths(3) -CertStoreLocation Cert:\CurrentUser\My `
    -Signer $root -TextExtension @('2.5.29.37={text}1.3.6.1.5.5.7.3.2')
New-Item -ItemType Directory -Path $OutputDirectory -Force | Out-Null
[Convert]::ToBase64String($root.RawData) | Set-Content (Join-Path $OutputDirectory 'vpn-root-public.txt') -Encoding ascii
[pscustomobject]@{
    root_thumbprint = $root.Thumbprint
    client_thumbprint = $client.Thumbprint
    public_certificate_file = (Join-Path $OutputDirectory 'vpn-root-public.txt')
    private_keys = 'Non-exportable; retained in this user certificate store'
} | ConvertTo-Json | Set-Content (Join-Path $OutputDirectory 'certificate-record.json') -Encoding utf8
Write-Output "Public root certificate written to $OutputDirectory. Private keys remain on this VM."
