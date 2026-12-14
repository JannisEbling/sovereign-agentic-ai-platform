# ADR-003: Three-layer policy as code

## Context
A single control point is bypassable: module authors can omit checks, and users can click in the portal.

## Decision
1. **Layer 1 - Terraform:** `validation` and `precondition` blocks plus `terraform test` with mock providers.
2. **Layer 2 - OPA/Conftest + Trivy** on the plan JSON in CI, independent of module authorship. A fixture (`examples/non-compliant-pr`) proves the gate blocks exactly six violations.
3. **Layer 3 - Azure Policy (`deny`)** at resource-group scope for allowed locations, no public network access and no local auth.

## Consequences
- Defence in depth: each layer catches what the previous one can miss.
- Rules are duplicated across languages (HCL, Rego, Policy JSON); the compliance matrix tracks the mapping.
- Policy tests must stay in sync; CI fails if the fixture violation count changes.
