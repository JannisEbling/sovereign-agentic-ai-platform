terraform {
  required_version = ">= 1.12"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 4.40"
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

variable "vnet_address_space" {
  type    = list(string)
  default = ["10.10.0.0/16"]
}

variable "subnet_prefixes" {
  description = "Address prefixes of the four segmented subnets."
  type = object({
    pe    = string
    agent = string
    apim  = string
    app   = string
  })
  default = {
    pe    = "10.10.0.0/24"
    agent = "10.10.1.0/24"
    apim  = "10.10.2.0/24"
    app   = "10.10.3.0/24"
  }
}

variable "tags" {
  type    = map(string)
  default = {}
}

locals {
  private_dns_zones = {
    ai_services       = "privatelink.services.ai.azure.com"
    openai            = "privatelink.openai.azure.com"
    cognitiveservices = "privatelink.cognitiveservices.azure.com"
    search            = "privatelink.search.windows.net"
    cosmos            = "privatelink.documents.azure.com"
    keyvault          = "privatelink.vaultcore.azure.net"
    blob              = "privatelink.blob.core.windows.net"
    apim              = "privatelink.azure-api.net"
  }

  subnets = {
    pe    = { name = "snet-pe", prefix = var.subnet_prefixes.pe, delegation = null }
    agent = { name = "snet-agent", prefix = var.subnet_prefixes.agent, delegation = "Microsoft.App/environments" }
    apim  = { name = "snet-apim", prefix = var.subnet_prefixes.apim, delegation = "Microsoft.Web/serverFarms" }
    app   = { name = "snet-app", prefix = var.subnet_prefixes.app, delegation = null }
  }
}

resource "azurerm_virtual_network" "this" {
  name                = "vnet-${var.name_prefix}"
  resource_group_name = var.resource_group_name
  location            = var.location
  address_space       = var.vnet_address_space
  tags                = var.tags
}

resource "azurerm_network_security_group" "this" {
  for_each = local.subnets

  name                = "nsg-${each.value.name}"
  resource_group_name = var.resource_group_name
  location            = var.location
  tags                = var.tags
}

# Explicit default-deny for inbound Internet traffic; intra-VNet traffic stays governed by default rules.
resource "azurerm_network_security_rule" "deny_internet_inbound" {
  for_each = local.subnets

  name                        = "deny-internet-inbound"
  priority                    = 4000
  direction                   = "Inbound"
  access                      = "Deny"
  protocol                    = "*"
  source_port_range           = "*"
  destination_port_range      = "*"
  source_address_prefix       = "Internet"
  destination_address_prefix  = "*"
  resource_group_name         = var.resource_group_name
  network_security_group_name = azurerm_network_security_group.this[each.key].name
}

resource "azurerm_subnet" "this" {
  for_each = local.subnets

  name                 = each.value.name
  resource_group_name  = var.resource_group_name
  virtual_network_name = azurerm_virtual_network.this.name
  address_prefixes     = [each.value.prefix]

  # Without this Azure ignores NSGs for private endpoints in the subnet.
  private_endpoint_network_policies = each.key == "pe" ? "NetworkSecurityGroupEnabled" : "Disabled"
  dynamic "delegation" {
    for_each = each.value.delegation == null ? [] : [each.value.delegation]
    content {
      name = "delegation"
      service_delegation {
        name    = delegation.value
        actions = ["Microsoft.Network/virtualNetworks/subnets/join/action"]
      }
    }
  }
}

resource "azurerm_subnet_network_security_group_association" "this" {
  for_each = local.subnets

  subnet_id                 = azurerm_subnet.this[each.key].id
  network_security_group_id = azurerm_network_security_group.this[each.key].id
}

resource "azurerm_private_dns_zone" "this" {
  for_each = local.private_dns_zones

  name                = each.value
  resource_group_name = var.resource_group_name
  tags                = var.tags
}

resource "azurerm_private_dns_zone_virtual_network_link" "this" {
  for_each = local.private_dns_zones

  name                  = "link-${each.key}"
  resource_group_name   = var.resource_group_name
  private_dns_zone_name = azurerm_private_dns_zone.this[each.key].name
  virtual_network_id    = azurerm_virtual_network.this.id
  registration_enabled  = false
  tags                  = var.tags
}

output "vnet_id" {
  value = azurerm_virtual_network.this.id
}

output "subnet_ids" {
  value = { for k, s in azurerm_subnet.this : k => s.id }
}

output "private_dns_zone_ids" {
  value = { for k, z in azurerm_private_dns_zone.this : k => z.id }
}
