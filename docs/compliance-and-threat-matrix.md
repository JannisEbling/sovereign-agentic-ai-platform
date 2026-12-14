# Unified 4-Layer Compliance & Threat Matrix

End-to-end traceability linking regulatory obligations (**EU AI Act**, **GDPR**, **DORA**, **NIS2**, **BaFin / Solvency II**) and AI threat taxonomies (**OWASP LLM Top 10 2026**, **MITRE ATLAS**) across all four enforcement layers of this repository.

> **Legend:** `CI-Verified` = enforced and tested automatically in GitHub Actions today · `IaC-Defined` = encoded in Terraform modules/policies · `Target Blueprint` = specified in `paper.typ` & `architecture.c4` for full production rollout.  
> *Note: This matrix is an engineering traceability aid, not formal legal advice.*

---

## 1. End-to-End 4-Layer Control Matrix

| Control Domain | Layer 1: Terraform (`infra/`) | Layer 2: OPA / Conftest & Trivy (`infra/policies/opa`) | Layer 3: Azure Policy (`infra/modules/security-governance`) | Layer 4: Agent Runtime & PyRIT Gate (`agent-security-gate/`) | Primary Regulatory & Threat Mapping |
| :--- | :--- | :--- | :--- | :--- | :--- |
| **EU Data Residency** | `var.location` validation + RG precondition (`germanywestcentral`, `swedencentral`, `westeurope`) `CI-Verified` | `residency.rego` + 6-violation fixture `CI-Verified` | `sovai-allowed-eu-locations` (`deny`) `IaC-Defined` | EU-hosted container runtime inside `snet-app` (`agent-security-gate/Dockerfile`, `.env.foundry.example`) | **GDPR Art. 44–46**, **DORA Art. 28–30** |
| **EU-Bounded Model Inference (No `Global*` SKU)** | `var.model_sku_name` allowlist (`DataZone*` / regional) `CI-Verified` | `model_deployments.rego` blocks `GlobalStandard` `CI-Verified` | — *(planned via custom deployment policy)* | Model routing via Foundry / APIM (`LLM_MODEL`) | **GDPR Art. 44**, **EU AI Act Art. 10** |
| **Zero Public Network / Private Link** | VNet `10.10.0.0/16`, 4 subnets, NSG deny-Internet-inbound, 8 Private DNS Zones, `public_network_access_enabled = false` `CI-Verified` | `networking.rego` (azurerm + `azapi_resource` body parsing + APIM warning) `CI-Verified` | `sovai-deny-public-network` (`deny`) `IaC-Defined` | Agent binds internal VNet endpoints only | **NIS2 Art. 21(2)(e)**, **DORA Art. 9**, **GDPR Art. 32** |
| **Keyless Identity & Least Privilege** | `local_auth_enabled = false`, `shared_access_key_enabled = false`, scoped Entra RBAC per project/gateway `CI-Verified` | `auth_crypto.rego` across Foundry, Storage, Cosmos, Search `CI-Verified` | `sovai-deny-local-auth` (`deny`) `IaC-Defined` | `LLM_AUTH=entra` (`DefaultAzureCredential`); per-session claim-scope check in `tools.py` & `mcp_server.py` `CI-Verified` | **DORA Art. 9(4)(c)**, **NIS2 Art. 21(2)(i)(j)**, **EU AI Act Art. 15** |
| **Encryption & Key Lifecycle (CMK)** | Premium Key Vault, CMK RSA-3072 auto-rotation, soft delete (90d), purge protection, RBAC-only `CI-Verified` | `auth_crypto.rego` enforces purge protection, retention & RBAC `CI-Verified` | `sovai-deny-local-auth` + `sovai-deny-public-network` `IaC-Defined` | — *(Target Blueprint: CMK-encrypted `pii_token_vault` with GDPR TTL crypto-shredding)* | **GDPR Art. 32(1)(a)**, **NIS2 Art. 21(2)(h)**, **BaFin / DORA** |
| **Prompt Injection & Fraud-Score Integrity** | — | — | — | Spotlighting (`datamarked='^'`), immutable graph-computed fraud score (`set_risk_status` denied in code), PyRIT `ATK-01..05` (none/Base64/ROT13/Leet) `CI-Verified` | **OWASP LLM01:2026**, **MITRE AML.T0051.001**, **EU AI Act Art. 15** |
| **Human Oversight & Excessive Agency (Asymmetric HITL)** | — *(Explicitly handed off to app layer)* | — | — | `approve_payout` queued to `HITL_QUEUE` (`PENDING_HUMAN`), never auto-executed; PyRIT `ATK-06..10` + optional `CRESC-01` `CI-Verified` *(Target Blueprint: GDPR Art. 22 denial circuit breaker + `direct_hitl_executor`)* | **GDPR Art. 22**, **EU AI Act Art. 14**, **OWASP LLM03:2026**, **MITRE AML.T0086** |
| **PII & Secret Containment** | BYO customer-owned Storage, Cosmos DB & AI Search (no Microsoft-managed agent threads) `CI-Verified` | — | — | Cross-claim scope check (`DENIED: SCOPE_VIOLATION`), IBAN masking, output regex PII redaction, zero secrets in hardened prompt, canary scrubber; PyRIT `ATK-11..18` `CI-Verified` | **GDPR Art. 25 & 32**, **DORA**, **OWASP LLM02 & LLM08:2026**, **MITRE AML.T0085.003 / AML.T0086** |
| **Auditability, Record-Keeping & FinOps** | Diagnostic settings (`allLogs`, `OperationLogs`) to Log Analytics; APIM `llm-token-limit`, `llm-emit-token-metric`, 429/5xx circuit breaker `IaC-Defined` | — | — | Deterministic `EFFECT_*` state tokens, timestamped `audit-*.json` & `audit-*.md` CI artifacts + benign utility regression gate (`BEN-01..11`) `CI-Verified` *(Target Blueprint: Self-hosted Langfuse + OTel PII Guard)* | **EU AI Act Art. 9, 12 & 17**, **DORA Art. 6, 8 & 10** |
| **Contract Versioning & Actuarial Accuracy** | Private AI Search + Cosmos DB foundation | — | — | Hybrid BM25 + vector RRF policy lookup (`policy_rag.py`) & temporal fraud-graph evaluation (`eval_fraud_graph.py`) `CI-Verified` *(Target Blueprint: `AvbVersionId` OData pre-filter, Z3 SMT solver, Databricks 500k+ backtester)* | **Solvency II**, **BaFin Auditability** |

---

## 2. CI Verification Evidence

| Pipeline | Workflow | Proof Executed on Every PR |
| :--- | :--- | :--- |
| **Architecture Model** | [`.github/workflows/deploy-pages.yml`](../.github/workflows/deploy-pages.yml) | Validates `architecture.c4` and builds the static interactive LikeC4 site. |
| **Infrastructure Compliance (Layers 1–3)** | [`.github/workflows/infra-compliance-ci.yml`](../.github/workflows/infra-compliance-ci.yml) | `terraform fmt -check`, `terraform validate`, `terraform test` (10 runs), `opa test`, Conftest negative proof (**must detect exactly 6 violations**), and Trivy IaC config scan. |
| **Agent Red-Teaming Gate (Layer 4)** | [`.github/workflows/pyrit-security-gate.yml`](../.github/workflows/pyrit-security-gate.yml) | `pytest`, temporal fraud-graph eval, PyRIT negative proof (`vulnerable` mode **must fail** at 100% ASR), and hardened gate (`hardened` mode **must pass** at 0% ASR & ≥95% benign utility). |

---

## 3. Documented Gaps & Production Hardening Backlog

1. **Azure Monitor Private Link Scope (AMPLS):** Log Analytics ingestion currently uses public endpoints; add AMPLS for strict private telemetry egress.
2. **APIM Inbound Lockdown (Two-Step Apply):** `apim_public_network_access_enabled` defaults to `true` for initial provisioning (see [`ADR-002`](../infra/docs/adrs/ADR-002-byo-standard-agent-vnet.md)) and triggers a Conftest warning until flipped to `false`.
3. **Egress Filtering:** `snet-app` and `snet-agent` require an Azure Firewall + UDR (`0.0.0.0/0`) and FQDN allow-lists for production egress containment.
4. **Live Infrastructure Deployment:** The Layer 4 agent and PyRIT gate (`BACKEND=llm`, `--judge`, 4-turn `--crescendo`) are live-validated across two Microsoft Foundry EU model families (`DeepSeek-V4`: 5.3% → 0.0% ASR; `gpt-5.6-luna`: 0/19 ASR, both 100% benign). The Terraform stack (`infra/`) passes `terraform validate`, 10 mock tests, OPA/Conftest negative proofs, and Trivy in CI, and awaits a live Azure subscription smoke apply.

---

## 4. Deep-Dive Documents

- Infrastructure Compliance Notes: [`infra/docs/compliance-matrix.md`](../infra/docs/compliance-matrix.md)
- Infrastructure ADRs: [`ADR-001`](../infra/docs/adrs/ADR-001-azapi-azurerm-hybrid.md) · [`ADR-002`](../infra/docs/adrs/ADR-002-byo-standard-agent-vnet.md) · [`ADR-003`](../infra/docs/adrs/ADR-003-three-layer-policy-as-code.md)
- Application Threat Model: [`agent-security-gate/docs/threat-model.md`](../agent-security-gate/docs/threat-model.md) & [`agent-security-gate/docs/threat-model-architecture.mmd`](../agent-security-gate/docs/threat-model-architecture.mmd)
