mock_provider "azurerm" {}

variables {
  name_prefix                  = "sovai-test"
  resource_group_name          = "rg-test"
  resource_group_id            = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test"
  location                     = "germanywestcentral"
  tenant_id                    = "00000000-0000-0000-0000-000000000001"
  deployer_object_id           = "00000000-0000-0000-0000-000000000002"
  allowed_locations            = ["germanywestcentral"]
  pe_subnet_id                 = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
  private_dns_zone_id_keyvault = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.vaultcore.azure.net"
}

run "key_vault_is_hardened" {
  command = plan

  assert {
    condition     = azurerm_key_vault.this.purge_protection_enabled == true && azurerm_key_vault.this.rbac_authorization_enabled == true
    error_message = "Key Vault needs purge protection and RBAC authorization."
  }

  assert {
    condition     = azurerm_key_vault.this.public_network_access_enabled == false
    error_message = "Key Vault must not be public."
  }
}

run "policies_cover_key_vault" {
  command = plan

  assert {
    condition     = strcontains(azurerm_policy_definition.deny_public_access.policy_rule, "Microsoft.KeyVault/vaults/publicNetworkAccess")
    error_message = "Layer 3 public access policy must cover Key Vault."
  }
}
