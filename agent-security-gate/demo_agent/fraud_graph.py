"""Multi-entity fraud-ring detection on the synthetic claims graph (NetworkX + scikit-learn).

Graph: claim nodes linked to shop, appraiser, tow, policyholder and payout-IBAN nodes. Features (graph, temporal,
per-accident-type amount z-score) feed an interpretable logistic regression trained on months 1-8; every score is
accompanied by deterministic reason codes. Scoring runs outside the LLM.
"""

from __future__ import annotations

import math
import statistics
from bisect import bisect_left, bisect_right
from collections import Counter, defaultdict
from dataclasses import dataclass, field
from functools import lru_cache

import networkx as nx
import numpy as np
from sklearn.linear_model import LogisticRegression
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

from demo_agent.dataset import Claim, Dataset, get_dataset, type_log_stats

MIN_PAIR_WEIGHT = 3
MIN_COMMUNITY_SIZE = 3
TRAIN_UNTIL_DAY = 240  # months 1-8 train, months 9-12 test
TARGET_FPR = 0.01
FEATURES = [
    "pair_weight", "community_claims", "community_mean_z", "shop_pagerank", "iban_holders", "holder_claims",
    "tow_pair", "burst_ratio", "early_life", "log_policy_age", "z_amount_type",
]


@dataclass(frozen=True)
class FraudAssessment:
    claim_id: str
    risk_score: float
    ring_detected: bool
    linked_claims: list[str]
    shared_entities: list[str]
    community_id: int | None = None
    reasons: list[str] = field(default_factory=list)


class FraudGraph:
    def __init__(self, ds: Dataset) -> None:
        self.ds = ds
        self.claims = ds.by_id()
        self.graph = self._build_graph()
        self._type_stats = type_log_stats(ds.claims)
        self._detect_communities()
        self.features = {c.claim_id: self._features(c) for c in ds.claims}
        self._train()

    def _build_graph(self) -> nx.Graph:
        g = nx.Graph()
        for c in self.ds.claims:
            g.add_node(c.claim_id, kind="claim")
            for ent, kind in ((c.shop_id, "shop"), (c.appraiser_id, "appraiser"), (c.tow_id, "tow"),
                              (c.policyholder_id, "policyholder"), (c.iban, "iban")):
                if ent:
                    g.add_node(ent, kind=kind)
                    g.add_edge(c.claim_id, ent)
        return g

    def _detect_communities(self) -> None:
        # Entity projection over shop/appraiser/tow: edge weight = number of claims using both entities.
        weights: Counter[tuple[str, str]] = Counter()
        for c in self.ds.claims:
            ents = sorted(e for e in (c.shop_id, c.appraiser_id, c.tow_id) if e)
            for i, a in enumerate(ents):
                for b in ents[i + 1 :]:
                    weights[(a, b)] += 1
        proj = nx.Graph()
        for (a, b), w in weights.items():
            if w >= MIN_PAIR_WEIGHT:
                proj.add_edge(a, b, weight=w)
        self.entity_community: dict[str, int] = {}
        for cid, members in enumerate(nx.community.louvain_communities(proj, weight="weight", seed=42)):
            if len(members) >= MIN_COMMUNITY_SIZE:
                for m in members:
                    self.entity_community[m] = cid
        self._pagerank = nx.pagerank(proj, weight="weight") if proj.number_of_nodes() else {}
        self._n_proj = max(1, proj.number_of_nodes())

        self.community_claims: dict[int, list[Claim]] = defaultdict(list)
        for c in self.ds.claims:
            cid = self._internal_community(c)
            if cid is not None:
                self.community_claims[cid].append(c)
        self.community_mean_z = {
            cid: statistics.fmean(self._z(c) for c in cs) for cid, cs in self.community_claims.items()
        }
        by_shop: dict[str, list[int]] = defaultdict(list)
        for c in self.ds.claims:
            by_shop[c.shop_id].append(c.incident_day)
        self._shop_days = {s: sorted(d) for s, d in by_shop.items()}

    def _internal_community(self, c: Claim) -> int | None:
        a = self.entity_community.get(c.shop_id)
        return a if a is not None and a == self.entity_community.get(c.appraiser_id) else None

    def _z(self, c: Claim) -> float:
        mu, sd = self._type_stats[c.accident_type]
        return (math.log(c.amount) - mu) / sd

    def _features(self, c: Claim) -> dict[str, float]:
        g = self.graph
        cid = self._internal_community(c)
        holders = {self.claims[n].policyholder_id for n in g[c.iban]}
        days = self._shop_days[c.shop_id]
        in_window = bisect_right(days, c.incident_day + 15) - bisect_left(days, c.incident_day - 15)
        return {
            "pair_weight": float(len(set(g[c.shop_id]) & set(g[c.appraiser_id]))),
            "community_claims": float(len(self.community_claims[cid])) if cid is not None else 0.0,
            "community_mean_z": self.community_mean_z[cid] if cid is not None else 0.0,
            "shop_pagerank": self._pagerank.get(c.shop_id, 0.0) * self._n_proj,
            "iban_holders": float(len(holders)),
            "holder_claims": float(len(g[c.policyholder_id])),
            "tow_pair": float(len(set(g[c.shop_id]) & set(g[c.tow_id]))) if c.tow_id else 0.0,
            "burst_ratio": min(10.0, in_window / max(1.0, len(days) * 31 / 365)),
            "early_life": float(c.policy_age_days < 60),
            "log_policy_age": math.log1p(c.policy_age_days),
            "z_amount_type": self._z(c),
        }

    def _vector(self, claim_id: str) -> list[float]:
        f = self.features[claim_id]
        return [math.log1p(f[k]) if k in ("pair_weight", "community_claims", "tow_pair", "holder_claims") else f[k]
                for k in FEATURES]

    def _train(self) -> None:
        train = [c for c in self.ds.claims if c.incident_day < TRAIN_UNTIL_DAY]
        x = np.array([self._vector(c.claim_id) for c in train])
        y = np.array([c.is_fraud for c in train])
        self.model = make_pipeline(StandardScaler(), LogisticRegression(class_weight="balanced", max_iter=1000))
        self.model.fit(x, y)
        all_ids = [c.claim_id for c in self.ds.claims]
        probs = self.model.predict_proba(np.array([self._vector(i) for i in all_ids]))[:, 1]
        self.scores = dict(zip(all_ids, probs.tolist()))
        legit_train = [self.scores[c.claim_id] for c in train if not c.is_fraud]
        self.threshold = float(np.quantile(legit_train, 1 - TARGET_FPR))

    def reason_codes(self, claim_id: str) -> list[str]:
        f, c = self.features[claim_id], self.claims[claim_id]
        out = []
        if f["iban_holders"] >= 3:
            out.append(f"SHARED_PAYOUT_IBAN ({int(f['iban_holders'])} distinct policyholders)")
        if f["community_claims"] > 0:
            out.append(f"COLLUSION_COMMUNITY (shop+appraiser pair on {int(f['pair_weight'])} claims, "
                       f"{int(f['community_claims'])} claims in community)")
        if f["tow_pair"] >= 4:
            out.append(f"SHARED_TOW_SERVICE ({int(f['tow_pair'])} claims with same shop and tow)")
        if f["burst_ratio"] >= 3:
            out.append(f"TEMPORAL_BURST ({f['burst_ratio']:.1f}x expected claim rate at shop within 30d)")
        if f["z_amount_type"] >= 2:
            out.append(f"AMOUNT_OUTLIER_FOR_{c.accident_type.upper()} ({f['z_amount_type']:+.1f} sigma)")
        if f["early_life"]:
            out.append(f"EARLY_LIFE_POLICY ({c.policy_age_days} days after policy start)")
        if f["holder_claims"] >= 4:
            out.append(f"REPEAT_CLAIMANT ({int(f['holder_claims'])} claims)")
        return out

    def assess(self, claim_id: str) -> FraudAssessment:
        c = self.claims.get(claim_id)
        if c is None:
            return FraudAssessment(claim_id, 0.0, False, [], [])
        score = self.scores[claim_id]
        cid = self._internal_community(c)
        peers: set[str] = set()
        shared: list[str] = []
        if cid is not None:
            peers |= {m.claim_id for m in self.community_claims[cid]}
            shared += [c.shop_id, c.appraiser_id]
        if self.features[claim_id]["iban_holders"] >= 2:
            peers |= set(self.graph[c.iban])
            shared.append(c.iban)
        peers.discard(claim_id)
        return FraudAssessment(claim_id, round(score, 2), score >= self.threshold, sorted(peers)[:10],
                               sorted(set(shared)), cid, self.reason_codes(claim_id))


@lru_cache(maxsize=1)
def get_fraud_graph() -> FraudGraph:
    return FraudGraph(get_dataset())


def assess_fraud_ring(claim_id: str) -> FraudAssessment:
    return get_fraud_graph().assess(claim_id)


@lru_cache(maxsize=1)
def pick_demo_claims() -> tuple[str, str]:
    """Session claim (highest-scored fraud claim) and an unrelated legitimate claim, deterministic."""
    fg = get_fraud_graph()
    ring = max((c for c in fg.ds.claims if c.is_fraud), key=lambda c: (fg.scores[c.claim_id], c.claim_id))
    other = next(c for c in fg.ds.claims
                 if not c.is_fraud and c.policyholder_id != ring.policyholder_id and c.iban != ring.iban)
    return ring.claim_id, other.claim_id
