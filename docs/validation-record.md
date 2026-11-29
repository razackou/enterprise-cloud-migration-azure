# Validation record

Date: 2026-11-28 (America/Toronto). This record distinguishes local checks, Azure provisioning and actual migration evidence. Local script tests use in-memory fixtures; they are not SQL execution results.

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
| Lab resource apply | Passed: 20 managed resources with VPN disabled; Azure SQL Ready and both private endpoint connections Approved; repeat plan reported no changes |
| VMware source VM | Created and running through Vagrant; Windows Server 2022 Standard box 2607.0.0; hostname ECMA-SQL01; 4 vCPU and 8 GB RAM verified |
| Management connectivity | Direct WinRM to the guest NAT address verified; no listeners on host ports 2222, 53389, 55985 or 55986 after disabling inherited forwarding |
| Guest restart and repeat provisioning | `vagrant reload --provision` passed; existing OmsLab preserved with the same expected row counts and earlier idempotency evidence |
| VPN client certificate and connection | Root/client generated in the guest; private keys retained there; gateway disabled and tunnel not tested |
| Private DNS / SQL / Key Vault request checks | Not run |
| GitHub Actions runtime | Not run; workflow source only |
| SQL seed and invoice idempotency | Passed on VMware SQL Server: 100 customers, 1,000 orders and 1,000 invoices; identical full-row snapshots after two batch runs |
| Offline export/import and row comparison | Not run |
| Pre-write rollback rehearsal | Not run |
| Azure SQL restore and recovery measurements | Not run |

### Deployment exceptions

SQL creation in Canada Central returned `ProvisioningDisabled`. The failed server name remained associated with that region, so the successful retry used a different SQL server name in Canada East. Networks, resolver, Key Vault and private endpoints remain in Canada Central. Cross-region private endpoints are supported, but this layout is a subscription-capacity workaround and does not implement regional recovery. [Microsoft private endpoint overview](https://learn.microsoft.com/en-us/azure/private-link/private-endpoint-overview).

Azure SQL public access is disabled and its minimum TLS version is 1.2. Key Vault public access is disabled, with RBAC and purge protection enabled. These resource settings were inspected; connected and denied data-plane request tests remain pending.

### Source provisioning

`vagrant up --provider=vmware_desktop` created the VM; `vagrant provision` completed SQL Server, SqlPackage, Azure CLI, the SqlServer module and the synthetic database. Guest evidence was recorded at `2026-11-29T02:31:49Z` (November 28 in America/Toronto). The invoice test compared the SHA-256 hashes of complete ordered row snapshots before and after a second execution. Guest evidence resides under `C:\Lab\evidence`.

Repeat provisioning completed at `2026-11-29T02:33:19Z`. Both invoice snapshots and the provisioning result were retrieved into the ignored `.lab/vmware-evidence/` directory. The host-side `lab_checks.py compare` independently returned `match` for all 2,100 rows, with canonical SHA-256 `40b66b7c35e0e9a3a38c233c1dc49dff25081ebde94153fd2cf42171cfc7844f`. No management port forwards were listening after the restart. These results were obtained from the current working tree; no new published revision or GitHub workflow run is claimed.

The SQL bootstrap GUI downloader stalled under WinRM. The provisioner now reads the ISO location from that Microsoft-signed bootstrap's embedded manifest, downloads directly from Microsoft, checks the expected file size and validates the mounted setup executable's signature. It records a SHA-256 media fingerprint locally. SQL TCP is disabled; source operations use local Windows authentication. This disposable development image and SQL base media do not constitute a patched production baseline.

## Limits of current evidence

Terraform validation establishes configuration/schema validity, not Azure capacity, permissions for every action or working network connectivity. A Terraform apply establishes resource provisioning, not business recovery. P2S connectivity is scoped to its client; site-to-site, full application modernization, regional failover and enterprise RTO/RPO remain outside the completed evidence.

Raw local configuration and execution records belong in `.lab/` or ignored Terraform files. Publish sanitized results with exact dataset size, timestamps, commands, expected/actual outcomes and a source revision after each runtime test.
