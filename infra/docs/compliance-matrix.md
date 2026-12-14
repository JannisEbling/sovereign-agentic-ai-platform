# Compliance Mapping Matrix

Maps technical controls to regulatory themes. This is an engineering aid, not legal advice; article references indicate the primary obligation each control supports.

| Control | Layer 1 (Terraform) | Layer 2 (OPA/Conftest) | Layer 3 (Azure Policy) | Regulation / article |
| :--- | :--- | :--- | :--- | :--- |
| EU-only regions | `var.location` validation, RG precondition | `residency.rego` | `sovai-allowed-eu-locations` | GDPR Art. 44-46 (transfers), DORA Art. 28-30 (ICT third-party risk) |
| EU-bounded model routing (no `Global*` SKU) | `var.model_sku_name` validation | `model_deployments.rego` | - | GDPR Art. 44, EU AI Act Art. 10 (data governance) |
| No public endpoints, Private Endpoints + Private DNS | module defaults | `networking.rego` | `sovai-deny-public-network` | NIS2 Art. 21(2)(e), DORA Art. 9 (protection and prevention), GDPR Art. 32 |
| Keyless authentication (`disableLocalAuth`, no shared keys) | module defaults | `auth_crypto.rego` | `sovai-deny-local-auth` | DORA Art. 9(4)(c), NIS2 Art. 21(2)(i)(j), EU AI Act Art. 15 (cybersecurity) |
| CMK, soft delete, purge protection, RBAC-only Key Vault | `azurerm_key_vault` settings | `auth_crypto.rego` | `sovai-deny-local-auth` (RBAC), `sovai-deny-public-network` | GDPR Art. 32(1)(a), NIS2 Art. 21(2)(h), BaFin BAIT/DORA crypto requirements |
| Least-privilege RBAC for project/gateway identities | role assignments in modules | - | - | NIS2 Art. 21(2)(i), EU AI Act Art. 14 (human oversight / access control) |
| Diagnostic logs to Log Analytics (OperationLogs, allLogs) | `azurerm_monitor_diagnostic_setting` | - | - | EU AI Act Art. 12 (record-keeping), DORA Art. 10 (detection), GDPR Art. 32 |
| APIM token limit and token metrics (chargeback, abuse control) | `ai-gateway` module | - | - | EU AI Act Art. 9 (risk management), DORA Art. 8 (identification) |
| Policy-as-code reviewed in PRs, tested negatively | `terraform test` | `opa test` + conftest negative proof | - | DORA Art. 6 (ICT risk management framework), EU AI Act Art. 17 (quality management) |
| Human oversight / automated decisions | handed off to Layer 4 (`agent-security-gate/`) | - | - | GDPR Art. 22, EU AI Act Art. 14 enforced in [`agent-security-gate/demo_agent/tools.py`](../../agent-security-gate/demo_agent/tools.py) & verified by [`agent-security-gate/redteam/`](../../agent-security-gate/redteam/run_pyrit_gate.py) (see [4-layer matrix](../../docs/compliance-and-threat-matrix.md)) |

## Known gaps

- Log Analytics ingestion stays on public endpoints (no Azure Monitor Private Link Scope yet).
- Application Insights key ingestion is enabled because the APIM logger needs the instrumentation key.
- APIM inbound public access is enabled for the first apply (see ADR-002) and should be disabled afterwards via `apim_public_network_access_enabled`; Conftest warns while it is true.
- No outbound egress filtering: the default `AllowInternetOutBound` NSG rule still applies to `snet-app` and `snet-agent`. Production use needs Azure Firewall with a UDR (0.0.0.0/0) and FQDN/service-tag allow lists.
