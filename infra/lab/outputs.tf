output "sql_server_fqdn" {
  value = azurerm_mssql_server.lab.fully_qualified_domain_name
}
output "sql_server_name" {
  value = azurerm_mssql_server.lab.name
}
output "sql_region" {
  value = azurerm_mssql_server.lab.location
}
output "database_name" {
  value = azurerm_mssql_database.lab.name
}
output "key_vault_name" {
  value = azurerm_key_vault.lab.name
}
output "dns_resolver_ip" {
  value = azurerm_private_dns_resolver_inbound_endpoint.lab.ip_configurations[0].private_ip_address
}
output "vpn_gateway_name" {
  value = try(azurerm_virtual_network_gateway.lab[0].name, null)
}
output "resource_group_name" {
  value = data.azurerm_resource_group.lab.name
}
output "private_endpoint_ips" {
  value = { for name, endpoint in azurerm_private_endpoint.lab : name => endpoint.private_service_connection[0].private_ip_address }
}
