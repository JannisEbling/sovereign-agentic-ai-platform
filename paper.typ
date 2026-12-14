// ============================================================================
// Enterprise Agentic Claims Architecture Paper (Extending More & Zhang, 2026)
// Based on architecture.c4 & executive-blueprint.typ
// Ready to compile with Tinymist / Typst 0.12+ / https://typst.app
// ============================================================================

#set page(
  paper: "a4",
  margin: (x: 1.55cm, y: 1.55cm),
  numbering: "1",
  footer: context [
    #set text(size: 7.8pt, fill: gray)
    #if counter(page).get().first() > 1 [
      J. Ebling — Regulated Enterprise Multi-Agent Claims Architecture on Microsoft Azure
      #h(1fr)
      Page #counter(page).display()
    ]
  ]
)

#set text(
  font: "New Computer Modern",
  size: 9.15pt,
  lang: "en"
)

#set par(
  justify: true,
  leading: 0.54em,
  first-line-indent: 0em,
  spacing: 0.60em
)

#set place(clearance: 0.65em)
#show figure.caption: set text(size: 8.2pt)

#set heading(numbering: "I.A.")
#show heading: it => {
  set text(weight: "bold", fill: black)
  if it.level == 1 {
    v(0.58em)
    set text(size: 10.4pt)
    block(it)
    v(0.20em)
  } else {
    v(0.40em)
    set text(size: 9.5pt)
    block(it)
    v(0.14em)
  }
}

// ============================================================================
// TITLE & AUTHOR BLOCK (Single Column)
// ============================================================================

#align(center)[
  #set par(justify: false)
  #text(size: 13.6pt, weight: "bold")[
    From Conceptual Multi-Agent Claims to Regulated Enterprise Reality: \
    A Privacy-Preserving, Version-Safe, and Auditable Architecture on Microsoft Azure
  ]
  #v(0.38em)
  #text(size: 10.0pt, weight: "medium")[
    Jannis Ebling#super[1]
  ]
  #v(0.12em)
  #text(size: 8.1pt, style: "italic", fill: rgb("#444444"))[
    #super[1]AI Solution Architect — Düsseldorf, Germany \
    Contact: #link("mailto:jannis.ebling@outlook.de")[jannis.ebling\@outlook.de] |
    Interactive C4 Model: #link("https://jannisebling.github.io/sovereign-agentic-ai-platform/")[jannisebling.github.io/sovereign-agentic-ai-platform] |
    Repository: #link("https://github.com/JannisEbling/sovereign-agentic-ai-platform")[github.com/JannisEbling/sovereign-agentic-ai-platform]
  ]
  #v(0.42em)
]

// Abstract Box
#block(
  fill: rgb("#f7f8fa"),
  inset: 7.5pt,
  radius: 3pt,
  stroke: (left: 2pt + rgb("#0369a1")),
  width: 100%,
)[
  #text(weight: "bold", size: 8.7pt)[Abstract — ]
  #text(size: 8.35pt)[
    Recent proposals for AI agent-driven insurance platforms, particularly More and Zhang (2026), show how multi-agent workflows paired with a deterministic rules engine can replace rigid legacy claims systems. However, putting such a design into production for a European property and casualty (P&C) insurer exposes practical engineering gaps around data privacy, historical contract versions, GDPR limits on automated rejections, database load during rule simulations, prompt injection in uploaded documents, and network isolation. This paper extends the conceptual model of More and Zhang into a concrete, private-network reference architecture built on Microsoft Azure, Microsoft Foundry, and Azure Databricks. The design introduces five core mechanisms: (1) early personal-data tokenization at intake backed by an isolated Cosmos DB vault that language models cannot read; (2) strict binding of each claim to the policy wording active when the contract was signed (`AvbVersionId`), enforced across both hybrid search and a versioned rules repository; (3) a code-level circuit breaker that permits automatic payouts for clear claims but blocks automatic rejections, routing complex cases through two distinct human-in-the-loop (HITL) paths; (4) automated Z3 logic-conflict checks paired with historical backtesting across 500,000+ claims in Azure Databricks and graph-based fraud-ring detection; and (5) self-hosted Langfuse monitoring behind an OpenTelemetry privacy filter.
  ]
]

#v(0.2em)
#text(size: 8.0pt)[
  *Keywords:* Multi-Agent Systems, Insurance Claims Automation, Microsoft Foundry, Data Privacy, Hybrid RAG, Circuit Breaker, EU AI Act, DORA, GDPR Art. 22.
]
#v(0.42em)

// ============================================================================
// MAIN BODY (Two-Column IEEE / IARIA Style)
// ============================================================================

#show: columns.with(2, gutter: 0.52cm)

= Introduction

Property and casualty (P&C) insurers face a constant trade-off: they need to cut claims leakage and organized fraud [2] while settling routine claims faster [3], [6] under strict financial supervision. Most legacy claims systems still depend on rigid workflow queues, siloed Policy Administration Systems (PAS), and hard-coded rules engines that take weeks of developer effort to update [1], [4]. Industry studies consistently point to multi-agent workflows as a practical way to modernize core insurance IT and raise straight-through processing (STP) rates [4], [5].

To address these limits, More and Zhang [1] introduced an _AI Agent-Driven Insurance Platform_ built around three ideas: (1) writing business rules in plain language and compiling them into a typed Domain-Specific Language (DSL), (2) coordinating specialized agents across the claims process, and (3) running all payout math inside a deterministic Rules Runtime.

While [1] lays out a clear conceptual structure, building this system for a European insurer regulated under the *EU AI Act* [7], *GDPR* (Articles 22 and 25) [8], *DORA* [9], *BaFin VAIT* [10], and *Solvency II* [11] raises several day-to-day engineering questions that prompts alone cannot solve:
+ *Privacy vs. Payment Execution:* If personal data (names, IBANs, license plates) is stripped out before language models see the claim, how do downstream services send a SEPA bank transfer or print a settlement letter?
+ *Matching Claims to Historical Contract Terms:* When a customer files a claim in 2026 on a policy signed in 2021, how do we stop vector search and rules engines from accidentally applying 2026 policy terms?
+ *One-Way Automation:* How do we guarantee in code that an AI agent never rejects a claim on its own, and never alters a human adjuster's final decision?
+ *Simulating Rules Without Slowing Live Claims:* How can analysts test a new rule against 500,000 past claims without overloading the operational database?
+ *Untrusted Documents & Telemetry Leaks:* How do we stop prompt-injection text hidden inside uploaded PDFs, and how do we keep personal data out of monitoring logs?

This paper answers these questions by extending the baseline architecture of [1] into a fully specified cloud blueprint on Microsoft Azure (`azure_vnet`). We detail the network layout, database schemas, privacy boundaries, internal review loops, and operational trade-offs required for production use.

#figure(
  placement: bottom,
  scope: "parent",
  image("diagrams/level1-overview-en.svg", width: 96%),
  caption: [End-to-end Azure reference architecture (Level 1 overview), showing the private VNet boundary, the four operational claims stages, decoupled Databricks analytics, the deterministic calculation engine, 4-eyes policy management, and human-in-the-loop governance.]
)

= Baseline Analysis and Architectural Extensions

More and Zhang [1] divide their conceptual platform into an Ingestion Layer, Orchestration Layer, Agent Layer (Intake, OCR, Classification, Coverage, Fraud, Adjudication, Financial, Communications), Empowerment Layer (NL-to-DSL), and Governance Layer (Circuit Breaker and HITL). While [1] includes a high-level Google Cloud sketch (`Fig. 4` in [1]), network isolation, database schemas, contract versioning, and post-escalation workflows are left open. Table 1 summarizes how our architecture extends [1] across seven areas.

#figure(
  placement: top,
  scope: "parent",
  table(
    columns: (1.05fr, 1.25fr, 1.9fr),
    inset: 3.6pt,
    align: (left, left, left),
    stroke: 0.45pt + rgb("#cbd5e1"),
    fill: (x, y) => if y == 0 { rgb("#0f172a") } else if calc.odd(y) { rgb("#f8fafc") } else { white },
    table.header(
      text(fill: white, weight: "bold", size: 7.7pt)[Area],
      text(fill: white, weight: "bold", size: 7.7pt)[More & Zhang (2026) Baseline],
      text(fill: white, weight: "bold", size: 7.7pt)[Extended Enterprise Architecture (Ours)]
    ),
    [*1. Personal Data (PII)*],
    [General runtime PII/PHI filtering in safety layers and logs.],
    [Early tokenization at intake (`Azure AI Language`) + isolated Cosmos DB `pii_token_vault` blocked for LLMs; real data resolved only at payment/letter output or adjuster UI.],

    [*2. Contract Versioning*],
    [Generic Vector Search and Policy Store without contract-date binding.],
    [Hard binding of `AvbVersionId` at `ContractCreatedAt` in `pas-core` SQL; enforced via OData pre-filters in Azure AI Search (BM25 + HNSW + L2 Reranker) and the versioned rule repo.],

    [*3. HITL & Rejections*],
    [Single generic escalation box next to Execution Monitor.],
    [GDPR Art. 22 one-way lock (auto-payouts allowed; auto-rejections blocked) + two exit paths: Path 1 (OCR fix & resume AI) vs. Path 2 (`direct_hitl_executor` bypassing AI).],

    [*4. Rule Verification*],
    [Conceptual NL-to-DSL conflict checks and simulation on the claim store.],
    [Formal *Z3 SMT Solver* conflict proofs + Zero-ETL mirroring into *Azure Databricks* (Unity Catalog) for Spark/Photon backtesting across 500,000+ claims with zero OLTP load.],

    [*5. Fraud & Safety*],
    [Single-claim fraud rules, ML scores, and plan validation.],
    [Internal Generator-Critic loops (`comm_critic`, `coding_critic`), 4-point Foundry Guardrails (Spotlighting), and *GraphFrames* fraud-ring scoring (under 50 ms) in Databricks.],

    [*6. Monitoring & Evals*],
    [Conceptual audit logs and generic telemetry feedback loops.],
    [Self-hosted *Langfuse* behind an *OTel PII Guard*, continuous RAG and agent evaluations (`Relevance`, `Groundedness`, `NDCG@3`, `Tool Accuracy`), and HITL Golden Datasets.],

    [*7. Regulatory Scope*],
    [US focus (HIPAA, SOC2, state DOI); high-level GCP sketch.],
    [Built for EU rules (EU AI Act Art. 14, GDPR Art. 22/25, DORA/BaFin VAIT, Solvency II) with Private Link isolation, WORM archive, and EU Data Boundary residency.]
  ),
  caption: [Comparison between the conceptual framework of More and Zhang (2026) and our extended enterprise architecture.]
)

= Network Isolation and Privacy-Safe Intake

== Private Cloud Perimeter
Rather than calling public AI endpoints over the open internet, all compute services, queues, and databases run inside an isolated Azure Spoke Virtual Network (`10.10.0.0/16`, segmented into `snet-pe`, `snet-agent`, `snet-apim`, and `snet-app`) protected by Network Security Groups and Azure Firewall egress rules (Fig. 1). Every storage account, Event Hub, Service Bus, Foundry workspace, and self-hosted Langfuse server disables public network access (`publicNetworkAccess: Disabled`) and connects only through *Azure Private Link*. Services authenticate to each other using Entra ID *Managed Identities* without static API keys, and all data at rest is encrypted with Customer-Managed Keys (CMK) in Azure Key Vault HSM inside the EU Data Boundary.

== Multimodal Extraction and the Isolated PII Vault
To stay online during severe weather events (a core DORA requirement), incoming claims from web portals, mobile apps, email, and phone lines pass through `Azure Front Door (WAF) & APIM AI Gateway` into an `Azure Event Hub` with a 7-day buffer and Dead-Letter Queue. The `Input Modality Router` first saves every raw file in `Azure Blob: raw-artifacts` under immutable Write-Once-Read-Many (WORM) retention before calling specialized extraction services (Fig. 2):
- *Documents & Bundled PDFs:* `Content Understanding` automatically splits multi-part PDFs (such as a single scan containing a repair invoice, ID card, and police report) and records exact page coordinates `D(page, x1, y1, ...)` for every field. `Document Intelligence` extracts structured invoice tables, signatures, and cell-level confidence scores.
- *Telephony & Voice:* `Azure Speech` transcribes phone claims with speaker separation and a custom list of insurance terms.
- *Damage Photos:* `Azure Vision & Face` identifies damaged vehicle or building parts while blurring bystander faces for GDPR compliance and running optional face liveness checks.
- *Medical & Foreign Documents:* `Azure AI Language` converts medical reports for bodily injury claims into structured *HL7 FHIR v4.0.1* bundles (distinguishing past conditions from acute injuries), while `Azure AI Translator` translates foreign invoices without breaking table layouts.

Before any extracted text is saved for the agents, `Azure AI Language PII Detection` replaces over 50 types of personal data (names, addresses, `<PII:IBAN_1>`, `<PII:VIN_1>`, license plates) with neutral tokens. The real values are written only to Cosmos DB's `pii_token_vault` (protected by CMK encryption and automatic GDPR deletion timers), while the anonymized claim facts and bounding boxes are saved as `canonical-claim.json` in `Azure Blob: extracted-state`. Language models never have read access to `pii_token_vault`.

#figure(
  placement: bottom,
  scope: "parent",
  image("diagrams/ingestion-workflow-en.svg", width: 96%),
  caption: [Document intake, multimodal extraction, and the privacy split separating the locked `pii_token_vault` from the anonymized claim file.]
)

= Contract-Bound Classification, Multi-Agent Orchestration, and Critic Loops

== Claim Setup and Historical `AvbVersionId` Binding
After extraction, an entry check verifies overall OCR readability. Documents scoring below `0.80` go straight to a human adjuster to confirm the unreadable fields. Claims that were not pre-classified in the web portal are categorized by `Microsoft-Decision-1`, which outputs a calibrated claim type (e.g., `AUTO_GLASS`, `WATER_DAMAGE`), a severity rating (0–3), and a binary flag for bodily injury or legal threats.

Next, the deterministic `pas_claim_creator` service queries `Azure SQL: pas-core` (`dbo.Policies`) to verify active coverage on the loss date and looks up the exact policy-wording version (`AvbVersionId`, such as `AVB-KFZ-2021-V1`) that applied on `ContractCreatedAt`. It creates the claim record in SQL and initializes the operational dossier in Cosmos DB (`claim_dossiers`) before placing the job on `Azure Service Bus` (`session_enabled: claimId`).

== Version-Filtered Hybrid Search (`Azure AI Search`)
In P&C insurance, pulling a clause from the wrong tariff year makes a settlement letter legally invalid. Our `policy-knowledge-idx` knowledge base prevents version mix-ups through a three-step retrieval pipeline:
+ *Layout-Aware Chunking & Compression:* A layout skill splits policy PDFs along section (`§`) and table boundaries so tariff tables are never cut in half. Chunks are embedded with `text-embedding-3-large` (3,072 dimensions), compressed 4x using 8-bit Scalar Quantization (SQ8), and indexed in HNSW graphs [12].
+ *Pre-Filtered Hybrid Search:* Every search query applies a strict OData `preFilter` (`avbVersionId eq '<BoundVersion>' and productLine eq '<ClaimType>'`) *before* running parallel German keyword search (BM25 with compound-word splitting) and vector search.
+ *RRF & Cross-Encoder Reranking:* The top 50 keyword and vector hits are merged via Reciprocal Rank Fusion (RRF, `k = 60`) [13] and rescored by an L2 semantic cross-encoder (requiring a score `>= 2.2`), returning exact quotes for settlement letters.

== Segregated Agents, Guardrails, and Stateful Pause/Resume
In our implementation, the `Magentic Claims Orchestrator` and its five sub-agents run in isolated *Microsoft Foundry Agent Service* sandboxes. Each agent has its own *Entra Agent Identity* and only the specific Model Context Protocol (MCP) tools it needs (Fig. 3). At the start of a run, the `Playbook Loader` fetches the document checklist and system prompts for that claim type from Langfuse.

Because customers often submit claims with missing paperwork (for example, a water damage report without a plumber's invoice), workflows cannot simply block an active thread. When the `Customer Communication Agent` requests missing items on the checklist, the orchestrator saves its state to Cosmos DB (`claim_dossiers`) and releases compute resources. Once the customer uploads the missing file days later, the Service Bus session (`claimId`) wakes the orchestrator at the exact step where it paused.

To block indirect prompt injections hidden in uploaded PDFs, *Foundry Guardrails* check inputs and tool outputs at four points (`User Input`, `Tool Call`, `Tool Response`, `Output`) using Spotlighting and groundedness checks. In addition, two agents use an internal *Generator-Critic* loop before taking action:
- *Customer Communication Agent (`comm_critic`):* Checks document completeness and drafts Explanation of Benefits (EOB) letters. Its internal `comm_critic` verifies every policy quote and amount before `tool_gen_eob` resolves the customer's name and address from `pii_token_vault`.
- *Coverage & Benefits Agent:* Checks whether the reported cause of loss matches the clauses of the contract's `AvbVersionId` in AI Search and records the relevant coverage facts. It never calculates euro payouts.
- *Fraud & Risk Agent:* Checks photo hashes and EXIF data in `blob_raw` for duplicate images across past claims, reviews claim history in SQL, and calls an *Azure Databricks Mosaic AI* endpoint for fraud-ring scoring.
- *Adjudication & Pricing Agent (`coding_critic`):* Maps free-text invoice lines to standardized repair tariff codes, verifies the mapping through `coding_critic`, and sends a typed `RulesEvaluationRequest` to the `Deterministic Rules Runtime`.
- *Financial & Settlement Agent:* Runs only on clear Straight-Through Processing (STP) approvals. It resolves `<PII:IBAN_1>` via `pii_token_vault`, triggers the SEPA transfer in SAP/ERP, and closes the dossier.

#figure(
  placement: top,
  scope: "parent",
  image("diagrams/multi-agent-system-en.svg", width: 96%),
  caption: [Multi-agent orchestration showing 1:1 system access boundaries, internal review critics, and safety guardrail handovers.]
)

= One-Way Circuit Breaker and Dual-Path HITL Governance

More and Zhang [1] define confidence thresholds for human review, and Zhang [14] outlines governance principles for autonomous agents, but [1] does not specify what happens *after* a case is escalated. Under *GDPR Art. 22*, companies cannot subject customers to purely automated decisions that have negative legal or financial effects [8]. Likewise, *EU AI Act Art. 14* requires meaningful human oversight [7].

We enforce this at the code level using a *Deterministic Circuit Breaker Middleware* and two separate human-in-the-loop (HITL) resolution paths (Fig. 4):
+ *One-Way Automation Lock:* Clear, positive settlements within policy limits can be paid out automatically (STP), but *automated claim rejections are blocked in code*. Any potential denial, elevated fraud score, bodily injury flag, unreadable scan, or payout above the STP limit immediately stops the agent workflow and logs the reason to Langfuse.
+ *Adjuster Workbench with Source Highlighting:* The `AI Summary & Document Highlighting Compiler` combines the agent's summary with the saved page coordinates `` `D(page, x1, y1, ...)` `` into `hitl_escalations`. In the `Specialist Adjuster Workbench App`, the human adjuster sees the de-tokenized customer details next to clickable color highlights directly inside the original WORM PDF.
+ *Two Separate Resolution Paths:*
  - *Path 1 (Mid-Flight OCR Correction):* Used only when `EXTRACTION_LOW_CONFIDENCE` triggered the pause. The adjuster fixes the misread number or date in `extracted-state` and clicks resume, handing the clean data back to the `Magentic Orchestrator`.
  - *Path 2 (Final Specialist Decision):* Used for substantive escalations (`TERMINAL_DECISION`: denials, fraud suspicion, bodily injury, or high payouts). Once the adjuster approves, reduces, or denies the claim, the decision goes to the deterministic `direct_hitl_executor`, *completely bypassing all AI agents*. SAP payouts, database status updates (`SETTLED` / `DENIED`), and legal decision letters are executed directly by standard code so an LLM can never alter a human specialist's ruling.

#figure(
  placement: top,
  scope: "parent",
  image("diagrams/hitl-circuit-breaker-en.svg", width: 96%),
  caption: [One-way GDPR Art. 22 Circuit Breaker, bounding-box source highlighting, and the split between Path 1 (OCR correction and AI resume) and Path 2 (direct execution bypassing AI).]
)

= Deterministic Calculation, Lakehouse Backtesting, and Operational Trade-Offs

== Concrete Calculation Walkthrough (`RulesEvaluationRequest`)
Language models are good at reading messy invoices, but they should never estimate payouts. All monetary math runs inside the `Deterministic Rules Runtime` against a `Unified Versioned Rule Repository` that holds both historical `CONTRACTUAL_AVB` rules and current `INTERNAL_POLICY` rules.

To see how this works in practice, consider claim `CLM-2026-9812` from our C4 model: a customer reports an `AUTO_GLASS` claim in March 2026 on policy `POL-2021-8812` (signed in May 2021 under `AVB-KFZ-2021-V1` with a €150 deductible). The uploaded workshop invoice totals €585.00 (€420.00 for windshield replacement at 2.5 labor hours, plus €165.00 for ADAS camera calibration). The `Adjudication Agent` maps these lines to standard tariff codes `GLAS_WINDSHIELD_REPL` and `ADAS_CAMERA_CALIB` and sends the structured request to the Rules Runtime:
1. The engine loads `AVB-2021-GLAS-01` (contractual rule from 2021), which caps hourly glass labor at €140/h, deducting €30.00 (`eligibleAmount = €555.00`).
2. It then applies `CORP-PARTNER-BONUS-04` (an internal company rule v3.2), which cuts the customer's €150 deductible in half (`-€75.00`) because they used a certified partner workshop.
3. The engine returns an exact, reproducible `finalNetPayout` of *€480.00* along with the list of applied rule IDs for the settlement letter.

== 4-Eyes Rule Governance and Z3 Verification
When actuaries or business analysts update rules, every change goes through a 4-stage pipeline before reaching production (Fig. 5A):
+ *Dual Intake:* Legal uploads new AVB PDFs, while business analysts write internal operational rules in plain language in the Rule Studio.
+ *DSL Generation:* The `Rule Authoring Agent` translates the text into typed YAML-DSL code and generates boundary unit tests.
+ *Z3 Conflict Check & Databricks Backtesting:* The `conflict_simulator` uses the *Z3 SMT Solver* [15] to mathematically check that the new rule does not contradict existing rules, and then triggers a distributed *Spark & Photon* backtest in Azure Databricks across *500,000+ historical claims* to calculate the exact financial and STP impact [16].
+ *4-Eyes Sign-Off:* An independent Risk & Governance Manager reviews the code diff, Z3 proof, and reserve impact in the Approval Portal before deployment.

#figure(
  placement: bottom,
  scope: "parent",
  image("diagrams/governance-lakehouse-en.svg", width: 96%),
  caption: [4-eyes policy management with Z3 conflict checks, Zero-ETL Azure Databricks Lakehouse (500k+ claim backtesting and GraphFrames fraud rings), and self-hosted Langfuse evaluation.]
)

== Decoupled Lakehouse, Fraud Graphs, and Langfuse Evals
Running 500,000-claim simulations or multi-claim graph queries on live Cosmos DB and SQL databases would slow down daily claims processing. Instead, pseudonymized `claim_dossiers` and PAS claim tables are mirrored via *Zero-ETL Change Data Feed (CDF/CDC)* into *Azure Databricks* under *Unity Catalog* governance, strictly excluding `pii_token_vault` (Fig. 5B). Beyond Photon backtesting and *Solvency II* [11] loss triangles, Databricks runs *Spark GraphFrames* (PageRank, Connected Components, Triangle Count) to spot organized fraud rings [2] across shared workshops, appraisers, and claimant tokens, serving real-time risk scores (`< 50` ms) to the `Fraud Agent`.

For AI monitoring, *Self-Hosted Langfuse* runs inside the private VNet behind an *OpenTelemetry PII Guard* (`otel_pii_gateway`) that strips any remaining personal data from free-text traces. The `Evaluation Engine` scores sampled traces against RAG and agent metrics (`Relevance`, `Groundedness`, `NDCG@3`, `Tool Call Accuracy`) and turns human HITL overrides into Golden Datasets for prompt tuning.

== Engineering Trade-Offs and Practical Limitations
Deploying this architecture involves three deliberate engineering trade-offs:
- *Latency vs. Verification Depth:* Running PII tokenization, hybrid search reranking, and internal Generator-Critic loops adds roughly 2–4 seconds per agent turn. While unsuitable for synchronous phone chat, this overhead is negligible in asynchronous back-office claims processing and prevents costly payout or citation errors.
- *Cost Management via Model Routing:* Running frontier models for every step is expensive. Our Foundry setup uses a `Model Router` that sends complex orchestration, coverage matching, and critic checks to high-reasoning models (`router-frontier`) while routing routine tool formatting to smaller models (`router-balanced`), paired with prompt caching for repeated AVB clauses.
- *Initial Escalation Tuning:* Because the Circuit Breaker blocks all automated rejections, early deployments see higher HITL queue volumes until confidence thresholds and tariff mappings are refined through the Langfuse Golden Dataset loop.

= Regulatory Compliance Mapping

Table 2 maps the technical controls of our architecture to the statutory mandates of the four primary European regulatory frameworks governing insurance AI systems. Rather than treating compliance as an external audit checklist, each statutory duty is enforced by an architectural boundary—ensuring that privacy, human oversight, operational resilience, and actuarial reproducibility hold even if an individual language model hallucinates.

#figure(
  placement: top,
  scope: "parent",
  table(
    columns: (0.95fr, 1.25fr, 2.0fr),
    inset: 4.0pt,
    align: (left, left, left),
    stroke: 0.45pt + rgb("#cbd5e1"),
    fill: (x, y) => if y == 0 { rgb("#1e293b") } else if calc.odd(y) { rgb("#f8fafc") } else { white },
    table.header(
      text(fill: white, weight: "bold", size: 7.8pt)[Regulation],
      text(fill: white, weight: "bold", size: 7.8pt)[Core Requirement],
      text(fill: white, weight: "bold", size: 7.8pt)[Architectural Control in Our Blueprint]
    ),
    [*EU AI Act* [7]],
    [Human oversight (Art. 14), transparency, protection against manipulation.],
    [Hard Circuit Breaker before high-risk actions, `D(page,x1,y1..)` bounding-box highlights in WORM PDFs, Spotlighting shields, and Langfuse OTel audit logs.],

    [*GDPR* [8]],
    [Ban on automated adverse decisions (Art. 22) & privacy-by-design (Art. 25).],
    [Code block on automated rejections (`direct_hitl_executor`), early tokenization (`pii_token_vault`), bystander face blurring, and EU residency with Zero Data Retention.],

    [*DORA & BaFin VAIT* [9], [10]],
    [ICT operational resilience, network security, and change control.],
    [Private Spoke VNet (`Private Link`, CMK), Event Hub / Service Bus storm-surge buffering, Z3 conflict proofs, and mandatory 4-eyes approval portal.],

    [*Solvency II* [11]],
    [Contract-accurate settlement, data lineage, and valid IBNR reserves.],
    [Immutable `AvbVersionId` binding at contract inception, zero-AI deterministic Rules Runtime, and Unity Catalog Time-Travel loss triangles in Databricks.]
  ),
  caption: [Mapping of concrete architectural controls to European regulatory requirements.]
)

= Conclusion

More and Zhang [1] showed how separating business rules from legacy workflows through multi-agent orchestration and a deterministic rules runtime can modernize insurance claims processing. By extending their conceptual model onto an isolated Microsoft Azure, Microsoft Foundry, and Azure Databricks stack, this paper addresses the practical privacy, versioning, scale, and regulatory challenges of European P&C insurance. Early PII tokenization with an isolated vault, contract-inception `AvbVersionId` binding across hybrid search and rules, a one-way GDPR Art. 22 circuit breaker with two HITL resolution paths, Z3 rule verification with 500,000-claim Databricks backtesting, and privacy-filtered Langfuse evaluations provide a practical blueprint for auditable claims automation. The interactive multi-level LikeC4 model and bilingual executive briefings are publicly available in the companion repository [17].

= References

#set text(size: 7.9pt)
#set par(hanging-indent: 1.4em, first-line-indent: 0em, spacing: 0.42em, leading: 0.45em)

[1] V. More and J. Zhang, "AI Agent-Driven Insurance Platform: A Multi-Agent Architecture for Intelligent, Deterministic, and Auditable Insurance Processing," in _DIGITAL 2026: Advances on Societal Digital Transformation_, IARIA, pp. 45–55, 2026, ISBN: 978-1-68558-400-9.

[2] Coalition Against Insurance Fraud, "The Impact of Insurance Fraud," Coalition Against Insurance Fraud, Washington, DC, 2025.

[3] Verisk Analytics, "The State of Auto Insurance Claims," Verisk Analytics, Jersey City, NJ, 2025.

[4] BCG, "Agentic AI Can Power Core Insurance IT Modernization," Boston Consulting Group, Jan. 12, 2026.

[5] McKinsey & Company, "The Future of AI for the Insurance Industry," McKinsey & Company, Jul. 15, 2025.

[6] D. R. Kumar, "Automation in Claims Processing: Reducing Turnaround Time," in _Proc. Int. Conf. Business and Technology Innovation_, Jun. 2025.

[7] European Parliament and Council, "Regulation (EU) 2024/1689 laying down harmonised rules on artificial intelligence (Artificial Intelligence Act)," _Official Journal of the European Union_, Jul. 2024.

[8] European Parliament and Council, "Regulation (EU) 2016/679 on the protection of natural persons with regard to the processing of personal data (General Data Protection Regulation — GDPR)," _Official Journal of the European Union_, May 2016.

[9] European Parliament and Council, "Regulation (EU) 2022/2554 on digital operational resilience for the financial sector (DORA)," _Official Journal of the European Union_, Dec. 2022.

[10] BaFin (Federal Financial Supervisory Authority), "Supervisory Requirements for IT in Insurance Undertakings (VAIT), Circular 10/2018 (VA)," rev. Mar. 2022 (superseded Jan. 2025 by DORA implementation guidance).

[11] European Parliament and Council, "Directive 2009/138/EC on the taking-up and pursuit of the business of Insurance and Reinsurance (Solvency II)," _Official Journal of the European Union_, Nov. 2009.

[12] Y. A. Malkov and D. A. Yashunin, "Efficient and Robust Approximate Nearest Neighbor Search Using Hierarchical Navigable Small World Graphs," _IEEE Trans. Pattern Anal. Mach. Intell._, vol. 42, no. 4, pp. 824–836, Apr. 2020, doi: 10.1109/TPAMI.2018.2889473.

[13] G. V. Cormack, C. L. A. Clarke, and S. Buettcher, "Reciprocal rank fusion outperforms condorcet and individual rank learning methods," in _Proc. 32nd Int. ACM SIGIR Conf. (SIGIR '09)_, pp. 758–759, ACM, 2009, doi: 10.1145/1571941.1572114.

[14] J. Zhang, "Treat AI as Human (TAAH): A Governance Framework for Autonomous Agent Systems Based on Institutional Wisdom from Human Societies," Medium, 2026.

[15] L. de Moura and N. Bjørner, "Z3: An Efficient SMT Solver," in _Tools and Algorithms for the Construction and Analysis of Systems (TACAS 2008)_, LNCS vol. 4963, pp. 337–340, Springer, 2008, doi: 10.1007/978-3-540-78800-3_24.

[16] BCG, "To Win with AI, Insurers Must Go Beyond the Algorithm," Boston Consulting Group, Oct. 28, 2025.

[17] J. Ebling, "Sovereign & Red-Teamed Agentic AI Platform (Interactive LikeC4 Model, Sovereign Terraform/OPA Landing Zone & PyRIT Security Gate)," GitHub Repository, 2026. Available: https://github.com/JannisEbling/sovereign-agentic-ai-platform
