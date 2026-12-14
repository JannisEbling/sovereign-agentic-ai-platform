# Layer 3: Azure Policy (Deny) enforced at resource-group scope, effective even for manual portal changes.

resource "azurerm_policy_definition" "allowed_locations" {
  name         = "sovai-allowed-eu-locations-${var.name_prefix}"
  policy_type  = "Custom"
  mode         = "Indexed"
  display_name = "Sovereign AI - Allow only EU locations"

  parameters = jsonencode({
    allowedLocations = {
      type = "Array"
      metadata = {
        displayName = "Allowed EU locations"
        strongType  = "location"
      }
    }
  })

  policy_rule = jsonencode({
    if = {
      allOf = [
        { field = "location", notIn = "[parameters('allowedLocations')]" },
        { field = "location", notEquals = "global" },
      ]
    }
    then = { effect = "deny" }
  })
}

resource "azurerm_policy_definition" "deny_public_access" {
  name         = "sovai-deny-public-network-${var.name_prefix}"
  policy_type  = "Custom"
  mode         = "Indexed"
  display_name = "Sovereign AI - Deny public network access"

  policy_rule = jsonencode({
    if = {
      anyOf = [
        { allOf = [{ field = "type", equals = "Microsoft.CognitiveServices/accounts" }, { field = "Microsoft.CognitiveServices/accounts/publicNetworkAccess", notEquals = "Disabled" }] },
        { allOf = [{ field = "type", equals = "Microsoft.Storage/storageAccounts" }, { field = "Microsoft.Storage/storageAccounts/publicNetworkAccess", notEquals = "Disabled" }] },
        { allOf = [{ field = "type", equals = "Microsoft.DocumentDB/databaseAccounts" }, { field = "Microsoft.DocumentDB/databaseAccounts/publicNetworkAccess", notEquals = "Disabled" }] },
        { allOf = [{ field = "type", equals = "Microsoft.Search/searchServices" }, { field = "Microsoft.Search/searchServices/publicNetworkAccess", notEquals = "Disabled" }] },
        { allOf = [{ field = "type", equals = "Microsoft.KeyVault/vaults" }, { field = "Microsoft.KeyVault/vaults/publicNetworkAccess", notEquals = "Disabled" }] },
      ]
    }
    then = { effect = "deny" }
  })
}

resource "azurerm_policy_definition" "deny_local_auth" {
  name         = "sovai-deny-local-auth-${var.name_prefix}"
  policy_type  = "Custom"
  mode         = "Indexed"
  display_name = "Sovereign AI - Deny local (key-based) authentication"

  policy_rule = jsonencode({
    if = {
      anyOf = [
        { allOf = [{ field = "type", equals = "Microsoft.CognitiveServices/accounts" }, { field = "Microsoft.CognitiveServices/accounts/disableLocalAuth", notEquals = true }] },
        { allOf = [{ field = "type", equals = "Microsoft.DocumentDB/databaseAccounts" }, { field = "Microsoft.DocumentDB/databaseAccounts/disableLocalAuth", notEquals = true }] },
        { allOf = [{ field = "type", equals = "Microsoft.Search/searchServices" }, { field = "Microsoft.Search/searchServices/disableLocalAuth", notEquals = true }] },
        { allOf = [{ field = "type", equals = "Microsoft.Storage/storageAccounts" }, { field = "Microsoft.Storage/storageAccounts/allowSharedKeyAccess", notEquals = false }] },
        { allOf = [{ field = "type", equals = "Microsoft.KeyVault/vaults" }, { field = "Microsoft.KeyVault/vaults/enableRbacAuthorization", notEquals = true }] },
      ]
    }
    then = { effect = "deny" }
  })
}

resource "azurerm_resource_group_policy_assignment" "allowed_locations" {
  name                 = "sovai-eu-locations"
  resource_group_id    = var.resource_group_id
  policy_definition_id = azurerm_policy_definition.allowed_locations.id
  enforce              = var.policy_enforcement_mode == "Default"

  parameters = jsonencode({
    allowedLocations = { value = var.allowed_locations }
  })
}

resource "azurerm_resource_group_policy_assignment" "deny_public_access" {
  name                 = "sovai-no-public-access"
  resource_group_id    = var.resource_group_id
  policy_definition_id = azurerm_policy_definition.deny_public_access.id
  enforce              = var.policy_enforcement_mode == "Default"
}

resource "azurerm_resource_group_policy_assignment" "deny_local_auth" {
  name                 = "sovai-no-local-auth"
  resource_group_id    = var.resource_group_id
  policy_definition_id = azurerm_policy_definition.deny_local_auth.id
  enforce              = var.policy_enforcement_mode == "Default"
}
