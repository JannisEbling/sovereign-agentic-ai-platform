# ADR-002: BYO Standard Agent Setup with VNet injection

## Context
The basic Foundry Agent setup stores threads, files and vectors in Microsoft-managed resources over public paths. Sovereignty and NIS2/DORA require customer-controlled data stores and private networking.

## Decision
Use the Standard agent setup: customer-owned Storage, Cosmos DB (NoSQL) and AI Search, all with Private Endpoints and no local auth. The Agent Service is injected into `snet-agent` (delegated to `Microsoft.App/environments`). APIM sits in front as AI Gateway with outbound VNet integration and managed-identity access to Foundry.

## Consequences
- Full control over residency, encryption and retention of agent state.
- Higher cost and more moving parts (three data services, DNS zones, RBAC ordering before capability hosts).
- Terraform must run from inside the VNet (self-hosted runner or peered network) to reach private data planes (Key Vault key, Storage).
- APIM only accepts `publicNetworkAccess = Disabled` once its Private Endpoint exists, so the gateway variable defaults to enabled and should be disabled after the first apply.
