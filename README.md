# Enterprise Cloud Migration to Microsoft Azure

> Enterprise Azure target architecture and migration strategy for a fictional mid-sized company, with a reproducible VMware-to-Azure validation lab.

**Status:** VMware source provisioned with Vagrant. Private access over IKEv2, SQL migration and point-in-time restore passed. All 2,100 synthetic rows matched on the source, Azure SQL target and restored database.

ARK Corp is a fictional B2B organization with approximately 500 employees. This project designs the migration of a VM-hosted order application, SQL database and invoice batch process to Azure, while addressing governance, security, hybrid dependencies and recovery.

The repository contains design documents, validated Terraform configurations, GitHub Actions workflow definitions and synthetic migration scripts. The Azure deployment workflow still awaits its first run. See the [lab setup guide](docs/lab-setup.md) for execution and the [validation record](docs/validation-record.md) for measured migration and restore results.

## Business problem

- A single database instance and limited recovery capability expose order processing to disruption.
- Manual deployment and fragmented monitoring make operations difficult for a small team.
- Legacy Active Directory and database dependencies constrain modernization.
- Migration must preserve business data and provide a controlled recovery path.

## Proposed architecture

```mermaid
flowchart TB
    USER[Business users] --> GW[Application Gateway WAF]
    GW -->|Private endpoint| APP[App Service]
    APP -->|VNet Integration| NET[Workload network]
    NET --> SQLPE[SQL private endpoint]
    NET --> KVPE[Key Vault private endpoint]
    SQLPE --> SQL[(Azure SQL Database)]
    KVPE --> KV[Key Vault]
    ONPREM[On-premises network] <-->|Site-to-site VPN| HUB[Hub connectivity and DNS]
    HUB <--> NET
    ENTRA[Microsoft Entra ID] -. identity .-> APP
    APP -. telemetry .-> MON[Monitor and Application Insights]
    GOV[Azure Policy and RBAC] -. governance .-> NET
```

This is a conceptual target diagram. PaaS services are not depicted as resources hosted inside the customer's VNet. The [network design](docs/network-design.md) specifies ingress, egress, DNS and validation boundaries. The first lab covers only a selected subset.

## Key decisions

| Area | Proposed decision | Reason / acceptance gate |
|---|---|---|
| Foundation | Separate platform and application landing zones | Clear ownership and policy boundaries |
| Connectivity | Hub-and-spoke; VPN before considering ExpressRoute | Validate real traffic and resilience requirements |
| Application | Direct replatform to App Service; VM fallback | Confirm runtime, authentication and state compatibility |
| Database | Azure SQL Database with an offline lab migration | Measure outage; revisit the method if the business window cannot be met |
| Invoice pilot | Synthetic data in an isolated test database | Avoid an early second production writer |
| Security | Managed identity, private endpoints and explicit DNS | Test authorized access and denied access |
| Automation | Terraform and GitHub Actions OIDC | Configuration prepared; runtime workflow and runner setup pending |
| Recovery | Separate migration rollback, restore and regional DR | Targets remain unverified until the applicable tests pass |

The [expanded decisions](docs/architecture-decisions.md) document alternatives, consequences and acceptance gates.

## Documentation

| Document | Purpose |
|---|---|
| [Architecture case study](docs/architecture-case-study.md) | Business context, landing zones, governance, identity, operations and migration waves |
| [Architecture decisions](docs/architecture-decisions.md) | Hosting, SQL migration, private access and pilot isolation |
| [Network design](docs/network-design.md) | Addressing assumptions, traffic paths, DNS and network test contract |
| [Cutover and rollback runbook](docs/cutover-runbook.md) | Writer fencing, migration gates and recovery before/after target writes |
| [Completion and lab plan](docs/completion-and-lab-plan.md) | Remaining deliverables, lab scope, evidence register and cost inputs |
| [VMware lab setup](docs/lab-setup.md) | Source VM, P2S VPN, Terraform deployment, migration, restore and cleanup |
| [Validation record](docs/validation-record.md) | Deployment checks, screenshots, migration and restore evidence |

## Validation lab

The lab uses a Windows SQL VM on VMware Workstation, Azure SQL, private networking and Key Vault. A certificate-authenticated P2S VPN connects the guest without requiring a site-to-site VPN appliance. The enterprise design's site-to-site connectivity remains a separate validation scope.

Implementation is organized under [`infra/`](infra/), [`lab/vmware/`](lab/vmware/README.md), [`scripts/`](scripts/), [`sql/`](sql/) and [`.github/workflows/`](.github/workflows/).

| Requirement | Design choice | Lab evidence |
|---|---|---|
| Govern platform and workload changes | Separate responsibilities, Azure Policy guardrails and Terraform | Repeat Terraform plan reported no changes. Enterprise policy enforcement and OIDC deployment are future validation. |
| Restrict access to sensitive services | Private endpoints, private DNS and Entra authorization | [Private access from VMware](docs/validation-record.md#private-access-from-vmware) and public access denied for SQL and Key Vault. |
| Preserve business records during migration | Fence source writes before export and compare all rows after import | All 2,100 rows matched. A test write succeeded after reopening the source. |
| Recover from a database incident | Restore to a separate database and verify its contents | [Point-in-time restore](docs/validation-record.md#point-in-time-restore) with all rows verified. |

The guest reached Azure SQL and Key Vault over the P2S VPN. Both services rejected public access. SqlPackage migrated 100 customers, 1,000 orders and 1,000 invoices, and complete row snapshots matched. The test measured 4.89 seconds for export, 123.28 seconds for import and 129.52 seconds in source read-only mode. The VMware source resumed writes after the rehearsal. [Validation record](docs/validation-record.md).

Azure restored a separate database in 28 minutes and 4 seconds. A subsequent comparison verified all restored rows against the migrated dataset. [Restore evidence](docs/validation-record.md#point-in-time-restore).

## What this project demonstrates today

- Translating business constraints into an Azure architecture proposal.
- Separating platform governance from workload ownership.
- Evaluating hosting, migration and private-connectivity trade-offs.
- Defining a migration sequence with explicit write ownership and rollback limits.
- Planning validation and recording the limits of available evidence.

The design references the [Microsoft Cloud Adoption Framework](https://learn.microsoft.com/azure/cloud-adoption-framework/) and [Azure Well-Architected Framework](https://learn.microsoft.com/azure/well-architected/). This is a portfolio case study, not a production implementation, SLA or compliance certification.
