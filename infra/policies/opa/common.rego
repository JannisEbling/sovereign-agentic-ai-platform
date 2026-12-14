package main

import rego.v1

# Evaluate only managed resources being created or updated (never block terraform destroy)
is_creating_or_updating(rc) if {
	rc.mode == "managed"
	some action in rc.change.actions
	action in {"create", "update"}
}

# Handle both azapi v2 (object) and azapi v1 (JSON-encoded string) bodies
azapi_body(after) := body if {
	raw := object.get(after, "body", {})
	is_string(raw)
	body := json.unmarshal(raw)
} else := body if {
	body := object.get(after, "body", {})
	is_object(body)
} else := {}

# Normalize Azure region names ("Germany West Central" -> "germanywestcentral")
normalize_location(loc) := lower(replace(loc, " ", ""))
