# Architecture decisions

Status: **proposed for the fictional case study; not deployment evidence**.
The decisions draw on Microsoft documentation and remain subject to the acceptance criteria listed in each record.

## ADR-004 — Application hosting

**Context.** A VM-hosted order application is to be modernized without a full rewrite. Its runtime, authentication protocols and local-state dependencies have not been inventoried.

**Decision.** Prefer direct replatforming to App Service after a compatibility assessment. There is no mandatory intermediate Azure VM. A rehost to an Azure VM is a fallback requiring an updated design and cost estimate.

**Alternatives.** Permanent VM hosting offers more compatibility but retains OS administration. Containers add a packaging and operating-model change not justified by the current evidence.

**Consequences.** Before accepting App Service, record the runtime/version, file-system use, session storage, background jobs, integrations and authentication method. Do not assume that synchronizing users to Entra ID makes a Kerberos/domain-joined application compatible with App Service.

**Security and operations.** Externalize state and use managed identity for supported resource access. Document an authentication change if required. Establish health checks, logs and an application deployment procedure.

**Cost.** Select the hosting plan only after confirming networking and capacity requirements. No plan price or performance claim has been validated.

**Acceptance gate.** A representative application must pass authentication, SQL access, configuration and restart tests on the selected hosting plan.

## ADR-005 — Database target and migration method

**Context.** Azure SQL Database is the preferred target, but the source version, size, SQL features, change rate and permitted outage are unknown. Minimal downtime cannot yet be quantified.

**Decision.** Use an offline migration with SqlPackage for the small validation lab. Fence source writes, migrate schema and data, and compare the complete snapshots. The rehearsal reopened the VMware source after validation. For enterprise cutover, accept the offline method only if a representative rehearsal fits the business-approved maintenance window. [Lab results](validation-record.md#migration-rehearsal).

**Tooling constraint.** Microsoft's DMS comparison lists offline migration for Azure SQL Database and online migration for SQL Managed Instance and SQL Server on Azure VMs. A reference to DMS does not establish online migration support for this target. [Microsoft DMS overview](https://learn.microsoft.com/en-us/azure/dms/dms-overview).

**Alternatives.** If the outage is unacceptable, investigate a supported synchronization method for the actual source, or revise the target to SQL Managed Instance/SQL VM after compatibility and cost assessment. Neither alternative is assumed implemented.

**Consequences.** Complete a source inventory covering version/edition, database size, collation, SQL Agent jobs, cross-database references, linked servers, CLR usage and identity dependencies. Choose and document the exact migration tool after that inventory. Rehearse schema conversion, data transfer, permissions and application checks.

**Security and operations.** Use synthetic data in the lab. Keep source and target write ownership exclusive. Treat production write enablement as the point after which a simple source rollback is unsafe.

**Cost.** Include temporary source/target overlap, migration tooling and data-transfer costs. A small lab database does not establish production sizing or duration.

**Acceptance gate.** Record tool/version, dataset size, start/end timestamps, validation results, measured outage and the accepted maximum outage. No production migration decision is final until this gate passes.

## ADR-007 — Private PaaS connectivity

**Context.** The target must allow application access to SQL and Key Vault while controlling public exposure. A diagram placing PaaS inside a VNet is insufficient to prove that traffic is private.

**Decision.** Use explicit private endpoints for SQL and Key Vault, private DNS, and application VNet Integration for outbound connections. For the full target architecture, Application Gateway reaches App Service through its private endpoint; disable the application's public network access after validating this path. The smaller lab validates a subset and documents any omitted ingress tier.

**Alternatives.** Public endpoints with restricted access can simplify connectivity but do not meet this case study's private-access objective. An isolated application environment adds scope and cost that have not been justified.

**Consequences.** Maintain separate application integration and private-endpoint subnets. App Service private endpoints serve inbound traffic; VNet Integration serves outbound traffic. [Microsoft App Service networking guidance](https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint).

**Security and operations.** Private networking supplements identity authorization. Test intended access and denied access separately. Include deployment agents and Terraform state access in the network design; OIDC authentication alone does not provide network reachability.

**Cost.** Account for endpoint hours, processed data, DNS and any test compute. VPN, Firewall, Bastion and Application Gateway are separate enterprise components, not implicit minimum-lab requirements.

**Acceptance gate.** From a connected client, service names resolve to expected private IPs and authorized requests succeed. From an unconnected client, data-plane requests fail. Capture DNS and request results without credentials.

## ADR-010 — Migration group and pilot isolation

**Context.** The web application and invoice process both depend on the source database. Moving the invoice writer early would introduce a production hybrid dependency and duplicate-execution risk.

**Decision.** Pilot the invoice execution pattern against synthetic data in an isolated test database. Keep all production writers on the source until the application/database migration wave. At cutover, stop the web writer, invoice scheduler and every integration writer together.

**Alternatives.** An early production batch migration is possible only with documented hybrid authentication, connectivity, outage behavior and duplicate prevention. This complexity is not justified for the first pilot.

**Consequences.** The pilot proves an execution pattern, not production AD integration or end-to-end business migration. Production validation must cover those omitted dependencies later.

**Security and operations.** Suppress real invoice delivery. Use unique business keys and explicit execution ownership to prevent duplicate invoice creation. Recover failed batches through a documented retry/reconciliation procedure.

**Cost.** A synthetic pilot can use a small disposable dataset. It does not need a permanent copy of the enterprise environment.

**Acceptance gate.** Execute the pilot twice and demonstrate the agreed duplicate-handling behavior. Prove that the old production scheduler is stopped before enabling its replacement.
