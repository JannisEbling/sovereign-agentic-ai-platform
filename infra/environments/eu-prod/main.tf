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
    time = {
      source  = "hashicorp/time"
      version = "~> 0.12"
    }
  }
}

provider "azurerm" {
  subscription_id     = var.subscription_id
  storage_use_azuread = true

  features {
    key_vault {
      purge_soft_delete_on_destroy = false
    }
    resource_group {
      prevent_deletion_if_contains_resources = false
    }
  }
}

provider "azapi" {}

data "azurerm_client_config" "current" {}

locals {
  allowed_locations = ["germanywestcentral", "swedencentral", "westeurope"]
  name_prefix       = "${var.workload}-${var.environment}"
  tags = merge(var.tags, {
    workload    = var.workload
    environment = var.environment
    managed_by  = "terraform"
  })
}

resource "azurerm_resource_group" "this" {
  name     = "rg-${local.name_prefix}"
  location = var.location
  tags     = local.tags

  # Layer 1b: independent of the variable validation, guards against future callers/refactors.
  lifecycle {
    precondition {
      condition     = contains(local.allowed_locations, var.location)
      error_message = "Resources must be deployed to an EU location: ${join(", ", local.allowed_locations)}."
    }
    precondition {
      condition     = !startswith(var.model_sku_name, "Global")
      error_message = "Global model deployment SKUs route data outside the EU boundary."
    }
  }
}

module "networking" {
  source = "../../modules/networking"

  name_prefix         = local.name_prefix
  resource_group_name = azurerm_resource_group.this.name
  location            = var.location
  tags                = local.tags
}

module "security_governance" {
  source = "../../modules/security-governance"

  name_prefix                  = local.name_prefix
  resource_group_name          = azurerm_resource_group.this.name
  resource_group_id            = azurerm_resource_group.this.id
  location                     = var.location
  tenant_id                    = data.azurerm_client_config.current.tenant_id
  deployer_object_id           = data.azurerm_client_config.current.object_id
  allowed_locations            = local.allowed_locations
  pe_subnet_id                 = module.networking.subnet_ids["pe"]
  private_dns_zone_id_keyvault = module.networking.private_dns_zone_ids["keyvault"]
  policy_enforcement_mode      = var.policy_enforcement_mode
  tags                         = local.tags
}

module "data_foundation" {
  source = "../../modules/data-foundation"

  name_prefix                = local.name_prefix
  resource_group_name        = azurerm_resource_group.this.name
  location                   = var.location
  pe_subnet_id               = module.networking.subnet_ids["pe"]
  log_analytics_workspace_id = module.security_governance.log_analytics_workspace_id
  tags                       = local.tags

  private_dns_zone_ids = {
    blob   = module.networking.private_dns_zone_ids["blob"]
    cosmos = module.networking.private_dns_zone_ids["cosmos"]
    search = module.networking.private_dns_zone_ids["search"]
  }
}

module "foundry_core" {
  source = "../../modules/foundry-core"

  name_prefix                = local.name_prefix
  resource_group_name        = azurerm_resource_group.this.name
  location                   = var.location
  pe_subnet_id               = module.networking.subnet_ids["pe"]
  agent_subnet_id            = module.networking.subnet_ids["agent"]
  log_analytics_workspace_id = module.security_governance.log_analytics_workspace_id
  cmk_key_versionless_id     = module.security_governance.cmk_key_versionless_id
  cmk_identity_id            = module.security_governance.cmk_identity_id
  cmk_identity_client_id     = module.security_governance.cmk_identity_client_id
  storage_account_id         = module.data_foundation.storage_account_id
  storage_blob_endpoint      = module.data_foundation.storage_blob_endpoint
  cosmos_account_id          = module.data_foundation.cosmos_account_id
  cosmos_account_name        = module.data_foundation.cosmos_account_name
  cosmos_endpoint            = module.data_foundation.cosmos_endpoint
  search_service_id          = module.data_foundation.search_service_id
  search_service_name        = module.data_foundation.search_service_name
  enable_live_models         = var.enable_live_models
  model_name                 = var.model_name
  model_sku_name             = var.model_sku_name
  agent_consumers            = var.agent_consumers
  tags                       = local.tags

  private_dns_zone_ids = {
    ai_services       = module.networking.private_dns_zone_ids["ai_services"]
    openai            = module.networking.private_dns_zone_ids["openai"]
    cognitiveservices = module.networking.private_dns_zone_ids["cognitiveservices"]
  }
}

module "ai_gateway" {
  source = "../../modules/ai-gateway"
  count  = var.enable_apim_gateway ? 1 : 0

  name_prefix                              = local.name_prefix
  resource_group_name                      = azurerm_resource_group.this.name
  location                                 = var.location
  sku_name                                 = var.apim_sku_name
  publisher_email                          = var.apim_publisher_email
  apim_subnet_id                           = module.networking.subnet_ids["apim"]
  public_network_access_enabled            = var.apim_public_network_access_enabled
  pe_subnet_id                             = module.networking.subnet_ids["pe"]
  private_dns_zone_id_apim                 = module.networking.private_dns_zone_ids["apim"]
  foundry_account_id                       = module.foundry_core.account_id
  foundry_openai_endpoint                  = module.foundry_core.openai_endpoint
  application_insights_id                  = module.security_governance.application_insights_id
  application_insights_instrumentation_key = module.security_governance.application_insights_instrumentation_key
  tokens_per_minute                        = var.tokens_per_minute
  departments                              = var.departments
  tags                                     = local.tags
}
