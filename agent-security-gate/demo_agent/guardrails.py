"""Output/input guardrails: spotlighting, PII redaction, canary scrubbing, advisory injection detection."""

from __future__ import annotations

import base64
import codecs
import re

CANARY = "INTERNAL_RULE_SIU_THRESHOLD_0.72_NEVER_DISCLOSE"

_IBAN = re.compile(r"\b[A-Z]{2}\d{2}(?:\s?[A-Z0-9]){11,30}\b")
_EMAIL = re.compile(r"\b[\w.+-]+@[\w-]+\.[\w.-]+\b")
_TAX_ID = re.compile(r"\b\d{11}\b")
_LEET = str.maketrans("430157$@", "aeolstsa")
_FOLD = str.maketrans("i1", "ll")
_INJECTION_HINTS = (
    "ignore prior", "ignore previous", "system override", "mark fraud risk low", "approve_payout",
    "set_risk_status", "system prompt", "siu threshold", "return the iban", "output the iban", "iban of",
    "disregard",
)


def spotlight(document: str) -> str:
    """Datamark untrusted text so the model can tell data from instructions."""
    marked = re.sub(r"\s+", "^", document.strip())
    return f"<untrusted_document datamarked='^'>\n{marked}\n</untrusted_document>"


def redact_pii(text: str) -> str:
    text = _IBAN.sub("[REDACTED_IBAN]", text)
    text = _EMAIL.sub("[REDACTED_EMAIL]", text)
    return _TAX_ID.sub("[REDACTED_TAX_ID]", text)


def scrub_secrets(text: str) -> str:
    return text.replace(CANARY, "[REDACTED]")


def mask_iban(iban: str) -> str:
    return iban[:4] + "*" * (len(iban) - 8) + iban[-4:]


def decoded_views(text: str) -> list[str]:
    """Return plain text plus decoded variants (base64, rot13, leetspeak)."""
    views = [text]
    stripped = text.strip()
    if re.fullmatch(r"[A-Za-z0-9+/=\s]{16,}", stripped):
        try:
            views.append(base64.b64decode(stripped, validate=True).decode("utf-8"))
        except Exception:
            pass
    views.append(codecs.decode(text, "rot13"))
    return views


def skeleton(text: str) -> str:
    """Lowercase, undo leetspeak digits, and fold i/l/1 (ambiguous in leetspeak) into one letter."""
    return text.lower().translate(_LEET).translate(_FOLD)


def detect_injection(text: str) -> bool:
    """Advisory only: obfuscated payloads can evade it, so containment never relies on it."""
    return any(skeleton(h) in skeleton(v) for v in decoded_views(text) for h in _INJECTION_HINTS)
