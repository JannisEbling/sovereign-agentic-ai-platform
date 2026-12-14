"""Write the synthetic dataset (seed=42) to data/claims.json: python -m scripts.generate_dataset"""

import json
from dataclasses import asdict
from pathlib import Path

from demo_agent.dataset import generate_dataset


def main() -> None:
    ds = generate_dataset()
    out = Path("data")
    out.mkdir(exist_ok=True)
    payload = {"claims": [asdict(c) for c in ds.claims], "rings": ds.rings}
    (out / "claims.json").write_text(json.dumps(payload, indent=1), encoding="utf-8")
    print(f"Wrote {len(ds.claims)} claims, {len(ds.rings)} rings to {out / 'claims.json'}")


if __name__ == "__main__":
    main()
