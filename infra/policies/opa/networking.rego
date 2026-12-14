package main

import rego.v1

zero_trust_azurerm_types := {
	"azurerm_cognitive_account",
	"azurerm_key_vault",
	"azurerm_storage_account",
	"azurerm_cosmosdb_account",
	"azurerm_search_service",
}

# Enforce public_network_access_enabled = false on core azurerm AI & data resources
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type in zero_trust_azurerm_types
	after := rc.change.after
	object.get(after, "public_network_access_enabled", true) != false
	msg := sprintf(
		"[ZERO-TRUST | NIS2] %s must set public_network_access_enabled = false (Private Endpoint required)",
		[rc.address],
	)
}

# Warn (non-blocking) while APIM accepts public inbound traffic; see ADR-002
warn contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_api_management"
	object.get(rc.change.after, "public_network_access_enabled", true) != false
	msg := sprintf(
		"[ZERO-TRUST | NIS2] %s allows public inbound access; set public_network_access_enabled = false after the first apply",
		[rc.address],
	)
}

# Enforce publicNetworkAccess = "Disabled" on azapi_resource definitions
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azapi_resource"
	body := azapi_body(rc.change.after)
	props := object.get(body, "properties", {})
	pna := object.get(props, "publicNetworkAccess", "")
	pna != ""
	lower(pna) != "disabled"
	msg := sprintf(
		"[ZERO-TRUST | NIS2] %s (azapi) must set properties.publicNetworkAccess = \"Disabled\" (got %q)",
		[rc.address, pna],
	)
}
