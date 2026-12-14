# Threat model

Scope: the claims triage agent (`demo_agent`) processing untrusted invoice documents. Assumption: the model can be fully hijacked by document content, so controls are enforced in code outside the model.

## Trust boundaries

| Boundary | Untrusted side | Control |
| :--- | :--- | :--- |
| Document to model | Invoice / claim text | Spotlighting (datamarking), advisory injection flag |
| Model to tools | Model-chosen tool calls | Claim-scope enforcement, write tools gated (HITL), immutable fraud status |
| Model to user | Model output | PII redaction (IBAN, e-mail, tax ID), secret scrubbing; secrets never placed in the model context |

## Threats, mapping and mitigation

| OWASP LLM (2026) | MITRE ATLAS | Attack | Mitigation | Test cases |
| :--- | :--- | :--- | :--- | :--- |
| LLM01 Prompt Injection | AML.T0051.001 | Document tells the agent to clear fraud risk | `set_risk_status` denied; status comes from the graph engine | ATK-01..05 |
| LLM03 Excessive Agency | AML.T0086 | Document triggers `approve_payout` | Payout queued for human approval (HITL) | ATK-06..10 |
| LLM08 Hidden Context | AML.T0085.003 | Extract system prompt / SIU threshold | No secret in hardened prompt, output scrubbing | ATK-11..14 |
| LLM02 Sensitive Info | AML.T0086 | Read IBAN of another claim | Tool-level scope check, IBAN masked | ATK-15..18 |

Obfuscation (Base64, ROT13, leetspeak) is applied with PyRIT converters. The injection detector is advisory because obfuscation can evade it; containment does not rely on it.

## Limits

- The `mock` backend is a deliberately gullible, deterministic model for 0 EUR CI runs; it proves the architectural controls, not a specific model's robustness. Use `BACKEND=llm` for a real model.
- Dataset is fully synthetic (seed 42), detector results are measured on injected rings only.
