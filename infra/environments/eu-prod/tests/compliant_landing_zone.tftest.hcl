mock_provider "azurerm" {
  override_data {
    target = data.azurerm_client_config.current
    values = {
      tenant_id       = "00000000-0000-0000-0000-000000000001"
      object_id       = "00000000-0000-0000-0000-000000000002"
      subscription_id = "00000000-0000-0000-0000-000000000003"
    }
  }
}

mock_provider "azapi" {}

variables {
  apim_publisher_email = "platform-team@example.com"
}

run "compliant_eu_landing_zone_plans" {
  command = plan

  assert {
    condition     = azurerm_resource_group.this.location == "germanywestcentral"
    error_message = "Default location must be an EU region."
  }

  assert {
    condition     = length(module.ai_gateway) == 1
    error_message = "AI gateway must be deployed by default."
  }
}

run "cost_toggle_disables_gateway" {
  command = plan

  variables {
    enable_apim_gateway = false
    enable_live_models  = false
  }

  assert {
    condition     = length(module.ai_gateway) == 0
    error_message = "enable_apim_gateway = false must skip the gateway."
  }
}
