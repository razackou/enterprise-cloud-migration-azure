variable "subscription_id" {
  type        = string
  description = "Azure subscription selected explicitly for the lab."
}
variable "resource_group_name" {
  type        = string
  description = "Existing lab resource group, created by the bootstrap root."
}
variable "prefix" {
  type        = string
  description = "Globally distinctive lowercase prefix for SQL and Key Vault names."
  validation {
    condition     = can(regex("^[a-z][a-z0-9]{5,14}$", var.prefix))
    error_message = "Use 6-15 lowercase alphanumeric characters, beginning with a letter."
  }
}
variable "sql_admin_name" {
  type        = string
  description = "Display name of the Entra SQL administrator user or group."
}
variable "sql_location" {
  type        = string
  default     = null
  description = "Optional SQL region override when the subscription restricts server creation in the network region. This is not a DR replica."
}
variable "sql_server_name" {
  type        = string
  default     = null
  description = "Optional globally unique server name, including for a regional retry after Azure reserves a failed name."
}
variable "sql_admin_object_id" {
  type        = string
  description = "Object ID of the Entra SQL administrator; not an application client ID."
}
variable "operator_object_id" {
  type        = string
  description = "Human operator's Entra object ID, granted Key Vault Secrets Officer at this vault only."
}
variable "owner" {
  type        = string
  description = "Resource ownership tag."
}
variable "hub_cidr" {
  type    = string
  default = "10.60.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.hub_cidr)) && can(regex("/16$", var.hub_cidr))
    error_message = "The lab subnet layout requires an IPv4 /16 hub."
  }
}
variable "spoke_cidr" {
  type    = string
  default = "10.61.0.0/16"
  validation {
    condition     = can(cidrnetmask(var.spoke_cidr)) && can(regex("/16$", var.spoke_cidr)) && var.spoke_cidr != var.hub_cidr
    error_message = "Use a different IPv4 /16 for the spoke."
  }
}
variable "enable_vpn" {
  type        = bool
  default     = false
  description = "Enable certificate-authenticated P2S connectivity for the VMware guest after its certificate and address inventory are prepared."
}
variable "vpn_client_cidr" {
  type    = string
  default = "172.29.240.0/24"
  validation {
    condition     = can(cidrnetmask(var.vpn_client_cidr))
    error_message = "Supply a non-overlapping IPv4 client pool."
  }
}
variable "vpn_root_certificate" {
  type        = string
  default     = ""
  description = "Base64 DER public root certificate only. Never supply a private key or PFX."
  validation {
    condition     = !var.enable_vpn || length(trimspace(var.vpn_root_certificate)) > 100
    error_message = "Enabling VPN requires the public root certificate."
  }
}
