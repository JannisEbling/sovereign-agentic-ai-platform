mock_provider "azurerm" {}

variables {
  name_prefix                = "sovai-test"
  resource_group_name        = "rg-test"
  location                   = "germanywestcentral"
  pe_subnet_id               = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/virtualNetworks/vnet/subnets/snet-pe"
  log_analytics_workspace_id = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.OperationalInsights/workspaces/log"
  private_dns_zone_ids = {
    blob   = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.blob.core.windows.net"
    cosmos = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.documents.azure.com"
    search = "/subscriptions/00000000-0000-0000-0000-000000000003/resourceGroups/rg-test/providers/Microsoft.Network/privateDnsZones/privatelink.search.windows.net"
  }
}

run "data_services_are_private_and_keyless" {
  command = plan

  assert {
    condition     = azurerm_storage_account.this.public_network_access_enabled == false && azurerm_storage_account.this.shared_access_key_enabled == false
    error_message = "Storage must be private and keyless."
  }

  assert {
    condition     = azurerm_cosmosdb_account.this.public_network_access_enabled == false && azurerm_cosmosdb_account.this.local_authentication_disabled == true
    error_message = "Cosmos DB must be private and keyless."
  }

  assert {
    condition     = azurerm_search_service.this.public_network_access_enabled == false && azurerm_search_service.this.local_authentication_enabled == false
    error_message = "AI Search must be private and keyless."
  }
}
