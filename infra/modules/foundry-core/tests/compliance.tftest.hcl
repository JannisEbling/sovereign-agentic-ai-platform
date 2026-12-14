mock_provider "azurerm" {}
mock_provider "azapi" {}

variables {
  name_prefix                = "sovai-test"
  resource_group_name        = "rg-test"
  location                   = "germanywestcentral"
  pe_subnet_id               = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
  agent_subnet_id            = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-agent"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log"
  cmk_key_versionless_id     = "https://kv.vault.azure.net/keys/cmk"
  cmk_identity_id            = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.ManagedIdentity/userAssignedIdentities/cmk"
  cmk_identity_client_id     = "00000000-0000-0000-0000-000000000004"
  storage_account_id         = "/storage"
  storage_blob_endpoint      = "https://st.blob.core.windows.net/"
  cosmos_account_id          = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.DocumentDB/databaseAccounts/cosmos"
  cosmos_account_name        = "cosmos"
  cosmos_endpoint            = "https://cosmos.documents.azure.com:443/"
  search_service_id          = "/search"
  search_service_name        = "srch"
  private_dns_zone_ids = {
    ai_services       = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.services.ai.azure.com"
    openai            = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.openai.azure.com"
    cognitiveservices = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.cognitiveservices.azure.com"
  }
}

run "foundry_is_private_keyless_and_eu_routed" {
  command = plan

  assert {
    condition     = azurerm_cognitive_account.this.local_auth_enabled == false && azurerm_cognitive_account.this.public_network_access_enabled == false
    error_message = "Foundry account must be private and keyless."
  }

  assert {
    condition     = azurerm_cognitive_deployment.model[0].sku[0].name == "DataZoneStandard"
    error_message = "Model must use a DataZone SKU."
  }
}

run "global_sku_rejected" {
  command = plan

  variables {
    model_sku_name = "GlobalStandard"
  }

  expect_failures = [var.model_sku_name]
}
