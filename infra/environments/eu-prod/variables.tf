variable "subscription_id" {
  description = "Target subscription; falls back to ARM_SUBSCRIPTION_ID when null."
  type        = string
  default     = null
}

variable "workload" {
  type    = string
  default = "sovai"

  validation {
    condition     = can(regex("^[a-z0-9]{3,8}$", var.workload))
    error_message = "workload must be 3-8 lowercase alphanumeric characters."
  }
}

variable "environment" {
  type    = string
  default = "prod"

  validation {
    condition     = contains(["dev", "test", "prod"], var.environment)
    error_message = "environment must be dev, test or prod."
  }
}

variable "location" {
  description = "EU-only deployment region (data residency)."
  type        = string
  default     = "germanywestcentral"

  validation {
    condition     = contains(["germanywestcentral", "swedencentral", "westeurope"], var.location)
    error_message = "location must be one of germanywestcentral, swedencentral, westeurope."
  }
}

variable "enable_apim_gateway" {
  description = "Cost toggle: deploy the APIM AI Gateway."
  type        = bool
  default     = true
}

variable "enable_live_models" {
  description = "Cost toggle: deploy the model deployment."
  type        = bool
  default     = true
}

variable "apim_sku_name" {
  type    = string
  default = "StandardV2_1"
}

variable "apim_public_network_access_enabled" {
  description = "Keep true for the first apply, then set false (see ADR-002)."
  type        = bool
  default     = true
}

variable "apim_publisher_email" {
  type = string
}

variable "tokens_per_minute" {
  type    = number
  default = 20000
}

variable "departments" {
  type    = set(string)
  default = ["default"]
}

variable "model_name" {
  type    = string
  default = "gpt-5-mini"
}

variable "model_sku_name" {
  type    = string
  default = "DataZoneStandard"

  validation {
    condition     = contains(["DataZoneStandard", "DataZoneProvisionedManaged", "DataZoneBatch", "Standard", "ProvisionedManaged"], var.model_sku_name)
    error_message = "Global* deployment SKUs are forbidden; use a DataZone or regional SKU."
  }
}

variable "policy_enforcement_mode" {
  type    = string
  default = "Default"
}

variable "agent_consumers" {
  description = "Map of label => Entra principal id allowed to invoke agents."
  type        = map(string)
  default     = {}
}

variable "tags" {
  type    = map(string)
  default = {}
}
