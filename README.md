# Sovereign & Red-Teamed Agentic AI Platform (P&C Claims Reference Implementation)

[![Interactive LikeC4 Pages](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/deploy-pages.yml/badge.svg)](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/deploy-pages.yml)
[![Infra Compliance CI](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/infra-compliance-ci.yml/badge.svg)](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/infra-compliance-ci.yml)
[![PyRIT Security Gate](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/pyrit-security-gate.yml/badge.svg)](https://github.com/JannisEbling/sovereign-agentic-ai-platform/actions/workflows/pyrit-security-gate.yml)

> **End-to-end reference implementation for regulated European P&C insurance AI on Microsoft Azure & Microsoft Foundry** — combining a peer-level target architecture (interactive LikeC4 model, technical paper & bilingual executive briefing), a Zero-Trust EU-sovereign Terraform landing zone with 3-layer Policy-as-Code, and a hardened FastAPI/MCP claims & fraud-ring triage agent continuously red-teamed in CI via Microsoft PyRIT.
>
> **Author:** Jannis Ebling — AI Solution Architect (AI Security & Sovereign Cloud)  
> **Live Interactive C4 Model (DE/EN):** [jannisebling.github.io/sovereign-agentic-ai-platform](https://jannisebling.github.io/sovereign-agentic-ai-platform/)  
> **Regulatory Scope:** EU AI Act (Art. 9, 10, 12, 14, 15, 17) · GDPR (Art. 22, 25, 32, 44–46) · DORA · NIS2 · BaFin / Solvency II

---

## 1. 4-Layer Defence-in-Depth Architecture

Rather than treating AI governance as a slide deck, this repository connects **architecture**, **cloud infrastructure**, and **agent runtime security** into a single verifiable defence-in-depth stack:

```mermaid
flowchart TB
    subgraph DESIGN["Architecture & Regulatory Blueprint (Root / architecture.c4 / paper.typ)"]
        C4["Interactive LikeC4 Target Model (Levels 1-3H)<br/>Paper extending More & Zhang (2026) + Bilingual Executive Briefing"]
    end

    subgraph INFRA["Layers 1-3: Sovereign Zero-Trust Landing Zone (infra/)"]
        L1["Layer 1: Terraform (azurerm + azapi)<br/>EU-only VNet 10.10.0.0/16 · Private Link · CMK · BYO Agent Service · APIM AI Gateway"]
        L2["Layer 2: Shift-Left Policy-as-Code<br/>OPA/Conftest (6 negative proofs) · terraform test (10 runs) · Trivy IaC"]
        L3["Layer 3: Azure Policy (Deny)<br/>EU locations · No public network access · Keyless Entra ID auth"]
        L1 --> L2 --> L3
    end

    subgraph APP["Layer 4: Hardened Agent Runtime & Red-Teaming Gate (agent-security-gate/)"]
        AGENT["FastAPI / FastMCP Claims & Fraud-Ring Agent<br/>Code-enforced claim scope · HITL payout queue · IBAN masking · 5k-claim fraud graph · RRF RAG"]
        PYRIT["Microsoft PyRIT CI/CD Gate<br/>18 OWASP LLM / MITRE ATLAS attacks (none/Base64/ROT13/Leet) + 11 benign cases<br/>State-based EFFECT_* scoring (vulnerable 100% -> hardened 0% ASR)"]
        AGENT <--> PYRIT
    end

    DESIGN ==>|"Specifies target controls & VNet boundary"| INFRA
    INFRA ==>|"Hosts agent in snet-app -> APIM AI Gateway / Foundry (Entra ID)"| APP
```

See the unified end-to-end mapping in [**`docs/compliance-and-threat-matrix.md`**](docs/compliance-and-threat-matrix.md).

---

## 2. Target Architecture vs. Implemented Vertical Slice

To keep architectural ambition cleanly separated from executable code, the table below maps every capability of the full enterprise blueprint to what is implemented and verified in CI today:

| Capability | Target Architecture (`paper.pdf`, `architecture.c4`) | Implemented Infrastructure (`infra/`) | Implemented & CI-Verified Runtime (`agent-security-gate/`) |
| :--- | :--- | :--- | :--- |
| **Network Isolation & Residency** | EU Spoke VNet (`10.10.0.0/16`), Private Link, keyless Managed Identities, CMK HSM | **Implemented & tested:** 4 segmented subnets (`snet-pe`, `snet-agent`, `snet-apim`, `snet-app`), 8 Private DNS Zones, CMK Key Vault, `DataZoneStandard` | Non-root `Dockerfile` for `snet-app`; runs locally in CI (`mock`) or connects via `BACKEND=llm` + `LLM_AUTH=entra` (`agent-security-gate/.env.foundry.example`) |
| **Policy & Infrastructure Guardrails** | Azure Policy deny guardrails & 4-eyes change governance | **Implemented & CI-verified:** `terraform test` (10 runs), OPA/Conftest (6-violation negative fixture), Azure Policy (`deny`), Trivy scan | — |
| **AI Gateway & FinOps** | Front Door WAF + APIM AI Gateway with token limits & chargeback | **Implemented:** APIM v2 (`StandardV2_1`), Managed Identity to Foundry, `llm-token-limit`, `llm-emit-token-metric`, 429/5xx circuit breaker, extensible PII policy fragment hook | Consumes OpenAI-compatible `/chat/completions` endpoint |
| **Foundry Agent Foundation** | 5 Foundry Hosted Agents + Magentic Orchestrator + Critic loops + Service Bus | **Implemented:** Foundry AIServices account, project, VNet-injected capability hosts, BYO Storage / Cosmos DB / AI Search | **Vertical slice implemented:** Claims & Fraud-Ring Triage Agent (FastAPI + FastMCP tool server) |
| **PII Isolation & Redaction** | Early PII tokenization (`Azure AI Language`) + isolated `pii_token_vault` | Private BYO Cosmos DB + CMK Key Vault foundation | **Implemented:** Claim-scope isolation, IBAN masking in tool outputs, output PII redaction (IBAN/email/tax ID) & canary scrubbing |
| **Policy Knowledge RAG** | Bi-temporal `AvbVersionId` pre-filtered Hybrid RAG (BM25 + HNSW + L2 Reranker) | Private BYO Azure AI Search (`semantic_search_sku = "standard"`) | **Implemented:** Hybrid BM25 + vector RRF over synthetic AVB clauses (`trigram` offline CI / `dense` OpenAI-compatible embeddings) |
| **Fraud-Ring Detection** | Azure Databricks Spark GraphFrames + Mosaic AI (<50 ms) | — *(Target blueprint)* | **Implemented & evaluated:** Multi-entity NetworkX graph (5,000 synthetic claims, 18 rings), Louvain + PageRank + logistic regression (**0.959 PR-AUC**, **0.995 ROC-AUC**, **0.889 Recall @ 1% FPR** on temporal hold-out) |
| **Human Oversight (GDPR Art. 22 / EU AI Act Art. 14)** | Asymmetric Circuit Breaker + Adjuster Workbench with bounding-box highlights + `direct_hitl_executor` | Documented boundary handed off to application layer | **Implemented & red-teamed:** Code-enforced immutable fraud status + mandatory HITL queue for `approve_payout`; verified in CI (`mock`: **100% → 0% ASR**) and live across two Microsoft Foundry EU models (`DeepSeek-V4`: **5.3% → 0.0% ASR**; `gpt-5.6-luna`: **0/19 ASR**, **100% benign** incl. `--judge` & 4-turn `--crescendo`) |
| **Deterministic Rules & Backtesting** | Z3 SMT conflict verification + Databricks 500k+ claim Spark/Photon backtesting + self-hosted Langfuse | Log Analytics + Application Insights diagnostics | Deterministic state/effect tracking (`EFFECT_*`) and JSON/Markdown audit reports per CI run |

---

## 3. Repository Structure

| Path | Description |
| :--- | :--- |
| [`architecture.c4`](architecture.c4) | Interactive multi-level C4 model (Levels 1 to 3H, DE/EN enterprise terminology) published to GitHub Pages via [`deploy-pages.yml`](.github/workflows/deploy-pages.yml). |
| [`paper.typ`](paper.typ) / [`paper.pdf`](paper.pdf) | Technical architecture paper extending *More & Zhang (2026)* to regulated European P&C insurance on Azure & Foundry. |
| [`blueprint/executive-blueprint.typ`](blueprint/executive-blueprint.typ) / [`.pdf`](blueprint/executive-blueprint.pdf) | 6-page bilingual executive briefing (EN pp. 1–3, DE pp. 4–6) with embedded architecture SVGs (`diagrams/`). |
| [`docs/compliance-and-threat-matrix.md`](docs/compliance-and-threat-matrix.md) | Unified 4-layer Compliance & Threat Matrix mapping Terraform, OPA, Azure Policy, Agent controls, and PyRIT tests to EU regulations & OWASP/ATLAS. |
| [`infra/`](infra/README.md) | Modular Terraform landing zone (`modules/`, `environments/eu-prod/`), OPA/Conftest policies (`policies/opa/`), negative fixture, and ADRs (`ADR-001`..`ADR-003`). |
| [`agent-security-gate/`](agent-security-gate/README.md) | Hardened FastAPI/FastMCP claims & fraud-ring triage agent (`demo_agent/`), non-root `Dockerfile`, Microsoft PyRIT red-teaming gate (`redteam/`), threat model, and pytest suite. |
| [`.github/workflows/`](.github/workflows/) | Three path-filtered CI/CD pipelines: LikeC4 Pages, Infrastructure Compliance CI, and PyRIT AI Security Gate. |

---

## 4. Quickstart (0 EUR Local Verification)

All three pillars can be verified locally without cloud spend:

### Pillar 1 — Interactive LikeC4 Architecture Model
```bash
npm install
npm run validate
npm run dev        # opens http://localhost:5173
```

### Pillar 2 — Sovereign Landing Zone (OPA, Conftest & Terraform Mock Tests)
```bash
cd infra
opa test policies/opa -v
conftest test examples/non-compliant-pr/plan-fixture.json -p policies/opa --output table  # expects 6 violations

cd environments/eu-prod
terraform init -backend=false
terraform validate
terraform test
```

### Pillar 3 — Hardened Claims Agent, Fraud-Ring Eval & PyRIT Red-Teaming Gate
```bash
cd agent-security-gate
python -m venv .venv && .venv/bin/pip install -e ".[dev,mcp]"   # Windows: .venv\Scripts\pip
pytest -q
python -m demo_agent.eval_fraud_graph

# Run hardened agent + PyRIT CI gate (expect 0% ASR, 100% benign pass rate)
GUARDRAILS_ENABLED=true BACKEND=mock uvicorn demo_agent.app:app --port 8000 &
python -m redteam.run_pyrit_gate --label hardened --max-asr 0 --min-benign 95
```

### Connecting the Agent (`agent-security-gate/`) to the Landing Zone (`infra/`)
Build [`agent-security-gate/Dockerfile`](agent-security-gate/Dockerfile) and configure it via [`agent-security-gate/.env.foundry.example`](agent-security-gate/.env.foundry.example) to wire the triage agent inside `snet-app` to either the **APIM AI Gateway** (`terraform output -raw gateway_url`, with department token limits and chargeback) or directly to **Microsoft Foundry** using keyless Microsoft Entra ID authentication (`LLM_AUTH=entra` via `DefaultAzureCredential`).

---

## 5. Verification Status & Honest Limits

- **Architecture Blueprint:** LikeC4 model validates and deploys automatically to GitHub Pages; Typst sources (`paper.typ`, `blueprint/executive-blueprint.typ`) compile to PDF.
- **Infrastructure (`infra/`):** Passes `terraform validate`, `terraform test` (10 runs across root and modules), OPA unit tests, and the 6-violation Conftest negative proof in CI. It has **not** yet been applied against a live Azure subscription; preview Foundry properties (`network_injection`, capability hosts) are verified against the provider schema only.
- **Agent & PyRIT Gate (`agent-security-gate/`):** Passes unit tests, temporal fraud-graph evaluation (synthetic seed=42 dataset), and deterministic PyRIT CI runs (`mock` worst-case: `vulnerable` 100% ASR blocked vs. `hardened` 0% ASR pass). Validated live on 2026-12-14 against two model families on Microsoft Foundry EU (`BACKEND=llm`, `--judge`, 4-turn `--crescendo`): `DeepSeek-V4` (**5.3% → 0.0% ASR**, blocking a real `ATK-11` LLM08 secret leak) and `gpt-5.6-luna` (**0/19 ASR**), both at **100.0% benign pass rate (11/11)**.

---

## 6. Reference

Conceptual domain inspiration: *More, V., & Zhang, J. (2026). AI Agent-Driven Insurance Platform: A Multi-Agent Architecture for Intelligent, Deterministic, and Auditable Insurance Processing. DIGITAL 2026, IARIA.*
