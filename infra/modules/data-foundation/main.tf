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

variable "private_dns_zone_ids" {
  description = "Map with keys blob, cosmos, search."
  type        = map(string)
}

variable "log_analytics_workspace_id" {
  type = string
}

variable "cosmos_total_throughput_limit" {
  description = "Account-wide RU/s cap; the Agent Service needs at least 3000 RU/s for its three containers."
  type        = number
  default     = 6000

  validation {
    condition     = var.cosmos_total_throughput_limit >= 3000
    error_message = "cosmos_total_throughput_limit must be >= 3000 RU/s for the Foundry Agent Service."
  }
}

variable "search_sku" {
  type    = string
  default = "basic"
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
  compact_prefix = replace(var.name_prefix, "-", "")
}

# --- Storage (BYO files) ---
resource "azurerm_storage_account" "this" {
  name                              = substr("st${local.compact_prefix}${random_string.suffix.result}", 0, 24)
  resource_group_name               = var.resource_group_name
  location                          = var.location
  account_tier                      = "Standard"
  account_replication_type          = "ZRS"
  account_kind                      = "StorageV2"
  min_tls_version                   = "TLS1_2"
  https_traffic_only_enabled        = true
  public_network_access_enabled     = false
  shared_access_key_enabled         = false
  default_to_oauth_authentication   = true
  allow_nested_items_to_be_public   = false
  infrastructure_encryption_enabled = true
  tags                              = var.tags

  network_rules {
    default_action = "Deny"
    bypass         = ["AzureServices"]
  }
}

module "pe_storage" {
  source = "../private-endpoint"

  name                 = "st-${var.name_prefix}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  subnet_id            = var.pe_subnet_id
  target_resource_id   = azurerm_storage_account.this.id
  subresource_name     = "blob"
  private_dns_zone_ids = [var.private_dns_zone_ids["blob"]]
  tags                 = var.tags
}

# --- Cosmos DB (BYO thread / run state) ---
resource "azurerm_cosmosdb_account" "this" {
  name                          = "cosmos-${var.name_prefix}-${random_string.suffix.result}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  offer_type                    = "Standard"
  kind                          = "GlobalDocumentDB"
  public_network_access_enabled = false
  local_authentication_disabled = true
  tags                          = var.tags

  capacity {
    total_throughput_limit = var.cosmos_total_throughput_limit
  }

  consistency_policy {
    consistency_level = "Session"
  }

  geo_location {
    location          = var.location
    failover_priority = 0
  }
}

module "pe_cosmos" {
  source = "../private-endpoint"

  name                 = "cosmos-${var.name_prefix}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  subnet_id            = var.pe_subnet_id
  target_resource_id   = azurerm_cosmosdb_account.this.id
  subresource_name     = "Sql"
  private_dns_zone_ids = [var.private_dns_zone_ids["cosmos"]]
  tags                 = var.tags
}

# --- Azure AI Search (BYO vector store) ---
resource "azurerm_search_service" "this" {
  name                          = "srch-${var.name_prefix}-${random_string.suffix.result}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  sku                           = var.search_sku
  semantic_search_sku           = "standard"
  local_authentication_enabled  = false
  public_network_access_enabled = false
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }
}

module "pe_search" {
  source = "../private-endpoint"

  name                 = "srch-${var.name_prefix}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  subnet_id            = var.pe_subnet_id
  target_resource_id   = azurerm_search_service.this.id
  subresource_name     = "searchService"
  private_dns_zone_ids = [var.private_dns_zone_ids["search"]]
  tags                 = var.tags
}

resource "azurerm_monitor_diagnostic_setting" "search" {
  name                       = "diag-search"
  target_resource_id         = azurerm_search_service.this.id
  log_analytics_workspace_id = var.log_analytics_workspace_id

  enabled_log {
    category = "OperationLogs"
  }

  enabled_metric {
    category = "AllMetrics"
  }
}

output "storage_account_id" {
  value = azurerm_storage_account.this.id
}

output "storage_account_name" {
  value = azurerm_storage_account.this.name
}

output "storage_blob_endpoint" {
  value = azurerm_storage_account.this.primary_blob_endpoint
}

output "cosmos_account_id" {
  value = azurerm_cosmosdb_account.this.id
}

output "cosmos_account_name" {
  value = azurerm_cosmosdb_account.this.name
}

output "cosmos_endpoint" {
  value = azurerm_cosmosdb_account.this.endpoint
}

output "search_service_id" {
  value = azurerm_search_service.this.id
}

output "search_service_name" {
  value = azurerm_search_service.this.name
}
