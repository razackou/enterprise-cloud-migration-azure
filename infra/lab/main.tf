data "azurerm_resource_group" "lab" {
  name = var.resource_group_name
}
data "azurerm_client_config" "current" {}

locals {
  location = data.azurerm_resource_group.lab.location
  tags = {
    Application = "EnterpriseCloudMigration"
    Environment = "Lab"
    Owner       = var.owner
    ManagedBy   = "Terraform"
    CostCenter  = "Portfolio"
  }
}

resource "azurerm_virtual_network" "hub" {
  name                = "${var.prefix}-hub"
  location            = local.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = [var.hub_cidr]
  tags                = local.tags
}
resource "azurerm_virtual_network" "spoke" {
  name                = "${var.prefix}-spoke"
  location            = local.location
  resource_group_name = data.azurerm_resource_group.lab.name
  address_space       = [var.spoke_cidr]
  tags                = local.tags
}
resource "azurerm_subnet" "endpoints" {
  name                 = "private-endpoints"
  resource_group_name  = data.azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.spoke.name
  address_prefixes     = [cidrsubnet(var.spoke_cidr, 8, 2)]
}
resource "azurerm_subnet" "resolver" {
  name                 = "resolver-inbound"
  resource_group_name  = data.azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.hub_cidr, 12, 16)]
  delegation {
    name = "dns-resolver"
    service_delegation {
      name    = "Microsoft.Network/dnsResolvers"
      actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
    }
  }
}
resource "azurerm_virtual_network_peering" "hub_to_spoke" {
  name                      = "hub-to-spoke"
  resource_group_name       = data.azurerm_resource_group.lab.name
  virtual_network_name      = azurerm_virtual_network.hub.name
  remote_virtual_network_id = azurerm_virtual_network.spoke.id
  allow_forwarded_traffic   = true
  allow_gateway_transit     = var.enable_vpn
  depends_on                = [azurerm_virtual_network_gateway.lab]
}
resource "azurerm_virtual_network_peering" "spoke_to_hub" {
  name                      = "spoke-to-hub"
  resource_group_name       = data.azurerm_resource_group.lab.name
  virtual_network_name      = azurerm_virtual_network.spoke.name
  remote_virtual_network_id = azurerm_virtual_network.hub.id
  allow_forwarded_traffic   = true
  use_remote_gateways       = var.enable_vpn
  depends_on                = [azurerm_virtual_network_peering.hub_to_spoke]
}

resource "azurerm_private_dns_resolver" "lab" {
  name                = "${var.prefix}-dns"
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = local.location
  virtual_network_id  = azurerm_virtual_network.hub.id
  tags                = local.tags
}
resource "azurerm_private_dns_resolver_inbound_endpoint" "lab" {
  name                    = "inbound"
  private_dns_resolver_id = azurerm_private_dns_resolver.lab.id
  location                = local.location
  ip_configurations {
    private_ip_allocation_method = "Dynamic"
    subnet_id                    = azurerm_subnet.resolver.id
  }
  tags = local.tags
}

resource "azurerm_mssql_server" "lab" {
  name                          = coalesce(var.sql_server_name, "${var.prefix}-sql")
  resource_group_name           = data.azurerm_resource_group.lab.name
  location                      = coalesce(var.sql_location, local.location)
  version                       = "12.0"
  minimum_tls_version           = "1.2"
  public_network_access_enabled = false
  connection_policy             = "Proxy"
  azuread_administrator {
    login_username              = var.sql_admin_name
    object_id                   = var.sql_admin_object_id
    tenant_id                   = data.azurerm_client_config.current.tenant_id
    azuread_authentication_only = true
  }
  tags = local.tags
}
resource "azurerm_mssql_database" "lab" {
  name                 = "OmsLab"
  server_id            = azurerm_mssql_server.lab.id
  sku_name             = "S0"
  max_size_gb          = 10
  storage_account_type = "Local"
  short_term_retention_policy {
    retention_days = 7
  }
  tags = local.tags
}

resource "azurerm_key_vault" "lab" {
  name                          = "${var.prefix}-kv"
  resource_group_name           = data.azurerm_resource_group.lab.name
  location                      = local.location
  tenant_id                     = data.azurerm_client_config.current.tenant_id
  sku_name                      = "standard"
  rbac_authorization_enabled    = true
  public_network_access_enabled = false
  purge_protection_enabled      = true
  soft_delete_retention_days    = 7
  network_acls {
    bypass         = "None"
    default_action = "Deny"
  }
  tags = local.tags
}
resource "azurerm_role_assignment" "vault_operator" {
  scope                = azurerm_key_vault.lab.id
  role_definition_name = "Key Vault Secrets Officer"
  principal_id         = var.operator_object_id
}

locals {
  endpoints = {
    sql = {
      zone        = "privatelink.database.windows.net"
      resource_id = azurerm_mssql_server.lab.id
      subresource = "sqlServer"
    }
    vault = {
      zone        = "privatelink.vaultcore.azure.net"
      resource_id = azurerm_key_vault.lab.id
      subresource = "vault"
    }
  }
}
resource "azurerm_private_dns_zone" "lab" {
  for_each            = local.endpoints
  name                = each.value.zone
  resource_group_name = data.azurerm_resource_group.lab.name
  tags                = local.tags
}
resource "azurerm_private_dns_zone_virtual_network_link" "hub" {
  for_each              = local.endpoints
  name                  = "hub"
  resource_group_name   = data.azurerm_resource_group.lab.name
  private_dns_zone_name = azurerm_private_dns_zone.lab[each.key].name
  virtual_network_id    = azurerm_virtual_network.hub.id
}
resource "azurerm_private_dns_zone_virtual_network_link" "spoke" {
  for_each              = local.endpoints
  name                  = "spoke"
  resource_group_name   = data.azurerm_resource_group.lab.name
  private_dns_zone_name = azurerm_private_dns_zone.lab[each.key].name
  virtual_network_id    = azurerm_virtual_network.spoke.id
}
resource "azurerm_private_endpoint" "lab" {
  for_each            = local.endpoints
  name                = "${var.prefix}-${each.key}-pe"
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = local.location
  subnet_id           = azurerm_subnet.endpoints.id
  private_service_connection {
    name                           = each.key
    private_connection_resource_id = each.value.resource_id
    subresource_names              = [each.value.subresource]
    is_manual_connection           = false
  }
  private_dns_zone_group {
    name                 = "default"
    private_dns_zone_ids = [azurerm_private_dns_zone.lab[each.key].id]
  }
  tags = local.tags
}
