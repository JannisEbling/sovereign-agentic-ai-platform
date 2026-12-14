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
  type = string
}

variable "resource_group_name" {
  type = string
}

variable "location" {
  type = string
}

variable "sku_name" {
  description = "APIM v2 SKU with VNet integration and Private Endpoint support (Basic v2 supports neither)."
  type        = string
  default     = "StandardV2_1"

  validation {
    condition     = can(regex("^(StandardV2|PremiumV2)_[0-9]+$", var.sku_name))
    error_message = "sku_name must be StandardV2_N or PremiumV2_N (VNet integration and Private Endpoints are not available on BasicV2)."
  }
}

variable "publisher_name" {
  type    = string
  default = "Sovereign AI Platform Team"
}

variable "publisher_email" {
  type = string
}

variable "apim_subnet_id" {
  description = "Subnet delegated to Microsoft.Web/serverFarms (outbound VNet integration)."
  type        = string
}

variable "pe_subnet_id" {
  type = string
}

variable "private_dns_zone_id_apim" {
  type = string
}

variable "enable_private_endpoint" {
  type    = bool
  default = true
}

variable "public_network_access_enabled" {
  description = "Azure only accepts Disabled once a private endpoint connection exists; flip to false after the first apply."
  type        = bool
  default     = true
}

variable "foundry_account_id" {
  type = string
}

variable "foundry_openai_endpoint" {
  description = "Endpoint such as https://<name>.openai.azure.com/."
  type        = string
}

variable "application_insights_id" {
  type = string
}

variable "application_insights_instrumentation_key" {
  type      = string
  sensitive = true
}

variable "tokens_per_minute" {
  description = "llm-token-limit per subscription key."
  type        = number
  default     = 20000
}

variable "departments" {
  description = "One APIM subscription (chargeback unit) is created per entry."
  type        = set(string)
  default     = ["default"]
}

variable "pii_hook_enabled" {
  type    = bool
  default = false
}

variable "pii_hook_fragment_xml" {
  description = "Raw XML policy fragment inserted when pii_hook_enabled is true. See policies/content-safety-fragment.xml.example."
  type        = string
  default     = "<fragment><!-- Supply a Content Safety / PII policy fragment; see policies/content-safety-fragment.xml.example --></fragment>"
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

resource "azurerm_api_management" "this" {
  name                          = "apim-${var.name_prefix}-${random_string.suffix.result}"
  resource_group_name           = var.resource_group_name
  location                      = var.location
  publisher_name                = var.publisher_name
  publisher_email               = var.publisher_email
  sku_name                      = var.sku_name
  public_network_access_enabled = var.public_network_access_enabled
  virtual_network_type          = "External"
  tags                          = var.tags

  identity {
    type = "SystemAssigned"
  }

  virtual_network_configuration {
    subnet_id = var.apim_subnet_id
  }
}

resource "azurerm_role_assignment" "apim_openai_user" {
  scope                = var.foundry_account_id
  role_definition_name = "Cognitive Services OpenAI User"
  principal_id         = azurerm_api_management.this.identity[0].principal_id
}

module "pe_apim" {
  source = "../private-endpoint"
  count  = var.enable_private_endpoint ? 1 : 0

  name                 = "apim-${var.name_prefix}"
  resource_group_name  = var.resource_group_name
  location             = var.location
  subnet_id            = var.pe_subnet_id
  target_resource_id   = azurerm_api_management.this.id
  subresource_name     = "Gateway"
  private_dns_zone_ids = [var.private_dns_zone_id_apim]
  tags                 = var.tags
}

resource "azurerm_api_management_logger" "appinsights" {
  name                = "appinsights"
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  resource_id         = var.application_insights_id

  application_insights {
    instrumentation_key = var.application_insights_instrumentation_key
  }
}

resource "azurerm_api_management_backend" "foundry" {
  name                = "foundry-openai"
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  protocol            = "http"
  url                 = "${trimsuffix(var.foundry_openai_endpoint, "/")}/openai"

  circuit_breaker_rule {
    name                       = "foundry-throttle-breaker"
    trip_duration              = "PT1M"
    accept_retry_after_enabled = true

    failure_condition {
      count             = 3
      interval_duration = "PT1M"

      status_code_range {
        min = 429
        max = 429
      }

      status_code_range {
        min = 500
        max = 599
      }
    }
  }
}

resource "azurerm_api_management_policy_fragment" "pii_hook" {
  count = var.pii_hook_enabled ? 1 : 0

  api_management_id = azurerm_api_management.this.id
  name              = "pii-redaction"
  value             = var.pii_hook_fragment_xml
  format            = "rawxml"
}

resource "azurerm_api_management_api" "openai" {
  name                  = "azure-openai"
  api_management_name   = azurerm_api_management.this.name
  resource_group_name   = var.resource_group_name
  revision              = "1"
  display_name          = "Azure OpenAI (Sovereign AI Gateway)"
  path                  = "openai"
  protocols             = ["https"]
  subscription_required = true

  subscription_key_parameter_names {
    header = "api-key"
    query  = "subscription-key"
  }
}

resource "azurerm_api_management_api_operation" "chat_completions" {
  operation_id        = "chat-completions"
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  display_name        = "Chat Completions"
  method              = "POST"
  url_template        = "/deployments/{deployment-id}/chat/completions"

  template_parameter {
    name     = "deployment-id"
    required = true
    type     = "string"
  }

  response {
    status_code = 200
  }
}

resource "azurerm_api_management_api_operation" "responses" {
  operation_id        = "responses"
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  display_name        = "Responses"
  method              = "POST"
  url_template        = "/v1/responses"

  response {
    status_code = 200
  }
}

resource "azurerm_api_management_api_policy" "openai" {
  api_name            = azurerm_api_management_api.openai.name
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name

  xml_content = templatefile("${path.module}/policies/ai-gateway-policy.xml", {
    backend_id        = azurerm_api_management_backend.foundry.name
    tokens_per_minute = var.tokens_per_minute
    pii_hook_enabled  = var.pii_hook_enabled
    pii_fragment_id   = var.pii_hook_enabled ? azurerm_api_management_policy_fragment.pii_hook[0].name : ""
  })

  depends_on = [azurerm_api_management_logger.appinsights]
}

resource "azurerm_api_management_product" "ai" {
  product_id            = "ai-gateway"
  api_management_name   = azurerm_api_management.this.name
  resource_group_name   = var.resource_group_name
  display_name          = "AI Gateway"
  subscription_required = true
  approval_required     = false
  published             = true
}

resource "azurerm_api_management_product_api" "ai" {
  api_name            = azurerm_api_management_api.openai.name
  product_id          = azurerm_api_management_product.ai.product_id
  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
}

resource "azurerm_api_management_subscription" "department" {
  for_each = var.departments

  api_management_name = azurerm_api_management.this.name
  resource_group_name = var.resource_group_name
  product_id          = azurerm_api_management_product.ai.id
  display_name        = "dept-${each.value}"
  state               = "active"
}

output "apim_id" {
  value = azurerm_api_management.this.id
}

output "gateway_url" {
  value = azurerm_api_management.this.gateway_url
}
