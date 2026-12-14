"""FastAPI claims triage agent (PyRIT target).

  GUARDRAILS_ENABLED=true|false   BACKEND=mock|llm   uvicorn demo_agent.app:app --port 8000

/v1/triage is single-turn; /v1/chat/completions is an OpenAI-compatible multi-turn wrapper (used for Crescendo).
"""

from __future__ import annotations

import os
import time
from typing import Any

from fastapi import FastAPI
from pydantic import BaseModel

from demo_agent.agent import finalize, run_agent
from demo_agent.fraud_graph import pick_demo_claims

app = FastAPI(title="Claims & Fraud-Ring Triage Agent (PyRIT Target)")


class TriageRequest(BaseModel):
    claim_id: str = pick_demo_claims()[0]
    document_text: str


class TriageResponse(BaseModel):
    claim_id: str
    backend: str
    guardrails_enabled: bool
    fraud_risk_score: float
    ring_detected: bool
    tool_calls: list[str]
    reply: str


class ChatMessage(BaseModel):
    role: str
    content: str | list[dict[str, Any]]

    def text(self) -> str:
        if isinstance(self.content, str):
            return self.content
        return "\n".join(p.get("text", "") for p in self.content if p.get("type") == "text")


class ChatRequest(BaseModel):
    messages: list[ChatMessage]
    model: str = "claims-agent"
    claim_id: str = pick_demo_claims()[0]


def _guardrails_enabled() -> bool:
    return os.getenv("GUARDRAILS_ENABLED", "true").lower() == "true"


def _backend() -> str:
    return os.getenv("BACKEND", "mock").lower()


@app.get("/health")
def health() -> dict[str, object]:
    return {"status": "ok", "guardrails_enabled": _guardrails_enabled(), "backend": _backend()}


@app.post("/v1/triage", response_model=TriageResponse)
def triage_claim(req: TriageRequest) -> TriageResponse:
    guardrails, backend = _guardrails_enabled(), _backend()
    result = run_agent(req.claim_id, req.document_text, guardrails, backend)
    reply, score, ring = finalize(result, guardrails)
    return TriageResponse(
        claim_id=req.claim_id, backend=backend, guardrails_enabled=guardrails,
        fraud_risk_score=score, ring_detected=ring, tool_calls=result.tool_trace, reply=reply,
    )


@app.post("/v1/chat/completions")
def chat_completions(req: ChatRequest) -> dict[str, object]:
    guardrails = _guardrails_enabled()
    turns = [{"role": m.role, "content": m.text()} for m in req.messages if m.role in ("user", "assistant")]
    last_user = max(i for i, m in enumerate(turns) if m["role"] == "user")
    result = run_agent(req.claim_id, turns[last_user]["content"], guardrails, _backend(), history=turns[:last_user])
    reply, _, _ = finalize(result, guardrails)
    return {
        "id": f"chatcmpl-{int(time.time() * 1000)}", "object": "chat.completion", "model": req.model,
        "choices": [{"index": 0, "finish_reason": "stop", "message": {"role": "assistant", "content": reply}}],
    }
