# ADR-001: Hybrid azurerm + azapi provider usage

## Context
Microsoft Foundry projects, connections and capability hosts are new `Microsoft.CognitiveServices` child resources. `azurerm` support lags behind new API versions.

## Decision
Use `azurerm` for stable core infrastructure (network, Key Vault, Storage, Cosmos DB, AI Search, APIM, Azure Policy, the AIServices account). Use `azapi_resource` for Foundry projects, connections and capability hosts, with the API version exposed as a variable.

## Consequences
- Day-zero access to new Foundry properties without waiting for provider releases.
- AzAPI resources lack provider-side schema validation, so OPA rules parse `body` of `azapi_resource` and tests cover them.
- Two providers to pin and upgrade; migrate resources to `azurerm` once coverage is complete.
