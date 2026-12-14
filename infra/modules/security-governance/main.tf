terraform {
  required_version = ">= 1.12"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.40"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}

variable "name_prefix" {
  description = "Short prefix such as sovai-prod."
  type        = string
}

variable "resource_group_name" {
  type = string
}

variable "resource_group_id" {
  description = "Scope for the Azure Policy assignments."
  type        = string
}

variable "location" {
  type = string
}

variable "tenant_id" {
  type = string
}

variable "deployer_object_id" {
  description = "Principal that creates the CMK key (granted Key Vault Crypto Officer)."
  type        = string
}

variable "allowed_locations" {
  type = list(string)
}

variable "pe_subnet_id" {
  type = string
}

variable "private_dns_zone_id_keyvault" {
  type = string
}

variable "soft_delete_retention_days" {
  type    = number
  default = 90

  validation {
    condition     = var.soft_delete_retention_days >= 7 && var.soft_delete_retention_days <= 90
    error_message = "soft_delete_retention_days must be between 7 and 90."
  }
}

variable "log_retention_days" {
  type    = number
  default = 90
}

variable "policy_enforcement_mode" {
  description = "Default (enforced) or DoNotEnforce."
  type        = string
  default     = "Default"

  validation {
    condition     = contains(["Default", "DoNotEnforce"], var.policy_enforcement_mode)
    error_message = "policy_enforcement_mode must be Default or DoNotEnforce."
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

# Short suffix avoids name collisions with purge-protected vaults after destroy.
resource "random_string" "suffix" {
  length  = 4
  special = false
  upper   = false
}

resource "azurerm_log_analytics_workspace" "this" {
  name                = "log-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  sku                 = "PerGB2018"
  retention_in_days   = var.log_retention_days
  tags                = var.tags
}

# Key-based ingestion stays enabled because the APIM logger authenticates with the instrumentation key.
resource "azurerm_application_insights" "this" {
  name                = "appi-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  workspace_id        = azurerm_log_analytics_workspace.this.id
  application_type    = "web"
  tags                = var.tags
}

resource "azurerm_user_assigned_identity" "cmk" {
  name                = "id-cmk-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

resource "azurerm_key_vault" "this" {
  name                          = "kv-${var.name_prefix}-${random_string.suffix.result}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  tenant_id                     = var.tenant_id
  sku_name                      = "premium"
  rbac_authorization_enabled    = true
  purge_protection_enabled      = true
  soft_delete_retention_days    = var.soft_delete_retention_days
  public_network_access_enabled = false
  tags                          = var.tags

  network_acls {
    default_action = "Deny"
    bypass         = "AzureServices"
  }
}

resource "azurerm_role_assignment" "deployer_crypto_officer" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Crypto Officer"
  principal_id         = var.deployer_object_id
}

resource "azurerm_role_assignment" "cmk_identity_encryption_user" {
  scope                = azurerm_key_vault.this.id
  role_definition_name = "Key Vault Crypto Service Encryption User"
  principal_id         = azurerm_user_assigned_identity.cmk.principal_id
}

resource "time_sleep" "rbac_propagation" {
  create_duration = "60s"

  depends_on = [
    azurerm_role_assignment.deployer_crypto_officer,
    azurerm_role_assignment.cmk_identity_encryption_user,
  ]
}

resource "azurerm_key_vault_key" "cmk" {
  name         = "cmk-foundry"
  key_vault_id = azurerm_key_vault.this.id
  key_type     = "RSA"
  key_size     = 3072
  key_opts     = ["wrapKey", "unwrapKey"]

  rotation_policy {
    automatic {
      time_before_expiry = "P30D"
    }
    expire_after         = "P1Y"
    notify_before_expiry = "P60D"
  }

  depends_on = [
    time_sleep.rbac_propagation,
    module.pe_keyvault,
  ]
}

module "pe_keyvault" {
  source = "../private-endpoint"

  name                 = "kv-${var.name_prefix}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  subnet_id            = var.pe_subnet_id
  target_resource_id   = azurerm_key_vault.this.id
  subresource_name     = "vault"
  private_dns_zone_ids = [var.private_dns_zone_id_keyvault]
  tags                 = var.tags
}

output "log_analytics_workspace_id" {
  value = azurerm_log_analytics_workspace.this.id
}

output "application_insights_id" {
  value = azurerm_application_insights.this.id
}

output "application_insights_instrumentation_key" {
  value     = azurerm_application_insights.this.instrumentation_key
  sensitive = true
}

output "key_vault_id" {
  value = azurerm_key_vault.this.id
}

output "cmk_key_versionless_id" {
  value      = azurerm_key_vault_key.cmk.versionless_id
  depends_on = [time_sleep.rbac_propagation]
}

output "cmk_identity_id" {
  value      = azurerm_user_assigned_identity.cmk.id
  depends_on = [time_sleep.rbac_propagation]
}

output "cmk_identity_client_id" {
  value = azurerm_user_assigned_identity.cmk.client_id
}
