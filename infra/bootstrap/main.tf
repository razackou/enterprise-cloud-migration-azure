terraform {
  required_version = ">= 1.9, < 2.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.81.0"
    }
  }
}

# Bootstrap runs as the human operator, initially with local state.
# Migrate its state to a separate backend key after the account is available.
provider "azurerm" {
  subscription_id                 = var.subscription_id
  storage_use_azuread             = true
  resource_provider_registrations = "none"
  features {}
}
data "azurerm_client_config" "current" {}

variable "subscription_id" { type = string }
variable "location" {
  type    = string
  default = "canadacentral"
}
variable "prefix" {
  type = string
  validation {
    condition     = can(regex("^[a-z][a-z0-9]{5,14}$", var.prefix))
    error_message = "Use 6-15 lowercase alphanumeric characters starting with a letter."
  }
}
variable "owner" { type = string }
variable "operator_public_ipv4" {
  type        = string
  description = "Public IPv4 egress of the operator and private self-hosted runner (single IP, no CIDR)."
  validation {
    condition     = can(cidrnetmask("${var.operator_public_ipv4}/32"))
    error_message = "Supply a single IPv4 address."
  }
}
variable "github_repository" {
  type    = string
  default = "razackou/enterprise-cloud-migration-azure"
}

locals {
  tags = {
    Application = "EnterpriseCloudMigration"
    Environment = "Lab"
    Owner       = var.owner
    ManagedBy   = "Terraform"
    CostCenter  = "Portfolio"
  }
}
resource "azurerm_resource_group" "state" {
  name     = "rg-${var.prefix}-state"
  location = var.location
  tags     = local.tags
}
resource "azurerm_resource_group" "lab" {
  name     = "rg-${var.prefix}-lab"
  location = var.location
  tags     = local.tags
}
resource "azurerm_storage_account" "state" {
  name                            = "${var.prefix}state"
  resource_group_name             = azurerm_resource_group.state.name
  location                        = var.location
  account_tier                    = "Standard"
  account_replication_type        = "LRS"
  min_tls_version                 = "TLS1_2"
  shared_access_key_enabled       = false
  default_to_oauth_authentication = true
  allow_nested_items_to_be_public = false
  local_user_enabled              = false
  network_rules {
    default_action = "Deny"
    bypass         = ["None"]
    ip_rules       = [var.operator_public_ipv4]
  }
  blob_properties {
    versioning_enabled = true
    delete_retention_policy { days = 7 }
    container_delete_retention_policy { days = 7 }
  }
  tags       = local.tags
  depends_on = [azurerm_role_assignment.operator_state]
}
resource "azurerm_role_assignment" "operator_state" {
  scope                = azurerm_resource_group.state.id
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = data.azurerm_client_config.current.object_id
}
resource "azurerm_storage_container" "state" {
  name                  = "tfstate"
  storage_account_id    = azurerm_storage_account.state.id
  container_access_type = "private"
  depends_on            = [azurerm_role_assignment.operator_state]
}
resource "azurerm_user_assigned_identity" "github" {
  name                = "${var.prefix}-github"
  resource_group_name = azurerm_resource_group.state.name
  location            = var.location
  tags                = local.tags
}
resource "azurerm_federated_identity_credential" "github" {
  name                      = "github-lab-environment"
  user_assigned_identity_id = azurerm_user_assigned_identity.github.id
  audience                  = ["api://AzureADTokenExchange"]
  issuer                    = "https://token.actions.githubusercontent.com"
  subject                   = "repo:${var.github_repository}:environment:lab"
}
resource "azurerm_role_assignment" "github_resources" {
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Contributor"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}
resource "azurerm_role_assignment" "github_rbac" {
  scope                = azurerm_resource_group.lab.id
  role_definition_name = "Role Based Access Control Administrator"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}
resource "azurerm_role_assignment" "github_state" {
  scope                = "${azurerm_storage_account.state.id}/blobServices/default/containers/${azurerm_storage_container.state.name}"
  role_definition_name = "Storage Blob Data Contributor"
  principal_id         = azurerm_user_assigned_identity.github.principal_id
}

output "lab_resource_group" { value = azurerm_resource_group.lab.name }
output "state_resource_group" { value = azurerm_resource_group.state.name }
output "state_storage_account" { value = azurerm_storage_account.state.name }
output "github_client_id" { value = azurerm_user_assigned_identity.github.client_id }
output "tenant_id" { value = data.azurerm_client_config.current.tenant_id }
output "operator_object_id" { value = data.azurerm_client_config.current.object_id }
