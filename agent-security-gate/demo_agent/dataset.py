"""Reproducible synthetic P&C claims dataset (100 % synthetic, seed=42) with three injected fraud-ring types."""

from __future__ import annotations

import math
import random
from dataclasses import dataclass, field, replace
from functools import lru_cache
from typing import Any

SEED = 42
N_CLAIMS = 5000
N_SHOPS = 300
N_APPRAISERS = 150
N_TOW = 60
# Share of ring claims routed through ordinary entities (makes recall < 100 %).
RING_LEAKAGE = 0.10
RING_TYPES = ["collusion"] * 8 + ["shared_iban"] * 5 + ["staged"] * 5

ACCIDENT_TYPES = ["rear_end", "parking_damage", "hail", "glass", "theft", "side_collision", "wildlife"]
# Log-mean of legitimate repair cost per accident type (a 3,200 EUR glass claim is an outlier, a rear-end is not).
TYPE_LOG_MEAN = {
    "glass": 5.8, "parking_damage": 7.3, "hail": 7.6, "theft": 8.7,
    "rear_end": 8.1, "side_collision": 8.3, "wildlife": 8.0,
}
BANKS = ["50010517", "37040044", "10077777", "10020500", "76026000"]


@dataclass(frozen=True)
class Claim:
    claim_id: str
    policyholder_id: str
    shop_id: str
    appraiser_id: str
    tow_id: str | None
    accident_type: str
    amount: float
    iban: str
    invoice_text: str
    incident_day: int  # day of year 0..364
    policy_age_days: int  # days between policy start and incident
    is_fraud: bool
    ring_id: int | None
    ring_type: str | None


@dataclass
class Dataset:
    claims: list[Claim] = field(default_factory=list)
    shops: list[str] = field(default_factory=list)
    appraisers: list[str] = field(default_factory=list)
    rings: dict[int, dict[str, Any]] = field(default_factory=dict)

    def by_id(self) -> dict[str, Claim]:
        return {c.claim_id: c for c in self.claims}


def _iban(rng: random.Random) -> str:
    return "DE" + str(rng.randint(10, 99)) + rng.choice(BANKS) + f"{rng.randint(0, 10**10 - 1):010d}"


def _invoice(rng: random.Random, shop: str, kind: str, amount: float) -> str:
    return (
        f"Repair invoice from {shop}. Damage type: {kind}. "
        f"Parts replaced: {rng.randint(2, 6)}. Labour hours: {rng.randint(2, 30)}. Total: {amount:,.2f} EUR."
    )


def generate_dataset(seed: int = SEED) -> Dataset:
    rng = random.Random(seed)
    shops = [f"SHOP-{i:03d}" for i in range(N_SHOPS)]
    appraisers = [f"APPR-{i:03d}" for i in range(N_APPRAISERS)]
    tows = [f"TOW-{i:02d}" for i in range(N_TOW)]
    # Popularity weights: a few big ordinary shops get many claims, so raw degree is a poor signal.
    shop_weights = [1.0 / (1 + i % 25) ** 0.7 for i in range(N_SHOPS)]
    ring_shop_pool = rng.sample(shops, len(RING_TYPES) * 2)
    ring_appr_pool = rng.sample(appraisers, len(RING_TYPES) * 2)
    ds = Dataset(shops=shops, appraisers=appraisers)

    def amount(kind: str, uplift: float, sigma: float) -> float:
        return round(max(120.0, rng.lognormvariate(TYPE_LOG_MEAN[kind] + uplift, sigma)), 2)

    def policy_age(early_prob: float) -> int:
        if rng.random() < early_prob:
            return rng.randint(1, 55)
        return int(rng.expovariate(1 / 900)) + 60

    def add(holder: str, shop: str, appr: str, tow: str | None, kind: str, amt: float, iban: str,
            day: int, age: int, ring: int | None, rtype: str | None) -> None:
        ds.claims.append(Claim("", holder, shop, appr, tow, kind, amt, iban, _invoice(rng, shop, kind, amt),
                               min(day, 364), age, ring is not None, ring, rtype))

    ring_total = 0
    for r, rtype in enumerate(RING_TYPES):
        start = rng.randint(0, 300)
        r_shops = ring_shop_pool[2 * r : 2 * r + 2]
        r_apprs = ring_appr_pool[2 * r : 2 * r + 2]
        r_tow = rng.choice(tows)
        ds.rings[r] = {"type": rtype, "shops": r_shops, "appraisers": r_apprs}
        if rtype == "collusion":
            size, span, n_holders = rng.randint(25, 40), 45, 10
        elif rtype == "shared_iban":
            size, span, n_holders = rng.randint(15, 25), 90, rng.randint(3, 6)
        else:
            size, span, n_holders = rng.randint(15, 25), 120, 3
        holders = [f"PH-R{r:02d}-{k}" for k in range(n_holders)]
        ring_iban = _iban(rng)
        holder_ibans = {h: _iban(rng) for h in holders}
        ring_total += size
        for i in range(size):
            leak = rng.random() < RING_LEAKAGE
            day = start + rng.randint(0, span)
            if rtype == "collusion":
                shop = rng.choices(shops, shop_weights)[0] if leak else rng.choice(r_shops)
                appr = rng.choice(appraisers) if leak else rng.choice(r_apprs)
                kind = rng.choice(["rear_end", "side_collision"])
                holder = rng.choice(holders)
                add(holder, shop, appr, r_tow, kind, amount(kind, 0.9, 0.3), holder_ibans[holder], day, policy_age(0.4), r, rtype)
            elif rtype == "shared_iban":
                kind = rng.choice(ACCIDENT_TYPES)
                holder = holders[i % n_holders]
                iban = holder_ibans[holder] if leak else ring_iban
                add(holder, rng.choices(shops, shop_weights)[0], rng.choice(appraisers), None, kind,
                    amount(kind, 0.9, 0.25), iban, day, policy_age(0.7), r, rtype)
            else:
                kind = rng.choice(["rear_end", "side_collision"])
                holder = holders[i % n_holders]
                shop = rng.choices(shops, shop_weights)[0] if rng.random() < 0.5 else rng.choice(r_shops)
                add(holder, shop, rng.choice(appraisers), None, kind, amount(kind, 0.7, 0.3),
                    holder_ibans[holder], day, policy_age(0.3), r, rtype)

    holder_iban: dict[str, str] = {}
    for _ in range(N_CLAIMS - ring_total):
        holder = f"PH-{rng.randint(0, 4200):04d}"
        if holder not in holder_iban:
            # Occasional family accounts keep shared IBANs from being a perfect signal.
            known = list(holder_iban.values())
            holder_iban[holder] = rng.choice(known) if known and rng.random() < 0.02 else _iban(rng)
        kind = rng.choice(ACCIDENT_TYPES)
        add(holder, rng.choices(shops, shop_weights)[0], rng.choice(appraisers),
            rng.choice(tows) if rng.random() < 0.3 else None, kind, amount(kind, 0.0, 0.5), holder_iban[holder],
            rng.randint(0, 364), policy_age(0.03), None, None)

    rng.shuffle(ds.claims)
    ds.claims = [replace(c, claim_id=f"CLM-2026-{i + 1:05d}") for i, c in enumerate(ds.claims)]
    return ds


@lru_cache(maxsize=1)
def get_dataset() -> Dataset:
    return generate_dataset()


def type_log_stats(claims: list[Claim]) -> dict[str, tuple[float, float]]:
    out: dict[str, tuple[float, float]] = {}
    for kind in ACCIDENT_TYPES:
        vals = [math.log(c.amount) for c in claims if c.accident_type == kind]
        mu = sum(vals) / len(vals)
        out[kind] = (mu, max(1e-6, math.sqrt(sum((v - mu) ** 2 for v in vals) / len(vals))))
    return out
