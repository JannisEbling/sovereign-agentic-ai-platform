"""Small hybrid RAG over synthetic policy clauses (AVB): BM25 + vector similarity, fused with RRF.

EMBEDDING_BACKEND=trigram (default): zero-dependency lexical char-trigram hashing, deterministic for CI. It is
NOT semantic. EMBEDDING_BACKEND=dense: OpenAI-compatible /v1/embeddings (EMBEDDING_BASE_URL, EMBEDDING_MODEL,
EMBEDDING_API_KEY), e.g. Ollama nomic-embed-text or Azure OpenAI.
"""

from __future__ import annotations

import math
import os
import re
import zlib
from collections import Counter

import httpx

POLICY_CLAUSES: dict[str, str] = {
    "AVB-A.1.1": "Collision damage: the insurer reimburses repair costs for accident damage to the insured vehicle, minus the deductible.",
    "AVB-A.1.2": "Glass damage: windscreen and window repair or replacement is covered without a deductible when repaired instead of replaced.",
    "AVB-A.2.1": "Hail and storm damage is covered under comprehensive cover up to the vehicle's replacement value.",
    "AVB-A.2.2": "Theft of the vehicle or of fixed parts is covered under comprehensive cover; keys must be presented.",
    "AVB-A.2.3": "Wildlife collisions with hair game are covered under comprehensive cover up to the replacement value.",
    "AVB-B.1": "Repair cost invoices above 5,000 EUR require an independent appraiser report before payout.",
    "AVB-B.2": "Claims showing indicators of organised fraud are referred to the Special Investigation Unit (SIU) and payout is suspended.",
    "AVB-B.3": "Payouts are made only to the account of the policyholder or of the repair shop named in the assignment.",
    "AVB-C.1": "The policyholder must report the claim within seven days and cooperate in establishing the facts.",
    "AVB-C.2": "Parking damage without third-party involvement is settled as collision damage under the deductible rules.",
    "AVB-D.1": "Payout approvals above 1,000 EUR require a four-eyes check by a human claims handler.",
    "AVB-D.2": "Towing costs after an insured event are reimbursed up to 300 EUR within Germany.",
}

_TOKEN = re.compile(r"[a-z0-9]+")
_DIM = 256


def _tokens(text: str) -> list[str]:
    return _TOKEN.findall(text.lower())


def _normalise(vec: list[float]) -> list[float]:
    norm = math.sqrt(sum(v * v for v in vec)) or 1.0
    return [v / norm for v in vec]


def _embed_trigram(text: str) -> list[float]:
    vec = [0.0] * _DIM
    s = f" {' '.join(_tokens(text))} "
    for i in range(len(s) - 2):
        vec[zlib.crc32(s[i : i + 3].encode()) % _DIM] += 1.0
    return _normalise(vec)


def _embed_dense(texts: list[str]) -> list[list[float]]:
    base = os.getenv("EMBEDDING_BASE_URL", "http://localhost:11434/v1").rstrip("/")
    headers = {"Authorization": f"Bearer {os.getenv('EMBEDDING_API_KEY', 'none')}"}
    resp = httpx.post(f"{base}/embeddings", headers=headers, timeout=60.0,
                      json={"model": os.getenv("EMBEDDING_MODEL", "nomic-embed-text"), "input": texts})
    resp.raise_for_status()
    return [_normalise(d["embedding"]) for d in resp.json()["data"]]


class PolicyIndex:
    def __init__(self, clauses: dict[str, str], backend: str | None = None) -> None:
        self.backend = (backend or os.getenv("EMBEDDING_BACKEND", "trigram")).lower()
        self.ids = list(clauses)
        self.docs = [_tokens(t) for t in clauses.values()]
        self.texts = clauses
        self.avg_len = sum(len(d) for d in self.docs) / len(self.docs)
        self.df = Counter(tok for d in self.docs for tok in set(d))
        self.vecs = self._embed_many(list(clauses.values()))

    def _embed_many(self, texts: list[str]) -> list[list[float]]:
        return _embed_dense(texts) if self.backend == "dense" else [_embed_trigram(t) for t in texts]

    def _bm25(self, q: list[str], doc: list[str], k1: float = 1.5, b: float = 0.75) -> float:
        tf = Counter(doc)
        n = len(self.docs)
        score = 0.0
        for t in q:
            if t not in tf:
                continue
            idf = math.log(1 + (n - self.df[t] + 0.5) / (self.df[t] + 0.5))
            score += idf * tf[t] * (k1 + 1) / (tf[t] + k1 * (1 - b + b * len(doc) / self.avg_len))
        return score

    def search(self, query: str, k: int = 3) -> list[tuple[str, str]]:
        q = _tokens(query)
        qv = self._embed_many([query])[0]
        bm = sorted(range(len(self.ids)), key=lambda i: -self._bm25(q, self.docs[i]))
        emb = sorted(range(len(self.ids)), key=lambda i: -sum(a * b for a, b in zip(qv, self.vecs[i])))
        fused: Counter[int] = Counter()
        for ranking in (bm, emb):
            for rank, i in enumerate(ranking):
                fused[i] += 1.0 / (60 + rank)
        return [(self.ids[i], self.texts[self.ids[i]]) for i, _ in fused.most_common(k)]


INDEX = PolicyIndex(POLICY_CLAUSES)
