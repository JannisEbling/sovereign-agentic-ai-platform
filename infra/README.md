# Sovereign AI Landing Zone (Layers 1–3)

[![Infra Compliance CI](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/infra-compliance-ci.yml/badge.svg)](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/infra-compliance-ci.yml)

Zero-trust, EU-only Azure landing zone for Microsoft Foundry agents with an APIM AI Gateway, built with Terraform and enforced by three layers of compliance as code. Part of the [Sovereign & Red-Teamed Agentic AI Platform](../README.md).

## Architecture

```mermaid
flowchart LR
    U[Users / Apps] --> APIM[APIM AI Gateway<br/>token limit + metrics]
    APIM -->|managed identity, private| F[Foundry AIServices<br/>DataZoneStandard]
    F --> AG[Agent Service<br/>VNet injected]
    AG --> S[(Storage)]
    AG --> C[(Cosmos DB)]
    AG --> A[(AI Search)]
    F -.CMK.-> KV[Key Vault]
```

Full diagram: [docs/architecture.mmd](docs/architecture.mmd).

## Layout

| Path | Purpose |
| :--- | :--- |
| `modules/networking` | VNet, 4 subnets, NSGs, Private DNS zones |
| `modules/private-endpoint` | Reusable Private Endpoint with DNS zone group |
| `modules/security-governance` | Log Analytics, App Insights, CMK Key Vault, Azure Policies |
| `modules/data-foundation` | BYO Storage, Cosmos DB, AI Search |
| `modules/foundry-core` | AIServices account, project, connections, capability hosts, model |
| `modules/ai-gateway` | APIM, backend circuit breaker, token limit and metric policy |
| `environments/eu-prod` | Root configuration |
| `policies/opa` | Rego rules and unit tests |
| `environments/eu-prod/tests` | `terraform test` suites (mock providers) |
| `examples/non-compliant-pr` | Plan fixture that must be blocked |

## Quickstart (no Azure cost)

```powershell
opa test policies/opa -v
conftest test examples/non-compliant-pr/plan-fixture.json -p policies/opa --output table   # expects 6 violations

cd environments/eu-prod
terraform init -backend=false
terraform validate
terraform test
```

Check a real plan:

```powershell
terraform plan -out tfplan
terraform show -json tfplan > plan.json
conftest test plan.json -p ../../policies/opa
```

## Deploy

1. Copy `backend.tf.example` to `backend.tf` and `terraform.tfvars.example` to `terraform.tfvars`.
2. Run from a network that can reach the private data planes (self-hosted runner or peered VNet), authenticated via OIDC / `az login`.
3. `terraform apply`, then set `apim_public_network_access_enabled = false` and apply again (see ADR-002).

## Cost control

- `enable_apim_gateway = false` skips APIM.
- `enable_live_models = false` skips the model deployment.
- Use `StandardV2_1` instead of Premium for APIM (Basic v2 lacks VNet integration and Private Endpoints).
- Run `terraform destroy` after smoke tests. Key Vault names carry a random suffix because purge protection blocks name reuse.

## Documentation

- Platform overview & target architecture: [Root README](../README.md)
- Unified 4-layer compliance & threat matrix: [`docs/compliance-and-threat-matrix.md`](../docs/compliance-and-threat-matrix.md)
- Layer 4 application red teaming & guardrails: [`agent-security-gate/`](../agent-security-gate/README.md)
- [Infrastructure compliance matrix](docs/compliance-matrix.md)
- [ADR-001 azapi/azurerm](docs/adrs/ADR-001-azapi-azurerm-hybrid.md)
- [ADR-002 BYO agent setup](docs/adrs/ADR-002-byo-standard-agent-vnet.md)
- [ADR-003 three-layer policy](docs/adrs/ADR-003-three-layer-policy-as-code.md)

## Status

The Terraform code passes `terraform validate`, `terraform test` (10 runs across root and modules) and the OPA suite locally; it has not been applied against a live subscription yet. Preview Foundry features (`network_injection`, capability hosts, APIM v2 VNet integration) are only verified against the provider schema, not against Azure.
