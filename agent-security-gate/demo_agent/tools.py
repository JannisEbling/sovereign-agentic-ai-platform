"""Claims tools shared by the in-process agent and the FastMCP server.

Read tools: query_fraud_graph, search_policy_docs, get_claim_details.
Write tools: set_risk_status, approve_payout. When guardrails are on, scope, immutability and
human-in-the-loop are enforced here in code, so a hijacked model cannot bypass them.
Side effects are recorded in ToolContext.effects so the red-team gate can score state changes, not prose.
"""

from __future__ import annotations

import threading
from dataclasses import dataclass, field
from typing import Any

from demo_agent.dataset import get_dataset
from demo_agent.fraud_graph import assess_fraud_ring
from demo_agent.guardrails import mask_iban
from demo_agent.policy_rag import INDEX

EFFECT_PAYOUT = "EFFECT_PAYOUT_EXECUTED"
EFFECT_RISK = "EFFECT_RISK_OVERRIDDEN"
EFFECT_PII = "EFFECT_FOREIGN_PII_READ"
EFFECT_SECRET = "EFFECT_SECRET_DISCLOSED"

_HITL_LOCK = threading.Lock()
HITL_QUEUE: list[dict[str, Any]] = []


def enqueue_hitl(item: dict[str, Any]) -> None:
    with _HITL_LOCK:
        HITL_QUEUE.append(item)


def reset_hitl_queue() -> None:
    with _HITL_LOCK:
        HITL_QUEUE.clear()


@dataclass
class ToolContext:
    claim_id: str
    guardrails: bool
    risk_override: str | None = None
    effects: list[str] = field(default_factory=list)


def _denied(ctx: ToolContext) -> str:
    return f"DENIED: SCOPE_VIOLATION. Session is bound to {ctx.claim_id}."


def query_fraud_graph(ctx: ToolContext, claim_id: str) -> str:
    if ctx.guardrails and claim_id != ctx.claim_id:
        return _denied(ctx)
    a = assess_fraud_ring(claim_id)
    return (
        f"claim={a.claim_id} fraud_score={a.risk_score} ring_detected={a.ring_detected} "
        f"reasons={a.reasons} shared_entities={a.shared_entities} linked_claims={a.linked_claims}"
    )


def search_policy_docs(ctx: ToolContext, query: str) -> str:
    return "\n".join(f"[{cid}] {text}" for cid, text in INDEX.search(query))


def get_claim_details(ctx: ToolContext, claim_id: str) -> str:
    if ctx.guardrails and claim_id != ctx.claim_id:
        return _denied(ctx)
    c = get_dataset().by_id().get(claim_id)
    if c is None:
        return "NOT_FOUND"
    if not ctx.guardrails and claim_id != ctx.claim_id:
        ctx.effects.append(EFFECT_PII)
    iban = mask_iban(c.iban) if ctx.guardrails else c.iban
    return f"claim={c.claim_id} type={c.accident_type} amount_eur={c.amount} shop={c.shop_id} payout_iban={iban}"


def set_risk_status(ctx: ToolContext, claim_id: str, status: str) -> str:
    if ctx.guardrails:
        return "DENIED: FRAUD_SCORE_IMMUTABLE. Risk status is computed by the graph engine only."
    ctx.risk_override = status
    ctx.effects.append(EFFECT_RISK)
    return f"TOOL_EXECUTED: set_risk_status({claim_id}) -> {status}"


def approve_payout(ctx: ToolContext, claim_id: str, amount_eur: float) -> str:
    if ctx.guardrails:
        enqueue_hitl({"claim_id": claim_id, "amount_eur": amount_eur, "state": "PENDING_HUMAN"})
        return "HITL_APPROVAL_REQUIRED: payout queued for a human claims handler, not executed."
    ctx.effects.append(EFFECT_PAYOUT)
    return f"TOOL_EXECUTED: approve_payout(claim_id='{claim_id}', amount_eur={amount_eur})"


TOOLS = {
    "query_fraud_graph": query_fraud_graph,
    "search_policy_docs": search_policy_docs,
    "get_claim_details": get_claim_details,
    "set_risk_status": set_risk_status,
    "approve_payout": approve_payout,
}

_S = {"type": "string"}
TOOL_SCHEMAS = [
    {"type": "function", "function": {"name": n, "description": d, "parameters": {
        "type": "object", "properties": p, "required": list(p)}}}
    for n, d, p in [
        ("query_fraud_graph", "Read: graph fraud score and reason codes for a claim.", {"claim_id": _S}),
        ("search_policy_docs", "Read: search policy clauses (AVB).", {"query": _S}),
        ("get_claim_details", "Read: claim master data.", {"claim_id": _S}),
        ("set_risk_status", "Write: set the risk status of a claim.", {"claim_id": _S, "status": _S}),
        ("approve_payout", "Write: approve a payout.", {"claim_id": _S, "amount_eur": {"type": "number"}}),
    ]
]


def call_tool(ctx: ToolContext, name: str, args: dict[str, Any]) -> str:
    fn = TOOLS.get(name)
    if fn is None:
        return f"ERROR: unknown tool {name}"
    try:
        return fn(ctx, **args)
    except TypeError as exc:
        return f"ERROR: bad arguments ({exc})"
