"""Evaluate the fraud detector on a temporal hold-out (months 9-12): python -m demo_agent.eval_fraud_graph"""

from __future__ import annotations

import numpy as np
from sklearn.metrics import average_precision_score, roc_auc_score, roc_curve

from demo_agent.fraud_graph import TARGET_FPR, TRAIN_UNTIL_DAY, get_fraud_graph

TOP_K = 100


def evaluate() -> dict[str, float]:
    fg = get_fraud_graph()
    test = [c for c in fg.ds.claims if c.incident_day >= TRAIN_UNTIL_DAY]
    y = np.array([c.is_fraud for c in test])
    s = np.array([fg.scores[c.claim_id] for c in test])
    fpr, tpr, _ = roc_curve(y, s)
    pred = s >= fg.threshold
    baseline = np.array([len(fg.graph[c.shop_id]) for c in test], dtype=float)  # naive shop-degree signal
    top = np.argsort(-s)[:TOP_K]
    return {
        "test_claims": len(test),
        "test_fraud_claims": int(y.sum()),
        "pr_auc": round(float(average_precision_score(y, s)), 3),
        "roc_auc": round(float(roc_auc_score(y, s)), 3),
        "baseline_shop_degree_pr_auc": round(float(average_precision_score(y, baseline)), 3),
        f"recall_at_{int(TARGET_FPR * 100)}pct_fpr": round(float(np.interp(TARGET_FPR, fpr, tpr)), 3),
        f"precision_at_top_{TOP_K}": round(float(y[top].mean()), 3),
        "precision_at_threshold": round(float(y[pred].mean()) if pred.any() else 0.0, 3),
        "recall_at_threshold": round(float(pred[y].mean()), 3),
        "realised_fpr_at_threshold": round(float(pred[~y].mean()), 3),
    }


if __name__ == "__main__":
    for key, value in evaluate().items():
        print(f"{key:>30}: {value}")
