package main

import rego.v1

# Foundry / Cognitive Services: forbid local API keys
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_cognitive_account"
	object.get(rc.change.after, "local_auth_enabled", true) != false
	msg := sprintf(
		"[KEYLESS-AUTH | DORA] %s must set local_auth_enabled = false (use Entra ID / Managed Identity)",
		[rc.address],
	)
}

# Azure Storage: forbid shared access keys
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_storage_account"
	object.get(rc.change.after, "shared_access_key_enabled", true) != false
	msg := sprintf(
		"[KEYLESS-AUTH | DORA] %s must set shared_access_key_enabled = false",
		[rc.address],
	)
}

# Cosmos DB (BYO agent state): forbid local key auth
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_cosmosdb_account"
	object.get(rc.change.after, "local_authentication_disabled", false) != true
	msg := sprintf(
		"[KEYLESS-AUTH | DORA] %s must set local_authentication_disabled = true",
		[rc.address],
	)
}

# Azure AI Search: forbid admin/query API keys
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_search_service"
	object.get(rc.change.after, "local_authentication_enabled", true) != false
	msg := sprintf(
		"[KEYLESS-AUTH | DORA] %s must set local_authentication_enabled = false",
		[rc.address],
	)
}

# Key Vault (CMK): purge protection, soft delete >= 7 days, Azure RBAC
deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_key_vault"
	object.get(rc.change.after, "purge_protection_enabled", false) != true
	msg := sprintf(
		"[CMK-CRYPTO | BaFin] %s must set purge_protection_enabled = true (mandatory for CMK)",
		[rc.address],
	)
}

deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_key_vault"
	object.get(rc.change.after, "soft_delete_retention_days", 90) < 7
	msg := sprintf(
		"[CMK-CRYPTO | BaFin] %s must set soft_delete_retention_days >= 7",
		[rc.address],
	)
}

deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_key_vault"
	object.get(rc.change.after, "rbac_authorization_enabled", false) != true
	msg := sprintf(
		"[RBAC | Zero-Trust] %s must set rbac_authorization_enabled = true (forbid legacy Access Policies)",
		[rc.address],
	)
}
