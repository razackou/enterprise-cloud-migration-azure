# Completion and validation lab plan

Updated: 2026-11-29. Selected portfolio direction: **Azure architecture plus a small validation lab**.

## Current state

- An Azure subscription is available, as confirmed by the project owner.
- The source VM has been created through Vagrant on VMware Workstation; guest provisioning results are tracked in the validation record.
- Terraform 1.17.1 and Azure CLI 2.93.0 were verified. The selected subscription is accessible and the signed-in operator has Owner rights.
- The repository contains architecture documents, proposed decisions and a draft migration runbook.
- Terraform configurations, workflow definitions and migration/validation scripts are now present. Local checks and deployment status are tracked in the [validation record](validation-record.md).
- The VMware guest connected to Azure over IKEv2. Authenticated private requests succeeded for Azure SQL and Key Vault, and both services rejected public requests.
- The migration rehearsal copied 2,100 synthetic rows from SQL Server to Azure SQL Database and verified every row. GitHub deployment workflow execution is pending.
- A point-in-time restore completed in 28 minutes and 4 seconds, and all restored rows matched the migrated database.

## What makes the architecture complete

| Deliverable | Present state | Completion condition |
|---|---|---|
| Project status and truthful CV scope | Documented | Every implementation claim links to evidence or is labeled proposed |
| Source inventory | Lab SQL version and synthetic row counts recorded | Record the enterprise application's runtime, dependencies and writers separately |
| Key decisions | Four expanded proposed ADRs | Resolve acceptance gates; develop remaining summaries only where material |
| Private network design | Proposed flows, DNS and subnet plan | Check actual addresses, selected services and network tests |
| Migration and rollback | Draft offline runbook | Fill tool/commands, owners and timings; execute rehearsal |
| Disaster recovery | Targets only | Select failure scope, topology and a tested restore/failover procedure |
| Cost model | Not priced | Record region, SKUs, currency, duration, quantities and dated estimates |
| Validation evidence | Infrastructure, private access, migration and database restore recorded | Complete application rollback, authorization and workflow tests |

## Minimum lab

Purpose: validate a small migration and selected security/automation controls. The lab does not reproduce or certify the full enterprise architecture.

| Component | Purpose | Scope decision |
|---|---|---|
| Source SQL VM | Synthetic orders/invoices and a representative source schema | VMware Workstation, provisioned through Vagrant |
| Dedicated lab resource group | Resource ownership and cleanup boundary | Required |
| Workload VNet, subnets and private DNS | Private access tests | Required |
| Azure SQL Database | Migration target and restore test | Deployed: S0 in Canada East; migration pending |
| Key Vault and private endpoint | Identity and access-control tests | Required; only synthetic test values |
| Connected validation client | DNS, SQL and Key Vault tests | Reuse an appropriate private client or use temporary compute |
| Terraform | Reproducible create, update and destroy | Two roots implemented; see validation record |
| GitHub Actions with OIDC | Federated deployment identity and validation | Definitions prepared; dedicated Windows runner and environment setup pending |
| Small application or client script | Read/write verification with identifiable test transactions | Required; no full business application rewrite |
| App Service | Validate the proposed hosting target | Optional extension after runtime and budget selection |
| P2S VPN / DNS resolver | Guest-to-Azure private connectivity | Connected and verified from VMware; exact hostnames resolve to their private endpoint IPs |
| Firewall, Bastion, Application Gateway and secondary region | Enterprise controls and regional recovery | Documented target; excluded from the first lab by default |

An Azure VM used as the source simulates a server-hosted database. It does not by itself demonstrate on-premises-to-Azure connectivity. A SQL restore in the primary region does not validate regional disaster recovery.

## Build sequence

1. **Inventory and budget.** Record source placement/version, subscription permissions, region, spending ceiling and planned resource lifetime. Confirm capacity and pricing before deployment.
2. **Code.** Add Terraform configuration, provider constraints/lock file, example variables without secrets, backend bootstrap instructions and teardown instructions. Exclude state, plans, local credentials and real variable files from Git.
3. **Static validation.** Run formatting and validation checks. Review the resource plan. These checks do not establish runtime security or successful deployment.
4. **Foundation.** Deploy the isolated lab scope. Record resource identifiers privately and publish only sanitized evidence.
5. **Private access and identity.** Execute the network contract's positive and negative tests. Validate OIDC identity, RBAC and runner reachability separately.
6. **Migration rehearsal.** Execute the completed cutover runbook on synthetic data. Measure the outage and rehearse the pre-write rollback.
7. **Recovery.** Restore to a separate test database, verify known records and record actual duration/recovery point. Do not label this a regional failover test.
8. **Evidence and cleanup.** Summarize results, destroy the lab resources and verify residual resources/costs. Keep only explicitly retained state/evidence with a documented retention decision.

## Evidence register

The [validation record](validation-record.md) contains observed infrastructure, source, private access and migration results. Record remaining checks as they run.

| ID | Test | Required evidence |
|---|---|---|
| LAB-01 | Terraform format/validate | Tool/provider versions, revision and command results |
| LAB-02 | Deploy and repeat plan | Deployment result and explanation of any subsequent drift |
| LAB-03 | OIDC authentication | Workflow run, trusted subject/environment and scoped role; no token values |
| LAB-04 | Private DNS/access | Hostname resolution and successful connected request |
| LAB-05 | Denied access | Public access blocked and unauthorized connected identity rejected |
| LAB-06 | Offline migration | Source inventory, selected tool, row/business checks and measured outage |
| LAB-07 | Pre-write rollback | Source restored to service; no duplicate invoice scheduler |
| LAB-08 | Post-write failure boundary | Target data preserved and unsafe source reopening prevented |
| LAB-09 | Restore | Start/end time, requested/actual recovery point and validated records |
| LAB-10 | Cleanup | Destroy result, residual-resource inventory and subsequent cost review |

Each execution record must include date/time, revision, environment, command or workflow, expected result, actual result, status and limitations. Retain diagnostic failures as well as successes when they explain a design change.

## Cost and deployment gate

The owner confirmed there is no fixed budget ceiling. The lab still uses an explicit resource scope and teardown procedure. No price total is asserted; selected defaults and resource lifetime should be captured in the final cost report.

Before deployment, fill in:

| Item | Required inputs |
|---|---|
| Source/client VMs | Placement, OS/licensing choice, size, running hours, disks, access method |
| SQL | Region, service tier, size, retention and temporary restore database |
| Network | Private endpoint count/hours/data, DNS, any VPN or other gateway |
| Application | Hosting tier and hours if App Service is included |
| Operations | Storage/state, Key Vault operations, log ingestion/retention and runner compute |
| Commercial assumptions | Currency, taxes/credits treatment, estimate date and pricing-calculator export |
| Cleanup | Planned destruction time, owner and intentionally retained resources |

Use the [Azure Pricing Calculator](https://azure.microsoft.com/en-us/pricing/calculator/) with the selected configuration. Treat unused credits separately from gross estimated cost.

Azure budgets notify; they do not automatically stop resource consumption. Plan explicit teardown and check for retained disks, restore databases and other billable resources. [Microsoft budget documentation](https://learn.microsoft.com/en-us/azure/cost-management-billing/costs/tutorial-acm-create-budgets).

## Recovery design still to complete

Separate three objectives: rollback during migration, restoration after data loss, and recovery from a regional outage. For each, define authoritative data, dependencies, failure scope, selected mechanism, measured recovery time and acceptable data loss.

The enterprise RTO of two hours and RPO of fifteen minutes remain illustrative targets. A lab restore can measure one recovery path; it cannot certify those enterprise targets. Infrastructure source control must be complemented by recovery of Terraform state, deployment artifacts, identities, configuration and any required secrets.

## Portfolio wording

> Designed an Azure migration architecture and validated a VMware-to-Azure SQL migration in a Terraform lab. Connected the VMware SQL Server over an IKEv2 VPN, verified Azure SQL and Key Vault private access, and reconciled all 2,100 synthetic rows after migration.

## Supporting references

- [App Service private endpoints and outbound integration](https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint).
- [DMS migration capabilities by target](https://learn.microsoft.com/en-us/azure/dms/dms-overview).
- [GitHub Actions authentication to Azure with OIDC](https://learn.microsoft.com/en-us/azure/developer/github/connect-from-azure-openid-connect).
