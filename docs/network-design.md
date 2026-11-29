# Network design and validation contract

The enterprise design uses proposed address ranges. The lab deployed hub and spoke networks and validated selected flows over a VMware-to-Azure point-to-site VPN. Recheck overlap with the actual local networks before redeploying.

## Boundaries and addressing

PaaS services are managed Azure services. Their private endpoints and integration interfaces occupy subnets; this does not mean the entire service runs in the customer's VNet.

| Network / subnet | Proposed range | Role |
|---|---|---|
| Enterprise hub | 10.60.0.0/16 | Shared hybrid connectivity and DNS |
| Enterprise workload spoke | 10.61.0.0/16 | Application network |
| Application Gateway subnet | 10.61.0.0/24 | Full target ingress tier |
| Application integration subnet | 10.61.1.0/26 | Outbound App Service integration; service delegation required |
| Private endpoint subnet | 10.61.2.0/24 | SQL, Key Vault and App Service private endpoints |
| Validation client subnet | 10.61.3.0/27 | Optional temporary connected test VM |

The hub's gateway, firewall, resolver and management subnets require service-specific sizing before enterprise deployment. The lab deployed the VPN gateway, inbound resolver and SQL and Key Vault private endpoints. The application ingress tier, firewall and site-to-site network belong to the enterprise design.

## Intended traffic

```mermaid
flowchart LR
    U[User] -->|HTTPS| GW[Application Gateway WAF]
    GW -->|HTTPS through private endpoint| APP[App Service]
    APP -->|Outbound VNet Integration| INT[Integration subnet]
    INT --> SQLPE[SQL private endpoint]
    INT --> KVPE[Key Vault private endpoint]
    SQLPE --> SQL[(Azure SQL Database)]
    KVPE --> KV[Key Vault]
    CLIENT[Connected validation client] --> SQLPE
    CLIENT --> KVPE
```

| Source → destination | Required design / evidence |
|---|---|
| User → Application Gateway | HTTPS listener, certificate, WAF configuration and public DNS |
| Application Gateway → App Service | App private endpoint, resolvable backend name, correct host/TLS settings and healthy probe |
| App Service → SQL | VNet Integration, SQL private DNS, selected SQL connection policy and required ports |
| App Service → Key Vault | VNet Integration, private DNS, HTTPS and resource authorization |
| On-premises → Azure | Non-overlapping addresses, VPN/peering transit configuration, DNS forwarding and return routes |
| Azure → on-premises | Explicit DNS forwarding and routes; protocol-specific authentication validation |
| Deployment runner → backend/data plane | Reachability to any restricted Terraform backend, Key Vault and application deployment endpoints |

Do not assume that peering forces traffic through Azure Firewall. Document UDRs and return paths for each inspected flow before enabling centralized inspection. Validate symmetric paths and the effect on private endpoint traffic.

## DNS and exposure

- SQL private DNS zone: `privatelink.database.windows.net`.
- Key Vault private DNS zone: `privatelink.vaultcore.azure.net`.
- App Service private DNS zone: `privatelink.azurewebsites.net`; include the SCM record if the deployment path uses it.
- Link zones to the VNets that require resolution. A peering relationship alone is not a DNS-zone link.
- Use service hostnames rather than private IP literals so TLS name validation remains correct.
- In the enterprise design, on-premises DNS forwards the appropriate Azure service namespaces to the resolver inbound endpoint; Azure forwards on-premises namespaces through an outbound endpoint/ruleset. Verify the actual public-to-private CNAME chain.
- Validate the private path before disabling public service access. Once disabled, verify public data-plane access fails.

App Service private endpoints are for incoming traffic; VNet Integration is for outgoing traffic and cannot use the same subnet. [Microsoft documentation](https://learn.microsoft.com/en-us/azure/app-service/overview-private-endpoint).

## Runner and identity boundary

OIDC establishes the pipeline's Azure identity. RBAC determines its permissions. Network configuration determines whether it can reach a private endpoint or a restricted state backend. These are three separate checks.

For the initial lab, run private data-plane checks from a connected test client. If the deployment workflow needs private connectivity, select a supported runner network model and document its lifecycle before claiming end-to-end CI/CD. Do not solve a reachability failure by permanently opening all services publicly.

## Validation record

| ID | Check | Pass condition | Lab result |
|---|---|---|---|
| NET-01 | Resolve SQL and Key Vault from connected client | Expected endpoint IPs returned | Passed |
| NET-02 | Authorized connected request | SQL query and Key Vault metadata request succeed | Passed |
| NET-03 | Unauthorized connected identity | Service denies access despite network reachability | Pending |
| NET-04 | Unconnected public request | Data-plane access blocked after public access is disabled | Passed |
| NET-05 | Application access | Application reaches the intended private resources | Future application validation |
| NET-06 | Full target ingress | Gateway probe succeeds and public backend bypass fails | Future application validation |
| NET-07 | Hybrid extension | Both DNS directions and intended routed flows pass | Future site-to-site validation |

See the [private access evidence](validation-record.md#private-access-from-vmware) for the VMware test and the [runtime status](validation-record.md#azure-and-runtime-status) for both services' results.
