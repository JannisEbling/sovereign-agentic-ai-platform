package main

import rego.v1

# Strict EU-only allowlist (extend only via reviewed ADR)
allowed_eu_locations := {
	"germanywestcentral",
	"swedencentral",
	"westeurope",
}

deny contains msg if {
	some rc in input.resource_changes
	is_creating_or_updating(rc)
	after := rc.change.after
	loc := object.get(after, "location", "")
	loc != ""
	normalized := normalize_location(loc)
	not normalized in allowed_eu_locations
	msg := sprintf(
		"[EU-RESIDENCY | DORA/GDPR] %s deploys to disallowed region %q. Allowed EU regions: %v",
		[rc.address, loc, sort(allowed_eu_locations)],
	)
}
