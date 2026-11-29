# Enterprise Cloud Migration to Microsoft Azure

> **Azure architecture case study and migration strategy for a fictional mid-sized enterprise, with a focus on security, governance, hybrid connectivity, operational resilience, and controlled modernization.**

**Implementation status:** enterprise target architecture backed by a VMware-to-Azure lab. The lab verified private access, an offline SQL migration and a point-in-time database restore using 2,100 synthetic rows. Application cutover, site-to-site connectivity and enterprise recovery objectives remain future validation. See the [lab setup](lab-setup.md) and [validation record](validation-record.md).

The [network design](network-design.md), [architecture decisions](architecture-decisions.md), and [cutover runbook](cutover-runbook.md) refine this conceptual overview and govern the corresponding implementation details.

![Microsoft Azure](https://img.shields.io/badge/Microsoft_Azure-Cloud-0078D4?logo=microsoftazure&logoColor=white)
![Terraform](https://img.shields.io/badge/Infrastructure_as_Code-Terraform-844FBA?logo=terraform&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/CI%2FCD-GitHub_Actions-2088FF?logo=githubactions&logoColor=white)
![Architecture](https://img.shields.io/badge/Focus-Enterprise_Architecture-2F4F4F)
![Security](https://img.shields.io/badge/Design-Security_by_Design-darkgreen)

---

## Executive Summary

This project presents a proposed migration of a fictional mid-size organization's legacy on-premises environment to Microsoft Azure.

The goal is **not** to perform a simple lift-and-shift or to showcase application code. The goal is to demonstrate the architectural thinking required to move enterprise workloads to Azure safely and predictably:

- establish a governed Azure landing zone before workloads arrive;
- assess workload dependencies and select the appropriate migration strategy per component;
- provide secure hybrid connectivity between the datacenter and Azure;
- modernize appropriate components from IaaS to managed PaaS services;
- enforce identity, network, security, logging, and cost guardrails;
- use Infrastructure as Code and CI/CD to make the platform repeatable and auditable;
- migrate in controlled waves with defined validation, cutover, and rollback procedures;
- design for reliability, disaster recovery, operations, and post-migration optimization.

The architecture is aligned with the **Microsoft Cloud Adoption Framework (CAF)** and evaluated against the five pillars of the **Azure Well-Architected Framework (WAF)**:

1. Reliability
2. Security
3. Cost Optimization
4. Operational Excellence
5. Performance Efficiency

> **Portfolio note:** ARK Corp is a fictional organization created for this architecture case study. The design represents an enterprise migration blueprint and should not be interpreted as a production environment belonging to a real employer.

---

## Table of Contents

- [1. Business Context](#1-business-context)
- [2. Current State](#2-current-state)
- [3. Architecture Requirements](#3-architecture-requirements)
- [4. Workload Assessment and Migration Strategy](#4-workload-assessment-and-migration-strategy)
- [5. Target Azure Architecture](#5-target-azure-architecture)
- [6. Azure Landing Zone and Governance](#6-azure-landing-zone-and-governance)
- [7. Hybrid Network Architecture](#7-hybrid-network-architecture)
- [8. Identity and Access Management](#8-identity-and-access-management)
- [9. Security Architecture](#9-security-architecture)
- [10. Reliability, Backup and Disaster Recovery](#10-reliability-backup-and-disaster-recovery)
- [11. Observability and Operations](#11-observability-and-operations)
- [12. Migration Waves](#12-migration-waves)
- [13. Production Cutover and Rollback Strategy](#13-production-cutover-and-rollback-strategy)
- [14. Infrastructure as Code and CI/CD](#14-infrastructure-as-code-and-cicd)
- [15. FinOps and Cost Governance](#15-finops-and-cost-governance)
- [16. Architecture Decision Records](#16-architecture-decision-records)
- [17. Well-Architected Framework Alignment](#17-well-architected-framework-alignment)
- [18. Risks and Trade-offs](#18-risks-and-trade-offs)
- [19. Validation and Acceptance Criteria](#19-validation-and-acceptance-criteria)
- [20. Scope and Limitations](#20-scope-and-limitations)
- [21. What This Project Demonstrates](#21-what-this-project-demonstrates)
- [22. References](#22-references)
- [23. Intended Audience](#23-intended-audience)

---

# 1. Business Context

**Company:** ARK Corp  
**Industry:** B2B Retail  
**Size:** ~500 employees  
**Current hosting model:** On-premises virtualized datacenter  
**Cloud maturity:** Limited  
**Deployment model:** Mostly manual  
**Primary migration objective:** Reduce infrastructure risk and technical debt while improving resilience, security, governance, and deployment agility.

## Business Drivers

- Improve availability of the Order Management System.
- Reduce dependency on aging datacenter infrastructure.
- Eliminate single points of failure.
- Improve disaster recovery capability.
- Reduce infrastructure administration through managed Azure services.
- Establish repeatable deployment and change-management practices.
- Improve security posture and visibility.
- Enable future application modernization.
- Introduce cost ownership and cloud governance.

## Constraints

- Small infrastructure team.
- Limited migration budget.
- Minimal acceptable production downtime.
- No full application rewrite during the first migration phase.
- Existing Active Directory must continue to support legacy dependencies.
- Migration must be phased to reduce operational risk.
- Security and governance controls must exist before production workloads are migrated.

## Expected Business Outcomes

- Reduced operational technical debt.
- Improved service availability and recoverability.
- Faster and more repeatable infrastructure deployment.
- Centralized security, policy, logging, and access governance.
- Better visibility into infrastructure costs.
- Reduced dependency on self-managed database infrastructure.
- A cloud foundation capable of supporting future workloads.

---

# 2. Current State

The existing datacenter hosts four main workload components:

| Component | Current State | Key Issue |
|---|---|---|
| Order Management Web Application | Monolithic application hosted on virtual machines | Limited scalability and manual deployment |
| Relational Database | Single SQL database instance | Single point of failure |
| Invoice Batch Job | Nightly scheduled process | Manual maintenance and limited monitoring |
| Identity | On-premises Active Directory | Required by legacy systems and administrators |

Additional platform characteristics:

- manually provisioned VMs;
- limited environment standardization;
- limited centralized logging;
- no mature disaster recovery capability;
- infrastructure and application dependencies are not formally documented;
- changes depend heavily on administrator knowledge.

## Current-State Logical Architecture

```mermaid
flowchart LR
    U[Business Users] --> FW[Perimeter Firewall]
    FW --> WEB[Order Management Web VM]
    WEB --> SQL[(Single SQL Server)]
    WEB --> AD[Active Directory]
    BATCH[Nightly Invoice Batch Job] --> SQL
    BATCH --> AD

    subgraph On-Premises Datacenter
        FW
        WEB
        SQL
        BATCH
        AD
    end
```

## Key Risks

- Single-instance database.
- Limited horizontal scaling.
- Lack of infrastructure immutability.
- Manual deployment and configuration drift.
- Incomplete disaster recovery capability.
- Limited dependency visibility.
- Potential security blind spots due to fragmented logging.
- High operational dependency on a small infrastructure team.

---

# 3. Architecture Requirements

The target platform must meet the following design requirements.

## Functional Requirements

- Host the Order Management application in Azure.
- Migrate the relational database to a managed Azure database service.
- Maintain connectivity to on-premises resources during the transition.
- Preserve required hybrid identity capabilities.
- Automate the invoice-generation workload.
- Provide centralized monitoring, alerting, backup, and security visibility.

## Non-Functional Requirements

| Area | Design Requirement |
|---|---|
| Availability | Remove known single points of failure and use zone-aware services where justified |
| Security | Least privilege, MFA, private connectivity, encryption, centralized security posture management |
| Governance | Policy guardrails, standardized subscriptions, tagging, naming, RBAC and cost controls |
| Operations | Centralized logs, metrics, alerts, dashboards and documented runbooks |
| Recovery | Workload-specific RTO/RPO targets with tested restore/failover procedures |
| Deployment | Infrastructure provisioned through source-controlled IaC |
| Change Control | Pull-request based review and automated validation before deployment |
| Scalability | Application and data tiers must support growth without datacenter hardware procurement |
| Cost | Rightsizing, budgets, ownership tags and regular optimization reviews |
| Migration | Controlled migration waves with testing, business validation and rollback plans |

---

# 4. Workload Assessment and Migration Strategy

The project uses a **workload-by-workload migration decision** instead of applying the same migration pattern to every component.

Before migration, the source environment is discovered and assessed using **Azure Migrate**, including dependency analysis, readiness assessment, utilization data, and target sizing.

## Migration Decision Matrix

| Workload | Strategy | Azure Target | Rationale |
|---|---|---|---|
| Order Management Web Application | Replatform directly; rehost only as fallback | Azure App Service where compatibility allows; Azure VM as fallback | Avoid an unnecessary intermediate VM migration |
| SQL Database | Replatform | Azure SQL Database | Eliminate OS/database infrastructure management and improve built-in resilience |
| Invoice Batch Processing | Light refactor | Azure Functions / automation service | Replace server-bound scheduled execution with managed automation |
| Identity | Retain + Hybridize | Active Directory + Microsoft Entra ID | Maintain legacy compatibility while enabling cloud identity controls |
| Shared Management | Modernize | Azure Monitor, Log Analytics, Defender for Cloud | Centralize observability and security posture |
| Infrastructure Provisioning | Modernize | Terraform + GitHub Actions | Repeatable, versioned and auditable deployments |

## Migration Principles

1. **Discover before designing.** Dependencies must be identified before workloads are grouped into migration waves.
2. **Modernize selectively.** PaaS is adopted where it materially reduces operational burden without introducing unnecessary migration risk.
3. **Migrate dependent components together.** Application and database dependencies are treated as a migration unit where required.
4. **Build the platform first.** Identity, network, security, governance and logging guardrails are deployed before production workloads.
5. **Validate before cutover.** Production migration occurs only after technical and business acceptance criteria are met.
6. **Maintain a rollback path.** The source environment is retained until post-cutover exit criteria are satisfied.

---

# 5. Target Azure Architecture

The target state separates **platform services** from **application workloads** and uses a hub-and-spoke network model.

```mermaid
flowchart TB
    INTERNET((Internet))
    USERS[Business Users]
    ONPREM[On-Premises Datacenter]
    ENTRA[Microsoft Entra ID]

    subgraph Azure["Microsoft Azure"]
        subgraph Hub["Platform services - logical grouping, not a VNet boundary"]
            VPN[VPN Gateway]
            AFW[Azure Firewall]
            DNS[Azure DNS Private Resolver]
            BASTION[Azure Bastion]
            MON[Central Log Analytics / Azure Monitor]
        end

        subgraph Prod["Production application landing zone - logical grouping"]
            APPGW[Application Gateway + WAF]
            APP[Azure App Service]
            FUNC[Azure Functions - Invoice Processing]
            SQL[(Azure SQL Database)]
            KV[Azure Key Vault]
            PE[Private Endpoints]
            AI[Application Insights]
        end

        subgraph Gov["Governance and Security"]
            POLICY[Azure Policy]
            DEFENDER[Microsoft Defender for Cloud]
            RBAC[Azure RBAC / PIM]
            COST[Budgets / Cost Management]
        end
    end

    USERS --> INTERNET
    INTERNET --> APPGW
    APPGW --> APP

    ONPREM <-->|IPsec Site-to-Site VPN| VPN
    VPN --> AFW
    AFW --> Prod

    APP --> SQL
    APP --> KV
    FUNC --> SQL
    FUNC --> KV

    APP -. telemetry .-> AI
    AI --> MON

    ENTRA --> APP
    ENTRA --> RBAC

    POLICY -. guardrails .-> Prod
    POLICY -. guardrails .-> Hub
    DEFENDER -. posture .-> Prod
    DEFENDER -. posture .-> Hub

    PE --- SQL
    PE --- KV
```

## Architectural Intent

The design deliberately avoids a "flat Azure subscription" model.

Instead:

- shared platform capabilities are centralized;
- production and non-production workloads are separated;
- network traffic follows explicit paths;
- PaaS services use private connectivity where practical;
- governance is inherited through management groups;
- access is role-based and time-bound for privileged operations;
- telemetry is centralized for operations and security analysis.

---

# 6. Azure Landing Zone and Governance

The Azure environment follows the conceptual separation between:

- **Platform Landing Zone** — shared governance, connectivity, management, identity and security capabilities.
- **Application Landing Zones** — workload subscriptions where application teams deploy resources within established guardrails.

## Management Group Model

```text
Tenant Root Group
│
├── Platform
│   ├── Connectivity
│   ├── Management
│   └── Identity
│
├── Landing Zones
│   ├── Production
│   └── Non-Production
│
├── Sandbox
│
└── Decommissioned
```

The hierarchy is intentionally kept simple for a ~500-user organization. Additional hierarchy should only be introduced when governance or delegation requirements justify it.

## Subscription Strategy

| Subscription | Purpose |
|---|---|
| `ark-platform-connectivity` | Hub network, VPN/ExpressRoute gateway, firewall, DNS and shared network services |
| `ark-platform-management` | Central monitoring, automation and operational tooling |
| `ark-prod-oms` | Production Order Management workload |
| `ark-nonprod-oms` | Development, test and pre-production workload |
| `ark-sandbox` | Controlled experimentation with reduced privileges |

An additional identity subscription can be introduced if Azure-hosted Active Directory Domain Services or other shared identity infrastructure is required.

## Governance Controls

Representative Azure Policy guardrails include:

- require approved Azure regions;
- require mandatory resource tags;
- audit or deny unapproved public IP exposure;
- require diagnostic settings for critical resource types;
- enforce secure transport;
- audit storage accounts that allow public access;
- require supported SKUs where resiliency standards apply;
- audit resources without private endpoints when private connectivity is required;
- enforce baseline Defender for Cloud settings;
- restrict deployment of unapproved resource types.

Policies move through a controlled lifecycle:

```text
Audit -> Remediate -> Validate -> Deny
```

This avoids introducing production outages by applying restrictive policies without first understanding their impact.

## Required Resource Tags

| Tag | Example |
|---|---|
| `Application` | `OrderManagement` |
| `Environment` | `Prod` |
| `Owner` | `BusinessApps` |
| `CostCenter` | `CC-4100` |
| `DataClassification` | `Confidential` |
| `Criticality` | `Tier1` |
| `ManagedBy` | `Terraform` |

## Naming Convention

Illustrative pattern:

```text
<organization>-<environment>-<region>-<service>-<instance>
```

Example:

```text
ark-prod-cac-app-01
ark-prod-cac-sql-01
ark-shared-cac-law-01
```

Naming rules are adapted to individual Azure service length and character restrictions.

---

# 7. Hybrid Network Architecture

## Topology

A **hub-and-spoke** topology separates shared connectivity from application networks.

### Hub

The hub provides:

- Azure VPN Gateway;
- Azure Firewall;
- Azure Bastion;
- Azure DNS Private Resolver;
- centralized routing;
- shared monitoring integration.

### Application Spokes

Each application landing zone receives its own spoke VNet.

The Order Management production spoke contains separate subnets for:

- Application Gateway;
- application integration;
- private endpoints;
- optional VM workloads where required.

## Hybrid Connectivity

### Phase 1 — Site-to-Site VPN

A route-based IPsec Site-to-Site VPN is used initially because the scenario prioritizes:

- lower implementation cost;
- faster deployment;
- sufficient bandwidth for the initial migration volume;
- temporary hybrid coexistence during migration.

### Future Trigger — ExpressRoute

ExpressRoute becomes justified if production requirements evolve toward:

- predictable private WAN performance;
- sustained high-volume hybrid traffic;
- stricter latency requirements;
- stronger connectivity resiliency requirements.

The architecture therefore treats VPN as a **business-driven decision**, not as a permanent enterprise default.

## Traffic Control

- User ingress is inspected through Application Gateway WAF.
- East-west access is limited through subnet design, NSGs and application requirements.
- Hybrid traffic is routed through the hub.
- Internet-bound workload traffic can be forced through Azure Firewall using UDRs where centralized egress inspection is required.
- Administrative VM access uses Azure Bastion instead of public management ports.
- PaaS resources use Private Endpoints where practical.
- Public network access for sensitive PaaS services is disabled when private connectivity is enabled.

## DNS

Private DNS is part of the hybrid design.

The architecture must support name resolution between:

- Azure workloads;
- Azure Private Endpoint zones;
- on-premises Active Directory DNS;
- public DNS.

Azure DNS Private Resolver can be used to forward queries between Azure and the on-premises DNS environment without deploying custom DNS forwarder VMs.

---

# 8. Identity and Access Management

The migration uses a **hybrid identity** model during the transition.

## Identity Design

- On-premises Active Directory remains available for legacy authentication dependencies.
- Identities are synchronized to Microsoft Entra ID using the appropriate supported synchronization model.
- Azure-native workloads prefer Entra ID authentication.
- Managed identities are preferred over application secrets.
- Legacy Active Directory dependencies are progressively removed where possible.

## Privileged Access

Administrative access follows least privilege:

- RBAC assignments through groups rather than individual users;
- separate administrative roles;
- MFA for administrative access;
- Conditional Access for privileged operations;
- Microsoft Entra Privileged Identity Management (PIM) for just-in-time privileged roles where licensing permits;
- periodic access reviews;
- emergency access accounts protected and monitored separately.

## Workload Identity

Applications access Azure resources using:

1. managed identities where supported;
2. workload federation where appropriate;
3. secrets only when a managed identity or federated model is unavailable.

Secrets, certificates and keys are stored in **Azure Key Vault**, not in source code or pipeline variables.

## Legacy Authentication Dependency

During discovery, application dependencies on LDAP, Kerberos, service accounts or domain-joined servers must be identified.

If migrated workloads still require Active Directory protocols, the design either:

- maintains routed access to on-premises domain controllers during the transition, or
- deploys redundant domain controllers in Azure.

The decision is based on measured authentication dependency, recovery requirements and migration duration.

---

# 9. Security Architecture

Security controls are applied at the identity, network, workload, data and management planes.

## Identity Security

- MFA and Conditional Access.
- Least privilege Azure RBAC.
- PIM for privileged access.
- Managed identities.
- Access reviews for privileged groups.
- Emergency access procedure.

## Network Security

- Application Gateway Web Application Firewall for inbound web traffic.
- Azure Firewall for centralized inspection where required.
- NSGs for subnet-level controls.
- No direct RDP/SSH exposure to the internet.
- Azure Bastion for administrative access to IaaS resources.
- Private Endpoints for Azure SQL and Key Vault.
- Public network access disabled on sensitive PaaS resources when private access is enabled.

## Data Protection

- Encryption in transit using TLS.
- Azure platform encryption at rest.
- Key Vault for application secrets and certificates.
- Database auditing and threat protection where supported.
- Backup data protected according to retention and recovery requirements.

## Security Posture Management

Microsoft Defender for Cloud is used to:

- identify configuration weaknesses;
- monitor security recommendations;
- improve cloud security posture;
- identify exposed resources;
- support regulatory/compliance reviews where applicable.

Security events can be forwarded to the organization's SIEM. Microsoft Sentinel is a candidate where centralized cloud-native SIEM/SOAR capabilities are required and justified by the operating model and budget.

## Security Design Principle

The design avoids relying on the network perimeter as the primary trust boundary.

Access decisions are instead based on:

- verified identity;
- least privilege authorization;
- workload segmentation;
- encrypted communication;
- resource-level controls;
- continuous logging and monitoring.

---

# 10. Reliability, Backup and Disaster Recovery

Reliability requirements are defined per workload rather than applying the same recovery tier everywhere.

## Illustrative Recovery Targets

These are architecture targets for the case study and must be validated with business owners.

| Workload | Criticality | Target RTO | Target RPO |
|---|---:|---:|---:|
| Order Management Application | Tier 1 | <= 2 hours | <= 15 minutes |
| Order Management Database | Tier 1 | <= 2 hours | <= 15 minutes |
| Invoice Batch Processing | Tier 2 | <= 8 hours | <= 24 hours |
| Platform Configuration | Tier 2 | <= 4 hours | Zero loss of committed configuration; state recovery target pending |

## Resilience Strategy

### Primary Region

Services use availability-zone capabilities where the selected Azure region and service tier support them.

### Database

Azure SQL provides managed backup capabilities. Depending on validated RTO/RPO and budget, the design can use:

- point-in-time restore;
- zone redundancy;
- geo-redundant backup;
- active geo-replication or failover groups for stricter recovery requirements.

### Application

The application tier is designed to be redeployable from CI/CD and IaC.

Application state is externalized from compute wherever possible.

### Infrastructure

The platform is recreated from source-controlled Infrastructure as Code instead of relying exclusively on manually configured infrastructure backups.

## Disaster Recovery Principle

**Backup is not considered a disaster recovery strategy until recovery is tested.**

The operating model therefore requires:

- scheduled restore tests;
- documented failover procedures;
- application validation after recovery;
- periodic review of actual recovery time against RTO;
- evidence that restored data meets the RPO requirement.

## Region Selection

The primary and recovery regions are selected according to:

- business location;
- data residency;
- latency;
- service availability;
- resiliency requirements;
- cost.

For a Canadian deployment, **Canada Central** and **Canada East** are reasonable candidates subject to service-specific availability and workload requirements.

---

# 11. Observability and Operations

Monitoring is designed as a platform capability rather than added after migration.

## Centralized Telemetry

- Azure Activity Logs.
- Azure Monitor metrics.
- Log Analytics Workspace.
- Application Insights.
- Platform diagnostic logs.
- Azure Firewall and Application Gateway logs.
- Azure SQL monitoring.
- Key Vault audit logs.
- Defender for Cloud security recommendations and alerts.

## Operational Alerts

Alerts focus on actionable conditions such as:

- application availability failures;
- high application response time;
- failed invoice processing;
- database capacity or connection issues;
- VPN tunnel failure;
- firewall health;
- abnormal authentication behavior;
- backup failure;
- resource health events;
- budget threshold breach.

## Operational Model

```text
Detect -> Alert -> Triage -> Mitigate -> Recover -> Root Cause Analysis -> Improve
```

Runbooks document response procedures for the most important failure scenarios.

Where appropriate, repetitive remediation actions are automated after they have been validated manually.

---

# 12. Migration Waves

The migration is executed in controlled waves.

Microsoft's migration-wave model is followed: workloads with strong dependencies are migrated together and the migration plan is refined after each wave.

## Wave 0 — Discovery and Assessment

**Objectives**

- inventory servers, databases and applications;
- collect utilization data;
- discover application dependencies;
- assess Azure readiness;
- identify unsupported components;
- define migration groups;
- establish cost baseline;
- define RTO/RPO and application criticality.

**Primary tools**

- Azure Migrate;
- database assessment tools;
- application owner interviews;
- network flow/dependency analysis.

**Exit criteria**

- application dependency map approved;
- migration strategy assigned to every component;
- business owner identified;
- production risks documented.

---

## Wave 1 — Platform Landing Zone

**Objectives**

Deploy the Azure foundation:

- management groups;
- subscriptions;
- RBAC;
- Azure Policy;
- hub VNet;
- VPN connectivity;
- firewall;
- DNS;
- centralized monitoring;
- Defender for Cloud;
- budgets and tagging standards.

**Exit criteria**

- hybrid connectivity tested;
- Azure-to-on-premises DNS resolution tested;
- logging verified;
- security baseline validated;
- policy compliance reviewed;
- no production workload migrated yet.

---

## Wave 2 — Identity and Operations

**Objectives**

- establish hybrid identity;
- validate administrator access;
- configure privileged access model;
- validate service accounts and application authentication;
- deploy monitoring and backup standards;
- test incident response and operational runbooks.

**Exit criteria**

- identity synchronization healthy;
- privileged access tested;
- break-glass procedure documented;
- monitoring alerts reaching the operations team.

---

## Wave 3 — Pilot Workload

The pilot uses synthetic invoice records in a separate test database. It validates the deployment pattern without modifying production SQL or sending invoices. The production scheduler remains on-premises until Wave 4. No second production invoice writer is enabled during the pilot.

**Objectives**

- validate deployment pipelines;
- validate Key Vault and managed identity patterns;
- validate logging and alerting;
- exercise change control;
- prove operational ownership in Azure.

**Exit criteria**

- successful scheduled executions;
- failure alerts validated;
- rollback procedure validated;
- lessons learned incorporated into production migration.

---

## Wave 4 — Order Management Application and Database

The application and its database are treated as one dependency group.

### Database

- assess schema and feature compatibility;
- create Azure SQL target;
- perform migration rehearsal;
- rehearse the offline schema/data migration and measure the write outage against the proposed maintenance window;
- validate data consistency before cutover.

### Application

- deploy to the target Azure service;
- configure private database access;
- integrate Key Vault;
- enable Application Insights;
- deploy through CI/CD;
- validate authentication and downstream dependencies.

### Production Cutover

Performed only after technical and business validation.

---

## Wave 5 — Stabilize, Optimize and Decommission

- hypercare monitoring;
- performance tuning;
- cost optimization;
- rightsizing;
- security remediation;
- remove temporary migration access;
- finalize documentation;
- obtain business sign-off;
- decommission source systems only after the rollback period expires.

---

# 13. Production Cutover and Rollback Strategy

The baseline is an offline migration with a measured maintenance window. The [database decision](architecture-decisions.md#adr-005--database-target-and-migration-method) explains this trade-off. A low-downtime alternative remains conditional on source compatibility, tooling, rehearsal, and business requirements.

## Pre-Cutover

- migration rehearsal completed;
- production change approved;
- stakeholders notified;
- backup and restore validation completed;
- target health checks passed;
- database synchronization status verified;
- application configuration frozen;
- DNS TTL reduced in advance where DNS switching is required;
- rollback decision authority identified.

## Cutover Sequence

```text
1. Confirm source health
2. Confirm target health
3. Stop all source writers and schedulers; drain transactions and verify the write fence
4. Perform the final offline schema/data migration with business writes disabled on both sides
5. Validate source/target consistency
6. Activate target application
7. Redirect user traffic
8. Run technical smoke tests
9. Run business validation
10. Monitor KPIs and errors
11. Declare migration successful
```

## Validation Checks

- application authentication;
- order creation and retrieval;
- database read/write operations;
- invoice processing;
- integrations;
- application response time;
- logs and telemetry;
- security controls;
- backup status.

## Rollback Triggers

Rollback is initiated if an agreed critical condition occurs, for example:

- data integrity issue;
- unresolved authentication failure;
- critical downstream integration failure;
- unacceptable application error rate;
- severe performance degradation;
- security control failure.

## Rollback Approach

- before target business writes: fence the target, validate the unchanged source and restore source routing/writers;
- after target business writes: fence both sides, preserve target data and follow the reconciliation decision gate;
- never reopen the old source simply because its services are available;
- use the [cutover and rollback runbook](cutover-runbook.md) to distinguish the two recovery paths.

> Database rollback after the target begins accepting writes requires an explicit data-reconciliation strategy. DNS reversal alone is not considered a complete rollback plan.

The source environment remains available until the migration exit criteria and rollback window are formally closed.

---

# 14. Infrastructure as Code and CI/CD

Infrastructure is treated as software.

## Terraform Scope

Terraform is proposed to provision repeatable Azure infrastructure such as:

- resource groups;
- VNets and subnets;
- route tables;
- NSGs;
- private DNS;
- Private Endpoints;
- monitoring resources;
- Key Vault;
- workload services;
- selected Azure Policy and RBAC assignments.

## State Management

The proposed Terraform backend is an Azure Storage Account with:

- restricted network access;
- RBAC-controlled access;
- versioning/recovery controls as appropriate;
- state locking through the Azure backend;
- no manually distributed local production state files.

## CI/CD Security

The GitHub Actions workflow definition uses **workload identity federation / OIDC** instead of long-lived client secrets. The validation record distinguishes provisioned identity configuration from an executed workflow; a successful runtime workflow has not yet been demonstrated.

Typical deployment flow:

```mermaid
flowchart LR
    DEV[Engineer] --> PR[Pull Request]
    PR --> FMT[terraform fmt]
    FMT --> VALIDATE[terraform validate]
    VALIDATE --> SECURITY[Security / Policy Checks]
    SECURITY --> PLAN[terraform plan]
    PLAN --> REVIEW[Architecture / Peer Review]
    REVIEW --> MERGE[Merge]
    MERGE --> APPLY[Controlled terraform apply]
    APPLY --> VERIFY[Post-Deployment Validation]
```

## Environment Promotion

```text
Development -> Test -> Pre-Production -> Production
```

Production deployment requires an approval gate.

## IaC Design Principles

- modularity;
- reusable components;
- environment-specific configuration separated from modules;
- no secrets committed to Git;
- pull-request review;
- automated validation;
- consistent provider/version management;
- minimal manual Azure Portal changes.

Any emergency manual change must be reconciled back into code to prevent configuration drift.

---

# 15. FinOps and Cost Governance

Cost optimization begins during architecture design.

## Controls

- mandatory `CostCenter`, `Application`, `Owner` and `Environment` tags;
- budgets and threshold alerts;
- workload-level cost reporting;
- Azure Advisor review;
- rightsizing after a representative utilization period;
- removal of unused public IPs, disks, snapshots and test resources;
- autoscaling where the workload supports it;
- appropriate PaaS service tiers;
- commitment discounts only after stable consumption patterns are established.

## Cost Decision Principle

The cheapest Azure service is not automatically the best architecture.

Cost decisions consider:

- operational effort;
- resiliency;
- licensing;
- security;
- migration effort;
- supportability;
- expected growth.

For example, a managed database can have a higher visible service cost than a small VM while still reducing total operational cost by removing patching, clustering, backup infrastructure and database platform administration.

---

# 16. Architecture Decision Records

The following table indexes proposed decisions. Expanded records for ADR-004, ADR-005, ADR-007 and ADR-010 are available in [architecture decisions](architecture-decisions.md). The remaining entries are decision summaries, not completed ADRs.

| ADR | Decision | Rationale |
|---|---|---|
| ADR-001 | Use a platform landing zone plus application landing zones | Separate central governance from workload ownership |
| ADR-002 | Use hub-and-spoke networking | Centralize hybrid connectivity and shared network controls |
| ADR-003 | Start with Site-to-Site VPN | Meets initial business requirements at lower cost and complexity |
| ADR-004 | Prefer App Service over permanent VM hosting | Reduce OS management and enable managed scaling/deployment capabilities |
| ADR-005 | Replatform SQL to Azure SQL Database | Reduce database infrastructure management and remove a major single point of failure |
| ADR-006 | Use hybrid identity during migration | Preserve legacy dependencies while enabling Entra-based controls |
| ADR-007 | Use Private Endpoints for sensitive PaaS services | Reduce exposure to public network paths |
| ADR-008 | Use Terraform for IaC | Versioned, repeatable, auditable infrastructure |
| ADR-009 | Use OIDC federation for GitHub Actions | Avoid long-lived Azure deployment credentials |
| ADR-010 | Migrate application and database as one dependency group | Reduce risk created by splitting tightly coupled components |

Each ADR should capture:

```text
Status
Context
Decision
Alternatives Considered
Consequences
Security Impact
Cost Impact
Operational Impact
```

---

# 17. Well-Architected Framework Alignment

| WAF Pillar | Architecture Response |
|---|---|
| Reliability | Zone-aware services where justified, managed database, backups, recovery targets, restore testing, IaC-based rebuild |
| Security | Entra ID, MFA, PIM, WAF, Firewall, NSGs, Private Endpoints, Key Vault, Defender for Cloud |
| Cost Optimization | Rightsizing, budgets, tagging, managed services, phased commitment discounts |
| Operational Excellence | IaC, CI/CD, centralized logging, runbooks, alerting, controlled change process |
| Performance Efficiency | Managed scaling, performance baselining, App Service scaling, database tier review |

Trade-offs between pillars are documented rather than hidden.

Example:

> Enabling higher database resiliency can increase cost, while selecting a lower-cost tier can reduce recovery or performance capabilities. The final decision must be driven by business RTO/RPO and performance requirements.

---

# 18. Risks and Trade-offs

| Risk / Trade-off | Mitigation |
|---|---|
| VPN may become a bandwidth bottleneck | Measure traffic and define an ExpressRoute adoption trigger |
| Legacy application may not support App Service | Perform compatibility assessment; retain Azure VM fallback |
| Azure SQL feature incompatibility | Run database assessment before migration and select SQL Managed Instance/VM if required |
| Hybrid identity increases transitional complexity | Document dependencies and define identity modernization exit plan |
| Restrictive policy can block workloads | Introduce policy through Audit -> Remediate -> Deny lifecycle |
| Private Endpoints increase DNS complexity | Centralize Private DNS design and test hybrid resolution before migration |
| PaaS migration can change application behavior | Use pre-production testing and production migration rehearsal |
| Rollback after database writes can cause divergence | Define synchronization/reconciliation process before cutover |
| Cloud cost can grow without ownership | Budgets, tags, reporting, rightsizing and FinOps review |
| Small team can be overwhelmed by platform complexity | Prefer managed services and only introduce controls with clear operational value |

---

# 19. Validation and Acceptance Criteria

The migration is not complete when resources exist in Azure.

It is complete when the workload satisfies agreed functional, security, operational and recovery criteria.

## Platform Acceptance

- policies assigned and reviewed;
- RBAC tested;
- logs centralized;
- hybrid DNS working;
- hybrid connectivity tested;
- security posture reviewed;
- budgets configured;
- backup policy validated.

## Application Acceptance

- business transactions succeed;
- authentication succeeds;
- integrations succeed;
- expected performance baseline is met;
- no critical errors in Application Insights;
- operational alerts are functional.

## Security Acceptance

- no unintended public exposure;
- secrets stored in Key Vault;
- privileged access follows approved model;
- Defender for Cloud findings reviewed;
- administrative access logged.

## Recovery Acceptance

- backup successfully created;
- restore test completed;
- documented recovery procedure exists;
- measured recovery result is compared with RTO/RPO.

## Migration Exit

- business owner approval;
- hypercare period completed;
- no unresolved critical defects;
- rollback period formally closed;
- source decommission approved.

---

# 20. Scope and Limitations

This project focuses on:

- enterprise cloud architecture;
- migration strategy;
- Azure landing zone design;
- governance;
- networking;
- security;
- hybrid identity;
- operational readiness;
- workload modernization decisions;
- cutover and rollback planning.

It does **not** attempt to represent:

- a full application rewrite;
- every Azure service available;
- a universal architecture for all enterprises;
- a production SLA;
- a substitute for application-specific discovery and testing;
- exhaustive compliance implementation.

The design intentionally favors **clear architectural decisions and justified trade-offs over unnecessary service complexity**.

---

# 21. What This Project Demonstrates

From an architecture and engineering perspective, this project demonstrates the ability to:

- translate business drivers into technical architecture;
- assess rather than blindly rehost workloads;
- design an Azure enterprise landing zone;
- separate platform and workload responsibilities;
- design secure hybrid connectivity;
- apply Zero Trust and least-privilege principles;
- design a transition from on-premises Active Directory to Microsoft Entra ID;
- use PaaS modernization where it creates operational value;
- plan workload migration waves based on dependencies;
- plan controlled offline cutovers and evaluate low-downtime alternatives;
- define rollback and recovery procedures;
- apply governance and Policy as Code concepts;
- specify repeatable infrastructure using Terraform;
- design CI/CD authentication with federated identity;
- design centralized observability;
- incorporate FinOps and cost accountability;
- document architecture decisions and trade-offs;
- align a workload with the Azure Well-Architected Framework.

---

# 22. References

Microsoft architecture guidance used as a reference for this case study:

- [Microsoft Cloud Adoption Framework](https://learn.microsoft.com/azure/cloud-adoption-framework/)
- [Azure Landing Zones](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/landing-zone/)
- [Azure Landing Zones for On-Premises Experts](https://learn.microsoft.com/azure/migration/migrate-from-on-premises-platform-landing-zone)
- [Azure Well-Architected Framework](https://learn.microsoft.com/azure/well-architected/)
- [Azure Migrate - Dependency Analysis](https://learn.microsoft.com/azure/migrate/concepts-dependency-visualization)
- [Azure Database Migration Service](https://learn.microsoft.com/azure/dms/)
- [Azure Policy as Code](https://learn.microsoft.com/azure/governance/policy/concepts/policy-as-code)
- [Azure Private Link in Hub-and-Spoke Networks](https://learn.microsoft.com/azure/architecture/networking/guide/private-link-hub-spoke-network)
- [Azure Hybrid Connectivity](https://learn.microsoft.com/azure/networking/hybrid-connectivity)

---

# 23. Intended Audience

- Cloud Architects
- Solution Architects
- Infrastructure Architects

---

# Disclaimer

This repository is a technical demonstration and architectural study.
No production credentials or sensitive configuration data are included.

Professional portfolio case study focused on enterprise architecture, Azure migration, governance, security, networking, automation and operational design.
