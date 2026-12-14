terraform {
  required_version = ">= 1.12"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.40"
    }
    azapi = {
      source  = "Azure/azapi"
      version = "~> 2.4"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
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

variable "location" {
  type = string
}

variable "pe_subnet_id" {
  type = string
}

variable "agent_subnet_id" {
  description = "Subnet delegated to Microsoft.App/environments for Agent Service VNet injection."
  type        = string
}

variable "private_dns_zone_ids" {
  description = "Map with keys ai_services, openai, cognitiveservices."
  type        = map(string)
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "cmk_key_versionless_id" {
  type = string
}

variable "cmk_identity_id" {
  type = string
}

variable "cmk_identity_client_id" {
  type = string
}

variable "storage_account_id" {
  type = string
}

variable "storage_blob_endpoint" {
  type = string
}

variable "cosmos_account_id" {
  type = string
}

variable "cosmos_account_name" {
  type = string
}

variable "cosmos_endpoint" {
  type = string
}

variable "search_service_id" {
  type = string
}

variable "search_service_name" {
  type = string
}

variable "foundry_api_version" {
  description = "API version used for the AzAPI Foundry resources."
  type        = string
  default     = "2026-09-01"
}

variable "enable_live_models" {
  description = "Deploy the model; disable for cheap smoke tests."
  type        = bool
  default     = true
}

variable "model_name" {
  type    = string
  default = "gpt-5-mini"
}

variable "model_version" {
  type    = string
  default = "2025-08-07"
}

variable "model_sku_name" {
  type    = string
  default = "DataZoneStandard"

  validation {
    condition     = contains(["DataZoneStandard", "DataZoneProvisionedManaged", "DataZoneBatch", "Standard", "ProvisionedManaged"], var.model_sku_name)
    error_message = "Global* deployment SKUs are forbidden; use a DataZone or regional SKU."
  }
}

variable "model_capacity" {
  description = "Capacity in thousands of tokens per minute."
  type        = number
  default     = 10
}

variable "agent_consumers" {
  description = "Map of label => principal id that may invoke agents."
  type        = map(string)
  default     = {}
}

variable "agent_consumer_role_name" {
  type    = string
  default = "Foundry Agent Consumer"
}

variable "tags" {
  type    = map(string)
  default = {}
}

resource "random_string" "suffix" {
  length  = 4
  special = false
  upper   = false
}

locals {
  account_name     = "ais-${var.name_prefix}-${random_string.suffix.result}"
  search_endpoint  = "https://${var.search_service_name}.search.windows.net"
  connection_names = { storage = "conn-storage", cosmos = "conn-cosmos", search = "conn-search" }
}

resource "azurerm_cognitive_account" "this" {
  name                          = local.account_name
  resource_group_name           = var.resource_group_name
  location                      = var.location
  kind                          = "AIServices"
  sku_name                      = "S0"
  custom_subdomain_name         = local.account_name
  local_auth_enabled            = false
  public_network_access_enabled = false
  project_management_enabled    = true
  tags                          = var.tags

  identity {
    type         = "SystemAssigned, UserAssigned"
    identity_ids = [var.cmk_identity_id]
  }

  customer_managed_key {
    key_vault_key_id   = var.cmk_key_versionless_id
    identity_client_id = var.cmk_identity_client_id
  }

  network_acls {
    default_action = "Deny"
  }

  network_injection {
    scenario  = "agent"
    subnet_id = var.agent_subnet_id
  }
}

module "pe_account" {
  source = "../private-endpoint"

  name                = "ais-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  subnet_id           = var.pe_subnet_id
  target_resource_id  = azurerm_cognitive_account.this.id
  subresource_name    = "account"
  private_dns_zone_ids = [
    var.private_dns_zone_ids["ai_services"],
    var.private_dns_zone_ids["openai"],
    var.private_dns_zone_ids["cognitiveservices"],
  ]
  tags = var.tags
}

resource "azurerm_cognitive_deployment" "model" {
  count = var.enable_live_models ? 1 : 0

  name                 = var.model_name
  cognitive_account_id = azurerm_cognitive_account.this.id

  model {
    format  = "OpenAI"
    name    = var.model_name
    version = var.model_version
  }

  sku {
    name     = var.model_sku_name
    capacity = var.model_capacity
  }
}

resource "azurerm_monitor_diagnostic_setting" "account" {
  name                       = "diag-foundry"
  target_resource_id         = azurerm_cognitive_account.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category_group = "allLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

# --- Foundry project and BYO connections (AzAPI: day-zero API coverage) ---
resource "azapi_resource" "project" {
  type                      = "Microsoft.CognitiveServices/accounts/projects@${var.foundry_api_version}"
  name                      = "proj-${var.name_prefix}"
  parent_id                 = azurerm_cognitive_account.this.id
  location                  = var.location
  schema_validation_enabled = false

  identity {
    type = "SystemAssigned"
  }

  body = {
    properties = {
      displayName = "Sovereign AI Project"
      description = "Standard agent setup with BYO storage, Cosmos DB and AI Search"
    }
  }

  depends_on = [module.pe_account]
}

resource "azapi_resource" "conn_storage" {
  type                      = "Microsoft.CognitiveServices/accounts/projects/connections@${var.foundry_api_version}"
  name                      = local.connection_names.storage
  parent_id                 = azapi_resource.project.id
  schema_validation_enabled = false

  body = {
    properties = {
      category = "AzureStorageAccount"
      target   = var.storage_blob_endpoint
      authType = "AAD"
      metadata = {
        ApiType    = "Azure"
        ResourceId = var.storage_account_id
        location   = var.location
      }
    }
  }
}

resource "azapi_resource" "conn_cosmos" {
  type                      = "Microsoft.CognitiveServices/accounts/projects/connections@${var.foundry_api_version}"
  name                      = local.connection_names.cosmos
  parent_id                 = azapi_resource.project.id
  schema_validation_enabled = false

  body = {
    properties = {
      category = "CosmosDB"
      target   = var.cosmos_endpoint
      authType = "AAD"
      metadata = {
        ApiType    = "Azure"
        ResourceId = var.cosmos_account_id
        location   = var.location
      }
    }
  }
}

resource "azapi_resource" "conn_search" {
  type                      = "Microsoft.CognitiveServices/accounts/projects/connections@${var.foundry_api_version}"
  name                      = local.connection_names.search
  parent_id                 = azapi_resource.project.id
  schema_validation_enabled = false

  body = {
    properties = {
      category = "CognitiveSearch"
      target   = local.search_endpoint
      authType = "AAD"
      metadata = {
        ApiType    = "Azure"
        ResourceId = var.search_service_id
        location   = var.location
      }
    }
  }
}

# --- Least-privilege RBAC for the project identity (must exist before the capability host) ---
locals {
  project_principal_id = azapi_resource.project.identity[0].principal_id

  project_roles = {
    storage_blob   = { scope = var.storage_account_id, role = "Storage Blob Data Contributor" }
    cosmos_op      = { scope = var.cosmos_account_id, role = "Cosmos DB Operator" }
    search_index   = { scope = var.search_service_id, role = "Search Index Data Contributor" }
    search_service = { scope = var.search_service_id, role = "Search Service Contributor" }
  }
}

resource "azurerm_role_assignment" "project" {
  for_each = local.project_roles

  scope                = each.value.scope
  role_definition_name = each.value.role
  principal_id         = local.project_principal_id
}

# Built-in Cosmos DB data contributor role (data plane), granted at account scope.
resource "azurerm_cosmosdb_sql_role_assignment" "project" {
  resource_group_name = var.resource_group_name
  account_name        = var.cosmos_account_name
  role_definition_id  = "${var.cosmos_account_id}/sqlRoleDefinitions/00000000-0000-0000-0000-000000000002"
  principal_id        = local.project_principal_id
  scope               = var.cosmos_account_id
}

resource "azurerm_role_assignment" "agent_consumers" {
  for_each = var.agent_consumers

  scope                = azapi_resource.project.id
  role_definition_name = var.agent_consumer_role_name
  principal_id         = each.value
}

# --- Capability hosts (Standard setup with VNet injection) ---
resource "azapi_resource" "account_capability_host" {
  type                      = "Microsoft.CognitiveServices/accounts/capabilityHosts@${var.foundry_api_version}"
  name                      = "caphost-${var.name_prefix}"
  parent_id                 = azurerm_cognitive_account.this.id
  schema_validation_enabled = false

  body = {
    properties = {
      capabilityHostKind             = "Agents"
      customerSubnet                 = var.agent_subnet_id
      enablePublicHostingEnvironment = false
    }
  }

  depends_on = [azurerm_cognitive_deployment.model]
}

resource "azapi_resource" "project_capability_host" {
  type                      = "Microsoft.CognitiveServices/accounts/projects/capabilityHosts@${var.foundry_api_version}"
  name                      = "caphost-proj-${var.name_prefix}"
  parent_id                 = azapi_resource.project.id
  schema_validation_enabled = false

  body = {
    properties = {
      capabilityHostKind       = "Agents"
      vectorStoreConnections   = [local.connection_names.search]
      storageConnections       = [local.connection_names.storage]
      threadStorageConnections = [local.connection_names.cosmos]
    }
  }

  depends_on = [
    azapi_resource.account_capability_host,
    azapi_resource.conn_storage,
    azapi_resource.conn_cosmos,
    azapi_resource.conn_search,
    azurerm_role_assignment.project,
    azurerm_cosmosdb_sql_role_assignment.project,
  ]
}

output "account_id" {
  value = azurerm_cognitive_account.this.id
}

output "account_name" {
  value = azurerm_cognitive_account.this.name
}

output "openai_endpoint" {
  value = "https://${local.account_name}.openai.azure.com/"
}

output "project_id" {
  value = azapi_resource.project.id
}

output "project_principal_id" {
  value = local.project_principal_id
}
