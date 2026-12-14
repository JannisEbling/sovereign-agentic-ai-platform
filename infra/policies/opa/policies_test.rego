package main

import rego.v1

# --- Happy path: compliant EU plan yields zero violations ---
test_compliant_eu_plan if {
	violations := deny with input as {"resource_changes": [
		{
			"address": "module.foundry.azurerm_cognitive_account.this",
			"mode": "managed",
			"type": "azurerm_cognitive_account",
			"change": {"actions": ["create"], "after": {
				"location": "germanywestcentral",
				"public_network_access_enabled": false,
				"local_auth_enabled": false,
			}},
		},
		{
			"address": "module.foundry.azurerm_cognitive_deployment.gpt_mini",
			"mode": "managed",
			"type": "azurerm_cognitive_deployment",
			"change": {"actions": ["create"], "after": {"sku": [{"name": "DataZoneStandard"}]}},
		},
		{
			"address": "module.security.azurerm_key_vault.cmk",
			"mode": "managed",
			"type": "azurerm_key_vault",
			"change": {"actions": ["create"], "after": {
				"location": "Germany West Central",
				"public_network_access_enabled": false,
				"purge_protection_enabled": true,
				"soft_delete_retention_days": 90,
				"rbac_authorization_enabled": true,
			}},
		},
		{
			"address": "module.data.azurerm_cosmosdb_account.agent_state",
			"mode": "managed",
			"type": "azurerm_cosmosdb_account",
			"change": {"actions": ["create"], "after": {
				"location": "swedencentral",
				"public_network_access_enabled": false,
				"local_authentication_disabled": true,
			}},
		},
		{
			"address": "module.data.azurerm_search_service.foundry_iq",
			"mode": "managed",
			"type": "azurerm_search_service",
			"change": {"actions": ["create"], "after": {
				"location": "germanywestcentral",
				"public_network_access_enabled": false,
				"local_authentication_enabled": false,
			}},
		},
		{
			"address": "module.data.azurerm_storage_account.byo_files",
			"mode": "managed",
			"type": "azurerm_storage_account",
			"change": {"actions": ["create"], "after": {
				"location": "germanywestcentral",
				"public_network_access_enabled": false,
				"shared_access_key_enabled": false,
			}},
		},
	]}
	count(violations) == 0
}

# --- Negative tests: every guardrail blocks its violation ---
test_deny_non_eu_location if {
	violations := deny with input as {"resource_changes": [{
		"address": "azurerm_cognitive_account.bad_region",
		"mode": "managed",
		"type": "azurerm_cognitive_account",
		"change": {"actions": ["create"], "after": {
			"location": "eastus",
			"public_network_access_enabled": false,
			"local_auth_enabled": false,
		}},
	}]}
	count(violations) == 1
}

test_deny_public_network_access if {
	violations := deny with input as {"resource_changes": [{
		"address": "azurerm_cognitive_account.public",
		"mode": "managed",
		"type": "azurerm_cognitive_account",
		"change": {"actions": ["create"], "after": {
			"location": "germanywestcentral",
			"public_network_access_enabled": true,
			"local_auth_enabled": false,
		}},
	}]}
	count(violations) == 1
}

test_deny_azapi_public_network_access if {
	violations := deny with input as {"resource_changes": [{
		"address": "azapi_resource.foundry_account",
		"mode": "managed",
		"type": "azapi_resource",
		"change": {"actions": ["create"], "after": {
			"location": "germanywestcentral",
			"body": {"properties": {"publicNetworkAccess": "Enabled"}},
		}},
	}]}
	count(violations) == 1
}

test_azapi_body_as_json_string if {
	violations := deny with input as {"resource_changes": [{
		"address": "azapi_resource.legacy_body",
		"mode": "managed",
		"type": "azapi_resource",
		"change": {"actions": ["create"], "after": {
			"location": "germanywestcentral",
			"body": "{\"properties\": {\"publicNetworkAccess\": \"Enabled\"}}",
		}},
	}]}
	count(violations) == 1
}

test_deny_local_auth_enabled if {
	violations := deny with input as {"resource_changes": [{
		"address": "azurerm_cognitive_account.api_key_on",
		"mode": "managed",
		"type": "azurerm_cognitive_account",
		"change": {"actions": ["create"], "after": {
			"location": "germanywestcentral",
			"public_network_access_enabled": false,
			"local_auth_enabled": true,
		}},
	}]}
	count(violations) == 1
}

test_deny_key_vault_without_purge_protection if {
	violations := deny with input as {"resource_changes": [{
		"address": "azurerm_key_vault.no_purge",
		"mode": "managed",
		"type": "azurerm_key_vault",
		"change": {"actions": ["create"], "after": {
			"location": "germanywestcentral",
			"public_network_access_enabled": false,
			"purge_protection_enabled": false,
			"soft_delete_retention_days": 90,
			"rbac_authorization_enabled": true,
		}},
	}]}
	count(violations) == 1
}

test_deny_global_standard_deployment if {
	violations := deny with input as {"resource_changes": [{
		"address": "azurerm_cognitive_deployment.global_leak",
		"mode": "managed",
		"type": "azurerm_cognitive_deployment",
		"change": {"actions": ["create"], "after": {"sku": [{"name": "GlobalStandard"}]}},
	}]}
	count(violations) == 1
}

# --- Destruction is never blocked ---
test_ignore_destroy_actions if {
	violations := deny with input as {"resource_changes": [{
		"address": "azurerm_cognitive_account.legacy_us",
		"mode": "managed",
		"type": "azurerm_cognitive_account",
		"change": {"actions": ["delete"], "after": {
			"location": "eastus",
			"public_network_access_enabled": true,
			"local_auth_enabled": true,
		}},
	}]}
	count(violations) == 0
}

test_warn_apim_public_inbound if {
	warnings := warn with input as {"resource_changes": [{
		"address": "module.ai_gateway.azurerm_api_management.this",
		"mode": "managed",
		"type": "azurerm_api_management",
		"change": {"actions": ["create"], "after": {
			"location": "germanywestcentral",
			"public_network_access_enabled": true,
		}},
	}]}
	count(warnings) == 1
}
