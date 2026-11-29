# A host-to-Azure P2S tunnel is deliberately used for the Workstation lab.
# It is not evidence of a site-to-site VPN or enterprise hybrid AD integration.
resource "azurerm_subnet" "gateway" {
  count                = var.enable_vpn ? 1 : 0
  name                 = "GatewaySubnet"
  resource_group_name  = data.azurerm_resource_group.lab.name
  virtual_network_name = azurerm_virtual_network.hub.name
  address_prefixes     = [cidrsubnet(var.hub_cidr, 11, 0)]
}
resource "azurerm_public_ip" "gateway" {
  count               = var.enable_vpn ? 1 : 0
  name                = "${var.prefix}-vpn-pip"
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = local.location
  allocation_method   = "Static"
  sku                 = "Standard"
  zones               = ["1", "2", "3"]
  tags                = local.tags
}
resource "azurerm_virtual_network_gateway" "lab" {
  count               = var.enable_vpn ? 1 : 0
  name                = "${var.prefix}-vpn"
  resource_group_name = data.azurerm_resource_group.lab.name
  location            = local.location
  type                = "Vpn"
  vpn_type            = "RouteBased"
  sku                 = "VpnGw1AZ"
  active_active       = false
  bgp_enabled         = false
  ip_configuration {
    name                          = "gateway"
    public_ip_address_id          = azurerm_public_ip.gateway[0].id
    private_ip_address_allocation = "Dynamic"
    subnet_id                     = azurerm_subnet.gateway[0].id
  }
  vpn_client_configuration {
    address_space        = [var.vpn_client_cidr]
    vpn_client_protocols = ["IkeV2", "OpenVPN"]
    vpn_auth_types       = ["Certificate"]
    root_certificate {
      name             = "vmware-lab-root"
      public_cert_data = trimspace(var.vpn_root_certificate)
    }
  }
  tags = local.tags
}
