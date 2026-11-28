# Enterprise Cloud Migration to Microsoft Azure

> **Enterprise-grade architecture and migration strategy for moving on-premises workloads to Microsoft Azure, with a focus on security, governance, hybrid connectivity, operational resilience, and controlled modernization.**

![Azure](https://img.shields.io/badge/Microsoft_Azure-Cloud-0078D4?logo=microsoftazure&logoColor=white)
![Terraform](https://img.shields.io/badge/IaC-Terraform-844FBA?logo=terraform&logoColor=white)
![GitHub Actions](https://img.shields.io/badge/CI%2FCD-GitHub_Actions-2088FF?logo=githubactions&logoColor=white)
![Architecture](https://img.shields.io/badge/Focus-Enterprise_Architecture-2F4F4F)
![Security](https://img.shields.io/badge/Design-Security_by_Design-darkgreen)

---

## Executive Summary

This project presents the target architecture and migration strategy for moving a realistic mid-size organization's legacy datacenter workloads to Microsoft Azure.

This is **not a simple lift-and-shift lab**. The project is designed as an architecture case study covering the decisions normally required before an enterprise production migration:

- Azure landing zone and subscription strategy
- governance and Azure Policy guardrails
- hybrid network connectivity
- identity and privileged-access design
- private PaaS connectivity
- workload-by-workload migration decisions
- Infrastructure as Code and CI/CD
- centralized logging and security monitoring
- backup, RTO/RPO and disaster recovery
- phased migration waves
- low-downtime production cutover and rollback
- FinOps and post-migration optimization

The design follows the **Microsoft Cloud Adoption Framework (CAF)** and is evaluated against the five pillars of the **Azure Well-Architected Framework (WAF)**: Reliability, Security, Cost Optimization, Operational Excellence and Performance Efficiency.

> **Portfolio scenario:** ARK Corp is a fictional B2B organization created for this architecture case study. The project demonstrates architecture and migration decision-making rather than representing a real employer's production environment.

---

## Architecture at a Glance

```mermaid
flowchart TB
    USERS[Business Users]
    ONPREM[On-Premises Datacenter]
    ENTRA[Microsoft Entra ID]

    subgraph Azure["Microsoft Azure"]
        subgraph Hub["Platform Landing Zone - Hub"]
            VPN[VPN Gateway]
            AFW[Azure Firewall]
            DNS[DNS Private Resolver]
            BASTION[Azure Bastion]
            MON[Azure Monitor / Log Analytics]
        end

        subgraph Workload["Production Application Landing Zone - Spoke"]
            WAF[Application Gateway + WAF]
            APP[Azure App Service]
            FUNC[Azure Functions\nInvoice Processing]
            SQL[(Azure SQL Database)]
            KV[Azure Key Vault]
            AI[Application Insights]
        end

        subgraph Governance["Governance & Security"]
            POLICY[Azure Policy]
            DEFENDER[Defender for Cloud]
            RBAC[RBAC / PIM]
            COST[Cost Management]
        end
    end

    USERS --> WAF --> APP
    ONPREM <-->|IPsec Site-to-Site VPN| VPN
    VPN --> AFW --> Workload

    APP --> SQL
    APP --> KV
    FUNC --> SQL
    FUNC --> KV
    APP -. telemetry .-> AI --> MON

    ENTRA --> APP
    ENTRA --> RBAC

    POLICY -. guardrails .-> Hub
    POLICY -. guardrails .-> Workload
    DEFENDER -. posture .-> Workload
```

### Key Architecture Decisions

| Area | Decision | Why |
|---|---|---|
| Cloud foundation | Platform landing zone + workload landing zones | Separate centralized governance from application ownership |
| Network | Hub-and-spoke | Centralize hybrid connectivity, routing and shared controls |
| Hybrid connectivity | Site-to-Site VPN initially | Appropriate for the initial scale and budget; ExpressRoute remains an evolution path |
| Web application | Rehost then light replatform to App Service | Modernize without requiring a full rewrite |
| Database | Replatform to Azure SQL Database | Remove database infrastructure management and improve resilience |
| Batch processing | Light refactor to Azure Functions | Replace server-bound scheduled processing with managed execution |
| Identity | Hybrid AD + Microsoft Entra ID | Preserve legacy dependencies during transition |
| PaaS access | Private Endpoints | Reduce unnecessary public exposure |
| Secrets | Azure Key Vault + managed identities | Avoid credentials in code and configuration |
| IaC | Terraform | Repeatable, versioned and auditable infrastructure |
| Pipeline authentication | GitHub OIDC federation | Avoid long-lived Azure deployment secrets |
| Migration model | Dependency-aware migration waves | Reduce business and technical risk |

---

# 1. Business Context

**Company:** ARK Corp  
**Industry:** B2B Retail  
**Size:** ~500 employees  
**Current state:** On-premises virtualized datacenter with mostly manual deployment and limited cloud maturity.

## Business Drivers

- Improve availability and resilience of the Order Management System.
- Reduce dependence on aging datacenter infrastructure.
- Reduce infrastructure administration through managed services.
- Establish disaster recovery capabilities.
- Increase deployment speed and consistency.
- Improve security visibility and access governance.
- Introduce cost accountability.
- Create a governed Azure foundation for future workloads.

## Constraints

- Small infrastructure team.
- Controlled migration budget.
- Minimal production disruption.
- No full application rewrite in phase one.
- Existing Active Directory dependencies must continue to function.
- Migration must be phased and reversible.
- Security and governance controls must exist before production workloads land in Azure.

---

# 2. Current State and Risks

## Existing Workloads

| Component | Current State | Main Risk |
|---|---|---|
| Order Management Web Application | Monolithic application hosted on a VM | Manual deployment and limited scalability |
| Relational Database | Single SQL instance | Single point of failure |
| Invoice Batch Job | Nightly scheduled process | Server dependency and limited monitoring |
| Identity | On-premises Active Directory | Legacy authentication dependencies |

```mermaid
flowchart LR
    U[Business Users] --> FW[Perimeter Firewall]
    FW --> WEB[Order Management Web VM]
    WEB --> SQL[(Single SQL Server)]
    WEB --> AD[Active Directory]
    BATCH[Nightly Invoice Job] --> SQL
    BATCH --> AD

    subgraph DC["On-Premises Datacenter"]
        FW
        WEB
        SQL
        BATCH
        AD
    end
```

### Identified Issues

- single points of failure;
- limited elasticity;
- manually provisioned infrastructure;
- configuration drift;
- fragmented monitoring;
- weak disaster recovery capability;
- undocumented application dependencies;
- high operational dependency on a small number of administrators.

---

# 3. Architecture Requirements

| Area | Requirement |
|---|---|
| Availability | Remove known SPOFs and use resilient managed services where justified |
| Security | Least privilege, MFA, private access, encryption and centralized posture management |
| Governance | Policy, RBAC, subscriptions, naming, tagging and cost guardrails |
| Operations | Central logs, metrics, alerts, dashboards and runbooks |
| Recovery | Workload-specific RTO/RPO with tested restore procedures |
| Deployment | Source-controlled Infrastructure as Code |
| Change control | Pull-request review and automated validation |
| Migration | Dependency-aware waves with cutover and rollback plans |
| Cost | Budgets, ownership tags, rightsizing and optimization reviews |

---

# 4. Workload Assessment and Migration Strategy

The architecture does not apply a single migration pattern to every workload.

**Azure Migrate** is used during discovery to collect inventory, utilization and dependency information before workloads are grouped into migration waves.

| Workload | Strategy | Target | Architectural Intent |
|---|---|---|---|
| Web application | Rehost -> light replatform | Azure App Service; Azure VM fallback if compatibility blocks PaaS | Modernize without a full rewrite |
| SQL database | Replatform | Azure SQL Database | Move from self-managed database infrastructure to managed PaaS |
| Invoice batch | Light refactor | Azure Functions | Remove server-bound scheduling |
| Identity | Retain + hybridize | AD + Microsoft Entra ID | Preserve legacy compatibility while enabling cloud controls |
| Monitoring | Modernize | Azure Monitor + Log Analytics + Application Insights | Centralized telemetry |
| Deployment | Modernize | Terraform + GitHub Actions | Repeatable and auditable infrastructure |

## Migration Principles

1. **Discover before designing.**
2. **Modernize selectively, not automatically.**
3. **Migrate tightly coupled components together.**
4. **Build platform guardrails before production workloads.**
5. **Rehearse before production cutover.**
6. **Keep the source environment until migration exit criteria are met.**

---

# 5. Azure Landing Zone and Governance

The design separates:

- **Platform Landing Zone:** shared connectivity, management, identity and governance.
- **Application Landing Zones:** subscriptions where workloads operate inside centrally defined guardrails.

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

The hierarchy is intentionally simple. More management groups are added only when delegation or policy requirements justify the complexity.

## Subscription Strategy

| Subscription | Purpose |
|---|---|
| `ark-platform-connectivity` | Hub network, VPN/ExpressRoute gateway, firewall and DNS |
| `ark-platform-management` | Central monitoring and operational tooling |
| `ark-prod-oms` | Production Order Management workload |
| `ark-nonprod-oms` | Development, test and pre-production |
| `ark-sandbox` | Controlled experimentation |

## Governance Guardrails

Representative Azure Policy controls:

- allowed regions;
- required tags;
- diagnostic settings;
- secure transport;
- public network exposure;
- approved resource types/SKUs;
- baseline Defender for Cloud configuration;
- private connectivity requirements for sensitive PaaS services.

Policy enforcement follows a controlled lifecycle:

```text
Audit -> Remediate -> Validate -> Deny
```

This reduces the risk of applying restrictive policies to production without understanding their effect.

### Mandatory Tags

`Application` · `Environment` · `Owner` · `CostCenter` · `DataClassification` · `Criticality` · `ManagedBy`

---

# 6. Hybrid Network Design

## Hub-and-Spoke

### Hub services

- Azure VPN Gateway
- Azure Firewall
- Azure Bastion
- Azure DNS Private Resolver
- centralized routing
- shared monitoring integration

### Application spoke

The production workload is isolated in its own VNet and uses dedicated subnets for ingress, application integration and private endpoints as required.

## Connectivity Decision

### Phase 1: Site-to-Site VPN

Selected initially because it provides:

- lower cost;
- fast implementation;
- sufficient capability for the first migration phase;
- hybrid coexistence while dependencies are removed.

### ExpressRoute Adoption Trigger

ExpressRoute becomes appropriate if the organization requires:

- predictable private WAN performance;
- sustained high-volume traffic;
- tighter latency requirements;
- stronger connectivity resiliency.

This is deliberately a **requirements-driven decision**, not an assumption that every enterprise workload automatically requires ExpressRoute.

## Traffic and Exposure

- Application Gateway WAF protects inbound web traffic.
- Administrative RDP/SSH is not exposed directly to the internet.
- Azure Bastion is used for supported IaaS administration.
- NSGs enforce subnet-level segmentation.
- Azure Firewall can provide centralized egress/hybrid inspection.
- Azure SQL and Key Vault use Private Endpoints where appropriate.
- Public access is disabled on sensitive PaaS resources when private connectivity is enabled.

## Hybrid DNS

Azure DNS Private Resolver supports resolution between:

- Azure workloads;
- Private Endpoint zones;
- on-premises AD DNS;
- public DNS.

DNS is treated as part of the connectivity design, not an afterthought.

---

# 7. Identity and Access

The migration uses a hybrid identity model during transition.

- On-premises AD remains available for legacy dependencies.
- Required identities are synchronized to Microsoft Entra ID.
- Azure-native services prefer Entra authentication.
- RBAC is assigned to groups rather than individual administrators.
- MFA and Conditional Access protect privileged access.
- PIM provides just-in-time privileged elevation where licensing permits.
- Managed identities are preferred over credentials.
- Secrets and certificates are stored in Azure Key Vault.
- Emergency access accounts are separately protected and monitored.

### Legacy AD Dependencies

Discovery must identify LDAP, Kerberos, domain join and service-account dependencies.

If migrated workloads still require AD protocols, either:

1. retain routed access to on-premises domain controllers during transition, or
2. deploy resilient domain-controller capacity in Azure.

The decision is based on measured application dependency and recovery requirements.

---

# 8. Security Architecture

Security is applied across identity, network, data, workload and management planes.

| Layer | Controls |
|---|---|
| Identity | Entra ID, MFA, Conditional Access, RBAC, PIM, access reviews |
| Ingress | Application Gateway WAF |
| Network | Firewall, NSGs, private routing, Bastion |
| PaaS | Private Endpoints, restricted public access |
| Secrets | Key Vault and managed identities |
| Data | TLS, platform encryption, database auditing/protection |
| Posture | Microsoft Defender for Cloud |
| Operations | Centralized security and platform logging |

The architecture follows a Zero Trust principle: **network location alone does not establish trust**.

Access must be supported by authenticated identity, explicit authorization, encrypted communication and observable activity.

Microsoft Sentinel can be integrated when a cloud-native SIEM/SOAR capability is justified by the organization's SOC model and budget.

---

# 9. Reliability, Backup and Disaster Recovery

Recovery requirements are defined by workload criticality.

## Illustrative Design Targets

| Workload | Tier | Target RTO | Target RPO |
|---|---:|---:|---:|
| Order Management Application | 1 | <= 2 hours | <= 15 minutes |
| Order Management Database | 1 | <= 2 hours | <= 15 minutes |
| Invoice Processing | 2 | <= 8 hours | <= 24 hours |
| Platform Configuration | 2 | <= 4 hours | Source-controlled IaC |

These are case-study targets, not Azure service guarantees.

## Resilience Strategy

- use availability-zone capabilities where the selected service/region supports them;
- use Azure SQL managed backup capabilities;
- evaluate geo-redundant backup, geo-replication or failover groups against actual RTO/RPO;
- keep application compute reproducible through CI/CD;
- keep infrastructure reproducible through IaC;
- perform scheduled restore and failover tests.

> **A backup is not a disaster recovery strategy until recovery has been tested.**

For a Canadian deployment, Canada Central and Canada East are logical region candidates subject to workload requirements and service availability.

---

# 10. Observability and Operations

Centralized telemetry includes:

- Azure Activity Logs;
- Azure Monitor metrics;
- Log Analytics;
- Application Insights;
- Application Gateway and Firewall logs;
- Azure SQL telemetry;
- Key Vault audit events;
- Defender for Cloud findings.

Alerts focus on actionable conditions such as:

- application availability;
- elevated error rate or latency;
- failed invoice processing;
- database connection/capacity issues;
- VPN health;
- backup failures;
- resource-health events;
- security findings;
- budget thresholds.

Operational process:

```text
Detect -> Alert -> Triage -> Mitigate -> Recover -> RCA -> Improve
```

---

# 11. Migration Waves

Azure migration is executed in controlled waves.

```mermaid
flowchart LR
    W0[Wave 0\nDiscover & Assess]
    W1[Wave 1\nLanding Zone]
    W2[Wave 2\nIdentity & Operations]
    W3[Wave 3\nPilot Batch Workload]
    W4[Wave 4\nOMS + Database]
    W5[Wave 5\nOptimize & Decommission]

    W0 --> W1 --> W2 --> W3 --> W4 --> W5
```

## Wave 0 — Discover and Assess

- inventory infrastructure and applications;
- collect utilization data;
- identify dependencies;
- assess Azure readiness and compatibility;
- identify business owners;
- classify workload criticality;
- define migration groups and RTO/RPO.

**Exit:** dependency map and migration decisions approved.

## Wave 1 — Platform Landing Zone

- management groups and subscriptions;
- RBAC and Azure Policy;
- hub network;
- VPN;
- firewall and DNS;
- central monitoring;
- Defender for Cloud;
- budgets and tagging.

**Exit:** connectivity, DNS, logging and policy baseline validated.

## Wave 2 — Identity and Operations

- hybrid identity;
- privileged access;
- operational alerts;
- backup standards;
- emergency-access and incident runbooks.

**Exit:** authentication, administration and operations tested.

## Wave 3 — Pilot Workload

The lower-risk invoice process validates:

- Terraform deployment;
- CI/CD;
- Key Vault;
- managed identities;
- telemetry;
- alerting;
- support ownership.

Lessons learned are applied before the Tier-1 workload moves.

## Wave 4 — Order Management Application + Database

The web application and database are treated as one dependency group.

- assess database compatibility;
- provision Azure SQL target;
- rehearse migration;
- establish supported low-downtime synchronization;
- deploy application target;
- validate authentication and integrations;
- perform production cutover.

## Wave 5 — Stabilize and Decommission

- hypercare;
- performance tuning;
- security remediation;
- rightsizing;
- cost review;
- close rollback window;
- obtain business sign-off;
- decommission source systems.

---

# 12. Low-Downtime Cutover and Rollback

The design target is **minimal user-visible downtime**, rather than an unqualified claim of absolute zero downtime.

## Pre-Cutover

- migration rehearsal complete;
- change approved;
- backup/restore validated;
- target health checks passed;
- database synchronization verified;
- application change freeze applied if required;
- DNS TTL reduced where relevant;
- business and rollback decision owners identified.

## Cutover

```text
1. Validate source and target health
2. Restrict application writes if required
3. Apply final database synchronization
4. Validate source/target consistency
5. Activate target application
6. Redirect traffic
7. Execute technical smoke tests
8. Execute business validation
9. Monitor application and security telemetry
10. Declare cutover successful
```

## Rollback Triggers

Examples:

- data integrity failure;
- critical authentication failure;
- downstream integration failure;
- unacceptable application error rate;
- severe performance degradation;
- critical security control failure.

## Rollback Principle

The source remains available until the exit criteria are met.

If the new database has already accepted writes, rollback requires a **data reconciliation or reverse-synchronization plan**. Redirecting DNS alone is not considered a complete database rollback strategy.

---

# 13. Infrastructure as Code and CI/CD

Terraform manages repeatable infrastructure such as networking, resource groups, monitoring, Key Vault, workload services and selected governance controls.

Production Terraform state is remote and access-controlled.

GitHub Actions authenticates to Azure using **OIDC/workload identity federation**, avoiding long-lived deployment secrets.

```mermaid
flowchart LR
    DEV[Engineer] --> PR[Pull Request]
    PR --> FMT[terraform fmt]
    FMT --> VAL[terraform validate]
    VAL --> CHECK[Security / Policy Checks]
    CHECK --> PLAN[terraform plan]
    PLAN --> REVIEW[Peer / Architecture Review]
    REVIEW --> MERGE[Merge]
    MERGE --> APPLY[Controlled Apply]
    APPLY --> VERIFY[Post-Deployment Validation]
```

### Deployment Principles

- reusable modules;
- separate environment configuration;
- no secrets in Git;
- pull-request review;
- automated validation;
- controlled provider versions;
- production approval gate;
- reconcile emergency portal changes back into code.

---

# 14. FinOps

Cost is treated as an architecture concern.

Controls include:

- ownership and cost-center tags;
- budgets and threshold alerts;
- workload-level cost reporting;
- Azure Advisor review;
- rightsizing after representative utilization;
- cleanup of unused resources;
- autoscaling where appropriate;
- service-tier reviews;
- reservations/commitments only after usage stabilizes.

The design evaluates **total operating cost**, not only the Azure line-item price.

A managed database may cost more than a small VM while reducing patching, clustering, backup infrastructure and platform administration.

---

# 15. Architecture Decision Records

| ADR | Decision |
|---|---|
| ADR-001 | Platform landing zone + application landing zones |
| ADR-002 | Hub-and-spoke topology |
| ADR-003 | Site-to-Site VPN first, ExpressRoute on requirement trigger |
| ADR-004 | App Service preferred over permanent VM hosting |
| ADR-005 | Azure SQL Database preferred over self-managed SQL VM |
| ADR-006 | Hybrid identity during transition |
| ADR-007 | Private Endpoints for sensitive PaaS services |
| ADR-008 | Terraform for Infrastructure as Code |
| ADR-009 | OIDC federation for GitHub Actions |
| ADR-010 | Application and database migrated as one dependency group |

A full ADR captures:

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

# 16. Azure Well-Architected Alignment

| WAF Pillar | Design Response |
|---|---|
| **Reliability** | Managed services, recovery targets, backups, restore testing, zone-aware design, IaC rebuild |
| **Security** | Entra ID, MFA, PIM, WAF, Firewall, NSGs, Private Endpoints, Key Vault, Defender |
| **Cost Optimization** | Rightsizing, budgets, tagging, managed services, measured commitment discounts |
| **Operational Excellence** | IaC, CI/CD, central logging, runbooks, alerting and controlled changes |
| **Performance Efficiency** | Managed scaling, baselining, App Service scaling and database tier review |

Trade-offs are documented rather than hidden.

Example: stronger database resiliency can increase cost; the selected design must be justified by the business RTO/RPO.

---

# 17. Main Risks and Trade-offs

| Risk / Trade-off | Response |
|---|---|
| VPN bandwidth becomes insufficient | Monitor utilization and move to ExpressRoute when trigger criteria are met |
| Application cannot run on App Service | Compatibility assessment + Azure VM fallback |
| Azure SQL feature incompatibility | Pre-migration assessment; consider SQL Managed Instance or SQL VM |
| Hybrid identity adds complexity | Dependency inventory + explicit modernization exit plan |
| Policy blocks valid workloads | Audit -> remediate -> validate -> deny |
| Private Endpoints complicate DNS | Central Private DNS architecture and pre-migration tests |
| PaaS changes application behavior | Pre-production testing and migration rehearsal |
| Database rollback causes divergence | Define reconciliation strategy before cutover |
| Cloud spend grows without ownership | Tags, budgets, reporting and FinOps reviews |
| Small team inherits excessive complexity | Prefer managed services and justify every shared platform component |

---

# 18. Migration Acceptance Criteria

Migration is complete only after functional, security, operational and recovery validation.

### Platform

- hybrid connectivity and DNS verified;
- RBAC and policies tested;
- logging centralized;
- security posture reviewed;
- budgets and backup policies enabled.

### Application

- authentication succeeds;
- business transactions succeed;
- integrations succeed;
- performance meets agreed baseline;
- no unresolved critical telemetry errors.

### Security

- no unintended public exposure;
- secrets stored in Key Vault;
- privileged access validated;
- security alerts and audit events visible.

### Recovery

- successful backup;
- restore test completed;
- measured recovery compared with RTO/RPO;
- runbook documented.

### Final Exit

- business owner sign-off;
- hypercare complete;
- no unresolved critical defects;
- rollback window formally closed;
- source decommission approved.

---

# 19. Scope and Limitations

This project focuses on:

- architecture and migration strategy;
- Azure landing zones;
- governance;
- hybrid networking;
- identity;
- security;
- operational readiness;
- selective PaaS modernization;
- IaC and CI/CD;
- cutover, rollback and DR planning.

It does not represent:

- a full application rewrite;
- an exhaustive compliance implementation;
- a universal Azure architecture;
- a production SLA;
- a substitute for application-specific discovery and testing.

The architecture intentionally favors **clear decisions and justified trade-offs over unnecessary Azure service complexity**.

---

# 20. What This Project Demonstrates

This case study demonstrates the ability to:

- translate business requirements into cloud architecture;
- assess workloads instead of blindly rehosting them;
- design an Azure enterprise landing zone;
- design secure hybrid connectivity;
- integrate Active Directory with Entra ID;
- apply least privilege and private-access patterns;
- choose between IaaS and PaaS based on constraints;
- plan dependency-aware migration waves;
- design production cutover and rollback procedures;
- incorporate RTO/RPO and disaster recovery;
- manage infrastructure through Terraform;
- secure deployment pipelines with federated identity;
- establish centralized observability;
- integrate governance and FinOps;
- document architecture decisions and trade-offs.

---

# 21. References

- [Microsoft Cloud Adoption Framework](https://learn.microsoft.com/azure/cloud-adoption-framework/)
- [Azure Landing Zones](https://learn.microsoft.com/azure/cloud-adoption-framework/ready/landing-zone/)
- [Azure Landing Zones for On-Premises Experts](https://learn.microsoft.com/azure/migration/migrate-from-on-premises-platform-landing-zone)
- [Azure Well-Architected Framework](https://learn.microsoft.com/azure/well-architected/)
- [Azure Migrate Dependency Analysis](https://learn.microsoft.com/azure/migrate/concepts-dependency-visualization)
- [Azure Database Migration Service](https://learn.microsoft.com/azure/dms/)
- [Azure Policy as Code](https://learn.microsoft.com/azure/governance/policy/concepts/policy-as-code)
- [Azure Private Link in Hub-and-Spoke Networks](https://learn.microsoft.com/azure/architecture/networking/guide/private-link-hub-spoke-network)
- [Azure Hybrid Connectivity](https://learn.microsoft.com/azure/networking/hybrid-connectivity)

---

# 22. Intended Audience

- Cloud Architects
- Solution Architects
- Infrastructure Architects

---
# Detailed Architecture Documentation

For the complete architecture rationale, migration phases, security model,
disaster recovery strategy and architecture decisions:

- [Read the full architecture case study](docs/architecture-case-study.md)
---

# Disclaimer

This repository is a technical demonstration and architectural study.
No production credentials or sensitive configuration data are included.

Professional portfolio case study focused on enterprise architecture, Azure migration, governance, security, networking, automation and operational design.
