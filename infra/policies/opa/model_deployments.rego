package main

import rego.v1

# Forbid Global* SKUs that route inference traffic outside the EU boundary
allowed_sovereign_model_skus := {
	"DataZoneStandard",
	"DataZoneProvisionedManaged",
	"DataZoneBatch",
	"Standard",
	"ProvisionedManaged",
}

deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	rc.type == "azurerm_cognitive_deployment"
	some sku in object.get(rc.change.after, "sku", [])
	sku_name := object.get(sku, "name", "")
	not sku_name in allowed_sovereign_model_skus
	msg := sprintf(
		"[SOVEREIGN-MODEL | GDPR/EU-AI-ACT] %s uses disallowed deployment SKU %q (global routing forbidden). Allowed: %v",
		[rc.address, sku_name, sort(allowed_sovereign_model_skus)],
	)
}
