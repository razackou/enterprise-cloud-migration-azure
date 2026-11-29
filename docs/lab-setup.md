# VMware Workstation to Azure validation lab

This guide reproduces the VMware-to-Azure lab and its private access, SQL migration and restore checks. The [validation record](validation-record.md) captures the observed results.

## Selected topology

```mermaid
flowchart LR
    VM[Windows SQL VM - VMware NAT] -->|P2S VPN initiated by guest| VPN[Azure VPN Gateway]
    VPN --> HUB[Hub VNet and DNS Resolver]
    HUB -->|Peering with gateway transit| SPOKE[Spoke VNet]
    SPOKE --> PE[Private endpoints]
    PE --> SQL[(Azure SQL - OmsLab)]
    PE --> KV[Key Vault]
    RUNNER[Dedicated Windows runner] -->|OIDC and restricted state endpoint| STATE[Terraform state]
```

The P2S connection proves host-to-Azure private connectivity. It does **not** prove a site-to-site tunnel, domain synchronization or routing for every LAN host. Microsoft documents P2S as an option without an on-premises VPN device or public-facing IP. [P2S guidance](https://learn.microsoft.com/en-us/azure/vpn-gateway/point-to-site-certificate-gateway).

## 1. Create the source VM

Use the [Vagrant source configuration](../lab/vmware/README.md) from the Windows workstation:

```powershell
cd lab/vmware
vagrant up --provider=vmware_desktop
vagrant status
```

The pinned community development box is for this disposable lab. It is not a hardened production image. Selected configuration:

| Setting | Value |
|---|---|
| Name | `ECMA-SQL01` |
| Hypervisor | VMware Workstation |
| OS | Windows Server 2022 Standard, Vagrant box version 2607.0.0 |
| Compute | 4 vCPU, 8 GB RAM |
| Disk | Base box disk; observed C: capacity approximately 125 GiB |
| Networking | VMware NAT / VMnet8; no host management or SQL port forwarding |
| Database | SQL Server 2022 Developer, default instance, Windows authentication |
| Dataset | Repository's synthetic customers, orders and invoices |

Developer edition is for development/test use. [SQL Server edition documentation](https://learn.microsoft.com/en-us/sql/sql-server/editions-and-components-of-sql-server-2022?view=sql-server-ver16).

Install Windows updates and VMware Tools. Record the VM's IP, SQL version and installed tool versions. The workstation's VMnet8 network was observed as `192.168.239.0/24`; recheck before deployment if VMware settings change. No fixed guest IP is assumed.

Vagrant copies `.sql` and `.ps1` files from `sql/` and `scripts/` to `C:\Lab` and installs SQL Server, Azure CLI, SqlPackage and the `SqlServer` PowerShell module v22 or newer. Run the source scripts in guest Windows PowerShell. Copy the snapshots to the host to run the repository's Python comparison. [SqlPackage installation](https://learn.microsoft.com/en-us/sql/tools/sqlpackage/sqlpackage-download?view=sql-server-ver17).

Add your Windows user as a SQL administrator for this disposable lab. Source scripts use Windows integrated authentication and require no SQL password. The optional `-TrustSourceCertificate` switch is a documented exception for a local self-signed SQL certificate; never use it for Azure SQL.

## 2. Verify networks and prepare the VPN certificate

From the repository, substitute the actual local ranges if different:

```powershell
python scripts/lab_checks.py networks --local 192.168.239.0/24 192.168.31.0/24 192.168.20.0/24
```

Vagrant already runs the certificate script under the guest's `vagrant` account, placing the public root and thumbprint record in `C:\Lab\evidence\certificates`. Do not regenerate an existing root. For a manually prepared VM, run the script in PowerShell; it creates a root and client certificate in the current user's certificate store and exports only the public root:

```powershell
./scripts/New-LabVpnCertificate.ps1
```

Copy the public root file from `C:\Lab\evidence\certificates` for Vagrant, or from `.lab/certificates` for the manual example, to the deployment workstation. Keep the non-exportable private keys in the VM certificate store. Save the thumbprints so the certificates can be identified or revoked. [Microsoft P2S certificate guidance](https://learn.microsoft.com/en-us/azure/vpn-gateway/vpn-gateway-certificates-point-to-site).

## 3. Bootstrap state and federated deployment identity

Run as the human operator with rights to create the lab resource groups and role assignments. Use an explicit subscription; do not rely on an unrelated CLI default.

```powershell
az login
az account set --subscription YOUR_SUBSCRIPTION_ID
az ad signed-in-user show --query id -o tsv
```

Register these resource providers if needed: `Microsoft.Network`, `Microsoft.Sql`, `Microsoft.KeyVault`, `Microsoft.Storage`, `Microsoft.ManagedIdentity`. Verify each registration reaches `Registered` before deploying. Provider auto-registration is disabled so the CI identity does not need subscription-wide registration rights.

Copy `infra/bootstrap/bootstrap.example.tfvars` to `bootstrap.tfvars` in the same folder. Set a globally distinctive prefix, subscription, owner and the **public outbound IPv4** shared by your workstation and dedicated runner. Do not use the private VMware IP for the state-storage firewall rule.

```powershell
terraform -chdir=infra/bootstrap init
terraform -chdir=infra/bootstrap plan '-var-file=bootstrap.tfvars' '-out=bootstrap.tfplan'
terraform -chdir=infra/bootstrap apply bootstrap.tfplan
terraform -chdir=infra/bootstrap output
```

Bootstrap creates two dedicated resource groups, an Entra-authenticated state account and a user-assigned identity federated to this repository's `lab` GitHub environment. State storage uses TLS and a single public egress-IP allowlist; shared-key authentication and public blobs are disabled. This explicit lab exception avoids needing a VPN to bootstrap its own state. If the WAN address changes, update the allowlist through bootstrap before accessing the backend.

The CI identity has Contributor and Role Based Access Control Administrator **only at the lab resource group**, plus Storage Blob Data Contributor on the state container. Role administration is required by the Key Vault role assignment and is still a powerful permission; use a dedicated lab scope. It has no subscription-wide Owner role.

If a new storage data role has not propagated, wait for propagation and retry the failed bootstrap operation; do not enable storage keys or open the firewall.

Once bootstrap is created, migrate its local state to the same account using a **separate key**. Create an ignored `infra/bootstrap/backend_override.tf` containing:

```hcl
terraform {
  backend "azurerm" {
    use_azuread_auth = true
  }
}
```

Create `infra/bootstrap/state.backend.hcl` with the state resource group, storage account, container `tfstate` and key `bootstrap.terraform.tfstate`. Run `terraform -chdir=infra/bootstrap init -migrate-state '-backend-config=state.backend.hcl'` and confirm the migration. Retain a protected local recovery copy. Never use the same backend key for both roots.

On a new checkout resuming this existing environment, create that override/backend configuration and run `init` **before** planning bootstrap. Do not attempt to recreate bootstrap resources using an empty local state. The override is intentionally ignored so a fresh user's initial bootstrap does not depend on an account that does not yet exist.

## 4. Deploy the lab

Copy `infra/lab/lab.example.tfvars` to `lab.tfvars` and populate the bootstrap resource-group output and the Entra administrator's name/object ID. Use the human administrator (or a dedicated group) for SQL, not the CI identity. Copy the public root certificate text into `vpn_root_certificate` and set `enable_vpn = true` once the address-overlap check passes.

Copy `state.example.backend.hcl` to `state.backend.hcl` and populate the bootstrap outputs. These real input files are ignored by Git.

```powershell
terraform -chdir=infra/lab init '-backend-config=state.backend.hcl'
terraform -chdir=infra/lab plan '-var-file=lab.tfvars' '-out=lab.tfplan'
terraform -chdir=infra/lab apply lab.tfplan
terraform -chdir=infra/lab output
```

The deployed networks and Key Vault use Canada Central. SQL S0 uses Canada East because SQL provisioning in Canada Central was denied for this subscription; `sql_location` and `sql_server_name` support this explicit override. Its private endpoint remains in the Canada Central spoke. This is a capacity workaround, not regional DR. Other selections are local SQL backup storage, a VpnGw1AZ gateway when enabled, and an inbound DNS resolver. A configuration with `enable_vpn = false` can provision the private services but does not provide access from VMware. Gateway provisioning may take substantially longer than other resources.

## 5. Connect the guest and validate DNS/access

After the gateway and peering are provisioned, download the VPN client profile from the Azure VPN Gateway's **Point-to-site configuration**. Install/import the appropriate client profile in the same VM/user that holds the client certificate. Use a supported Windows IKEv2 client or Azure VPN Client/OpenVPN profile. Download a new profile if routes change.

The lab used `WindowsPowershell/VpnProfileSetup.ps1` from Azure's generated package to create the native IKEv2 profile in the `vagrant` desktop session. An AMD64 installer is also available in the package. Connect from that user session. [Microsoft client setup](https://learn.microsoft.com/en-us/azure/vpn-gateway/point-to-site-vpn-client-certificate#windows).

Record the actual VPN route table. It must include the hub, spoke and DNS resolver address. Connect the VPN from **inside the VMware VM**; a tunnel on the host alone does not guarantee guest routing.

Resolve the SQL and Key Vault hostnames using the `dns_resolver_ip` output. Then configure the VM's VPN DNS or add Windows NRPT rules for the exact SQL and Key Vault hostnames to send those queries to the resolver. Record any NRPT rules you add and remove those specific rules during cleanup.

```powershell
Resolve-DnsName YOUR_SQL_SERVER.database.windows.net -Server YOUR_RESOLVER_IP
Resolve-DnsName YOUR_VAULT.vault.azure.net -Server YOUR_RESOLVER_IP
# After VPN DNS/NRPT configuration, repeat without -Server.
Test-NetConnection YOUR_SQL_SERVER.database.windows.net -Port 1433
```

Both names must resolve to the exact corresponding private endpoint IPs from Terraform outputs. The lab selects SQL's Proxy connection policy to keep the SQL data connection on port 1433.

For Key Vault, sign in as the configured operator and test an authenticated metadata request from the connected VM. Separately disconnect the VPN and verify both services reject public access. To extend identity coverage, repeat the connected request with a distinct identity that has no Key Vault data role. Record the service error reason to distinguish authorization from network denial.

## 6. Create data, prove batch idempotency and fence the source

Vagrant performs the seed and idempotency test automatically. Inspect `C:\Lab\evidence\provision-result.json` and `batch-idempotency.txt` before proceeding. Do not recreate or reseed an existing database. The following commands describe the equivalent steps for a fresh manual VM; from the copied source directory (`C:\Lab`):

```powershell
Import-Module SqlServer
Invoke-Sqlcmd -ServerInstance localhost -Database master -Query 'CREATE DATABASE OmsLab;' -TrustServerCertificate -AbortOnError
Invoke-Sqlcmd -ServerInstance localhost -Database OmsLab -InputFile sql/01-seed.sql -TrustServerCertificate -AbortOnError
Invoke-Sqlcmd -ServerInstance localhost -Database OmsLab -InputFile sql/02-process-invoices.sql -TrustServerCertificate -AbortOnError
./scripts/Get-LabSnapshot.ps1 -Server localhost -OutputFile .lab/batch-first.json -TrustSourceCertificate
Invoke-Sqlcmd -ServerInstance localhost -Database OmsLab -InputFile sql/02-process-invoices.sql -TrustServerCertificate -AbortOnError
./scripts/Get-LabSnapshot.ps1 -Server localhost -OutputFile .lab/batch-second.json -TrustSourceCertificate
```

Copy both snapshots to the host repository's `.lab/` directory, then compare them from the repository root:

```powershell
python scripts/lab_checks.py compare .lab/batch-first.json .lab/batch-second.json
```

The expected counts are 100 customers, 1,000 orders and 1,000 invoices. The second batch run should preserve every row. The [validation record](validation-record.md#source-provisioning) shows the observed result.

Stop every writer, close SQL sessions using OmsLab and record the start of the write outage. From `master`, fence the source with `ALTER DATABASE OmsLab SET READ_ONLY;` after draining transactions. Do not use forced rollback as a substitute for draining business work. Confirm that an attempted insert is rejected.

The target has only the administrator configured and no application writer. Keep that boundary until data checks pass; an administrator can still write, so do not run mutating target smoke tests prematurely.

## 7. Export, import and compare

Run these commands from `C:\Lab` in the guest's Windows desktop session. Before importing, verify the Azure SQL hostname resolves to the expected private IP and that the target is empty.

```powershell
./scripts/Export-LabDatabase.ps1 -SourceServer localhost -OutputDirectory .lab/rehearsal-01 -TrustSourceCertificate
./scripts/Get-LabSnapshot.ps1 -Server localhost -OutputFile .lab/rehearsal-01/source.json -TrustSourceCertificate
./scripts/Import-LabDatabase.ps1 -TargetServer YOUR_SQL_SERVER.database.windows.net -Bacpac .lab/rehearsal-01/OmsLab.bacpac -TenantId YOUR_TENANT_ID -OutputDirectory .lab/import-01
az login --tenant YOUR_TENANT_ID
./scripts/Get-LabSnapshot.ps1 -Server YOUR_SQL_SERVER.database.windows.net -Entra -OutputFile .lab/import-01/target.json
```

Copy the two snapshots into the corresponding directories under `.lab/` on the host, then run the comparison from the repository root:

```powershell
python scripts/lab_checks.py compare .lab/rehearsal-01/source.json .lab/import-01/target.json
```

SqlPackage exports require a consistent source and imports require a new or empty database. The scripts enforce source read-only state and preserve prior evidence files. A failed partial import needs investigation and a fresh empty target before retrying; there is no automatic drop/recreate. [Export requirements](https://learn.microsoft.com/en-us/sql/tools/sqlpackage/sqlpackage-export?view=sql-server-ver17), [import requirements](https://learn.microsoft.com/en-us/sql/tools/sqlpackage/sqlpackage-import?view=sql-server-ver17).

To reuse an existing guest Azure CLI sign-in, pass `-UseAzureCli` to the import script. Run both `az login --tenant YOUR_TENANT_ID` and the import in the guest's Windows desktop session. The tested Vagrant WinRM session can read the selected account metadata but cannot decrypt the desktop session's token cache. The CLI mode expects SqlPackage with Azure.Identity 1.15 or newer to select `AzureCliCredential` explicitly. [Azure Identity credential selection](https://learn.microsoft.com/en-us/dotnet/azure/sdk/authentication/credential-chains).

Record export/import durations separately from the total write outage. The latter ends only when the chosen authoritative database accepts validated business writes. Rehearse the pre-write source rollback in the [runbook](cutover-runbook.md) before a second rehearsal enables target writes. Post-write reconciliation is not automated by these scripts.

## 8. Restore test

After import, save a target snapshot and verify that its corresponding restore point is available. From the authenticated workstation, restore to a **new** database:

```powershell
./scripts/Restore-LabDatabase.ps1 -SubscriptionId YOUR_SUBSCRIPTION_ID -ResourceGroup YOUR_LAB_RG -ServerName YOUR_SQL_SERVER -DestinationName OmsLab-restore-01 -RestoreTime 'REPLACE_WITH_AVAILABLE_UTC_TIMESTAMP'
```

In the connected guest's Windows desktop session, run from `C:\Lab`:

```powershell
./scripts/Get-LabSnapshot.ps1 -Server YOUR_SQL_SERVER.database.windows.net -Database OmsLab-restore-01 -Entra -OutputFile .lab/restore/restored.json
```

Copy that snapshot to `.lab/restore/` on the host and compare it with the migrated snapshot:

```powershell
python scripts/lab_checks.py compare .lab/import-01/target.json .lab/restore/restored.json
```

The comparison is meaningful only if the baseline matches the selected recovery point. Preserve a timeline of known test writes if measuring data loss. The restore script records operation time, not verified RTO/RPO. The restored database is outside Terraform state and must be included in cleanup inventory. [Azure CLI restore reference](https://learn.microsoft.com/en-us/cli/azure/sql/db?view=azure-cli-latest#az-sql-db-restore).

## 9. GitHub Actions

`validate.yml` performs checks on GitHub-hosted runners without Azure credentials. `deploy-lab.yml` is manual and executes only on `main` using a dedicated Windows runner labeled `azure-lab`. Do not use that runner for pull requests or install it on the SQL source VM. Its public outbound IP must match the state allowlist.

Create the GitHub environment `lab`, restrict it to `main`, and configure these environment variables:

| Variable | Value |
|---|---|
| `AZURE_CLIENT_ID` | Bootstrap `github_client_id` output |
| `AZURE_TENANT_ID` | Bootstrap tenant output |
| `AZURE_SUBSCRIPTION_ID` | Explicit lab subscription |
| `STATE_RESOURCE_GROUP` | Bootstrap state RG output |
| `STATE_STORAGE_ACCOUNT` | Bootstrap state account output |

Set the environment secret `LAB_TFVARS_JSON` to the JSON representation of your actual lab variables. It contains configuration, not a deployment client secret. The VPN field contains only a public certificate. The identity trusts `repo:razackou/enterprise-cloud-migration-azure:environment:lab`.

Run `plan` first. An `apply` run generates and applies its own saved plan; it does not silently reuse a stale plan from another run. The workflow removes its temporary variable and plan files. No runtime workflow success is claimed until a run URL and result are recorded.

## 10. Cleanup and evidence

Keep raw local records in `.lab/` (ignored). Publish a sanitized report with tool versions, commit/revision, test results, timestamps and limitations. Never publish tokens, state files, BACPACs or private certificate keys.

Before teardown, retain source data and any evidence needed. Inventory restored databases and other resources outside Terraform state. `terraform destroy` on `infra/lab` removes its SQL server and therefore databases beneath it, including restore copies; review that plan before execution. It leaves the bootstrap resource groups, state account and CI identity.

After the lab root is empty, retain protected copies of both state files and migrate the bootstrap state to a local backend before planning bootstrap removal. This lets Terraform finish updating state after it deletes the storage account. Key Vault purge protection retains a deleted vault for its retention interval. Review the bootstrap plan for both dedicated resource groups, the state account and the federated identity.

If retaining the guest, disconnect the VPN and remove only the lab's DNS rules, profile and certificates. If removing the guest, preserve the required evidence first and run `vagrant destroy` from `lab/vmware`. Check residual Azure resources and billing after deletion. [Terraform backend migration](https://developer.hashicorp.com/terraform/language/backend).
