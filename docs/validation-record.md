# Validation record

Dates: 2026-11-28 and 2026-11-29 (America/Toronto). Local Python tests use in-memory fixtures. Runtime observations below come from VMware and Azure.

## Tools observed

| Tool | Version |
|---|---|
| Terraform | 1.17.1, Windows AMD64 |
| AzureRM provider | 4.81.0; lock files included in both roots |
| Azure CLI | 2.93.0 |
| Vagrant / VMware provider | 2.4.9 / vagrant-vmware-desktop 3.0.5 |
| VMware Workstation | 25.0.1.25219725 |
| Guest SQL Server | 2022 Developer, 16.0.1000.6 (base media; servicing update remains pending) |
| Guest SqlServer module / SqlPackage | 22.4.5.1 / 170.4.83.3 |

## Completed local checks

| Check | Observed result |
|---|---|
| Terraform initialization | Both roots initialized against the published AzureRM provider |
| Terraform validation | Both roots valid, with deprecated properties corrected |
| PowerShell parsing | Five migration/certificate scripts and the guest provisioning script parsed successfully |
| Workflow YAML parsing | Both workflow definitions parsed successfully |
| Python unit tests | Eight passed |
| Network inventory | Proposed hub, spoke and P2S pool do not overlap observed VMware NAT, host-only or Ethernet LAN networks |
| Git exclusions | Actual variable files, plans, local evidence, state and package directories excluded |

The Python tests cover overlapping networks, malformed/IPv6 inputs, missing rows, duplicate primary keys, incomplete snapshots, benign row reordering, and corruption that preserves both row count and the total amount.

Reproduce the offline checks:

```powershell
terraform fmt -check -recursive infra
terraform -chdir=infra/bootstrap init -backend=false -input=false -lockfile=readonly
terraform -chdir=infra/bootstrap validate
terraform -chdir=infra/lab init -backend=false -input=false -lockfile=readonly
terraform -chdir=infra/lab validate
python -m unittest discover -s tests -v
```

Use a clean checkout for the `-backend=false` checks so a previously configured real backend is not mixed with offline validation.

## Azure and runtime status

| Stage | Status |
|---|---|
| Subscription access and operator permissions | Verified against the selected subscription |
| Required Azure resource providers | Registered |
| Bootstrap plan | 10 additions, no changes or deletions |
| Bootstrap apply | Passed: 10 managed resources; repeat plan reported no changes; bootstrap state migrated to its separate Azure backend key |
| Base lab resource apply | Passed: 20 managed resources; Azure SQL Ready and both private endpoint connections Approved; repeat plan reported no changes before the VPN deployment |
| VMware source VM | Created and running through Vagrant; Windows Server 2022 Standard box 2607.0.0; hostname ECMA-SQL01; 4 vCPU and 8 GB RAM verified |
| Management connectivity | Direct WinRM to the guest NAT address verified; no listeners on host ports 2222, 53389, 55985 or 55986 after disabling inherited forwarding |
| Guest restart and repeat provisioning | `vagrant reload --provision` passed; existing OmsLab preserved with the same expected row counts and earlier idempotency evidence |
| VPN deployment and connection, November 29 | Terraform added three VPN resources and updated both peerings. A repeat plan reported no changes. The guest connected through the Azure-generated native IKEv2 profile using its client certificate. The split tunnel installed routes to the hub and spoke. |
| Private DNS / SQL / Key Vault request checks, November 29 | Passed from the guest. The resolver at `10.60.1.4` returned the exact private IPs for Azure SQL (`10.61.2.5`) and Key Vault (`10.61.2.4`). An authenticated SQL query succeeded and Key Vault returned HTTP 200 for an authenticated metadata request. |
| Public access without VPN, November 29 | Denied for both services. The SQL hostname resolved publicly and SQL explicitly rejected the query because public access was disabled. An authenticated Key Vault request returned HTTP 403 with `ForbiddenByConnection`. |
| GitHub Actions runtime | Not run; workflow source only |
| SQL seed and invoice idempotency | Passed on VMware SQL Server: 100 customers, 1,000 orders and 1,000 invoices; identical full-row snapshots after two batch runs |
| Source-only export rehearsal, November 29 | Passed. SQL rejected a write in `READ_ONLY` with error 3906. SqlPackage exported `OmsLab` in 5.02 seconds, the source returned to `READ_WRITE`, and complete row snapshots matched. |
| Offline export/import and row comparison, November 29 | Passed. Imported the BACPAC into the empty Azure SQL database over VPN using Entra authentication. Both complete snapshots matched for 100 customers, 1,000 orders and 1,000 invoices. |
| Source write recovery, November 29 | Passed at database level. Before export the read-only fence rejected a write. After reopening the source, an insert inside a rolled-back transaction succeeded and left all 1,000 original orders intact. Application routing and scheduler rollback remain pending. |
| Azure SQL point-in-time restore, November 29 | Passed. Azure created `OmsLab-restore-20261129` in 28 minutes and 4 seconds. All 2,100 restored rows matched the migrated snapshot. |

### Deployment exceptions

SQL creation in Canada Central returned `ProvisioningDisabled`. The failed server name remained associated with that region, so the successful retry used a different SQL server name in Canada East. Networks, resolver, Key Vault and private endpoints remain in Canada Central. Cross-region private endpoints are supported, but this layout is a subscription-capacity workaround and does not implement regional recovery. [Microsoft private endpoint overview](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-overview).

Azure SQL public access is disabled and its minimum TLS version is 1.2. Key Vault public access is disabled, with RBAC and purge protection enabled. The same operator's requests were denied without VPN and succeeded over the private connection. The test with a separate connected identity without a data role remains pending.

### Source provisioning

`vagrant up --provider=vmware_desktop` created the VM; `vagrant provision` completed SQL Server, SqlPackage, Azure CLI, the SqlServer module and the synthetic database. Guest evidence was recorded at `2026-11-29T02:31:49Z` (November 28 in America/Toronto). The invoice test compared the SHA-256 hashes of complete ordered row snapshots before and after a second execution. Guest evidence resides under `C:\Lab\evidence`.

Repeat provisioning completed at `2026-11-29T02:33:19Z`. Both invoice snapshots and the provisioning result were retrieved into the ignored `.lab/vmware-evidence/` directory. The host-side `lab_checks.py compare` independently returned `match` for all 2,100 rows, with canonical SHA-256 `40b66b7c35e0e9a3a38c233c1dc49dff25081ebde94153fd2cf42171cfc7844f`. No management port forwards were listening after the restart. These results were obtained from the current working tree; no new published revision or GitHub workflow run is claimed.

The SQL bootstrap GUI downloader stalled under WinRM. The provisioner now reads the ISO location from that Microsoft-signed bootstrap's embedded manifest, downloads directly from Microsoft, checks the expected file size and validates the mounted setup executable's signature. It records a SHA-256 media fingerprint locally. SQL TCP is disabled; source operations use local Windows authentication. This disposable development image and SQL base media do not constitute a patched production baseline.

### November 29 migration rehearsal

The VM connected to the VPN, validated private DNS for both services and queried the Azure SQL target before import. The target contained zero user tables. Windows directed DNS requests for the exact two lab hostnames to the Azure private resolver.

SqlPackage exported the fenced source in 4.89 seconds and imported it into Azure SQL in 123.28 seconds. The snapshot files had SHA-256 `30E8CAC3BD9E928F711FEE64A1167B18B6ECAD80DD446F98491893D105FE3109`. The host comparison independently matched every row under canonical hash `40b66b7c35e0e9a3a38c233c1dc49dff25081ebde94153fd2cf42171cfc7844f`. The source was in read-only mode for 129.52 seconds, from `15:43:24Z` to `15:45:33Z`, and returned to `READ_WRITE`. The rehearsal kept application traffic outside its scope. Evidence is under `C:\Lab\evidence\azure-rehearsal-20261129T154324Z` and `.lab/migration-20261129/`.

### November 29 point-in-time restore

The selected point was `2026-11-29T15:45:34Z`, after the import and row validation. Azure CLI submitted the restore at `15:47:27Z` and completed at `16:15:31Z` (1,683.96 seconds). The verification from VMware at `16:40:36Z` read the restored database over the private connection. Its full snapshot matched the migrated database and had SHA-256 `30E8CAC3BD9E928F711FEE64A1167B18B6ECAD80DD446F98491893D105FE3109`.

The elapsed time covers the Azure restore operation. The later comparison verified the recovered data. Enterprise recovery objectives and regional failover require separate tests. The restored database remains available and must be included in the lab cleanup inventory.

## Limits of current evidence

The first source-only rehearsal produced a BACPAC and matching before/after source snapshots at `C:\Lab\evidence\source-export-20261129T152114Z`. The measured duration covers export. The complete migration rehearsal used a fresh export and measured the source write fence separately. Application rollback still requires an application and job scheduler.

Terraform validation establishes configuration/schema validity, not Azure capacity, permissions for every action or working network connectivity. A Terraform apply establishes resource provisioning, not business recovery. P2S connectivity is scoped to its client; site-to-site, full application modernization, regional failover and enterprise RTO/RPO remain outside the completed evidence.

Raw local configuration and execution records belong in `.lab/` or ignored Terraform files. Publish sanitized results with exact dataset size, timestamps, commands, expected/actual outcomes and a source revision after each runtime test.
