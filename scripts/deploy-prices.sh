#!/usr/bin/env bash
# deploy-prices.sh
# Deploys winning prices from evaluation-results.json.
# Archives current prices to data/history/ before overwriting.
# Output: data/deployed-prices.json

set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p data/history

python3 - <<'PYEOF'
import json
from datetime import datetime, timezone

deployed_at = datetime.now(timezone.utc).isoformat()
date_str = datetime.now().strftime("%Y-%m-%d")

# Load evaluation results
with open("data/evaluation-results.json") as f:
    evaluation = json.load(f)

# Load current prices (for archiving)
try:
    with open("data/history/last-deployed.json") as f:
        current_prices = {p["product_id"]: p["price"] for p in json.load(f)["prices"]}
except FileNotFoundError:
    current_prices = {}

# Deploy winning products
deployed = []
skipped = []

for product in evaluation.get("products", []):
    if product["verdict"] == "deploy-winner":
        old_price = current_prices.get(product["product_id"], product["control_price"])
        deployed.append({
            "product_id": product["product_id"],
            "old_price": old_price,
            "new_price": product["variant_price"],
            "change_pct": round((product["variant_price"] - old_price) / old_price * 100, 2),
            "expected_revenue_lift_pct": product.get("observed_lift_pct", 0),
            "deployed_at": deployed_at,
            "p_value": product.get("p_value"),
            "confidence": "high" if product.get("p_value", 1) < 0.01 else "medium"
        })
    else:
        skipped.append({
            "product_id": product["product_id"],
            "verdict": product["verdict"],
            "reason": product.get("reasoning", "")
        })

# Archive current prices before deployment
archive_prices = []
for product_id, price in current_prices.items():
    archive_prices.append({"product_id": product_id, "price": price})

with open(f"data/history/prices-{date_str}.json", "w") as f:
    json.dump({"archived_at": deployed_at, "prices": archive_prices}, f, indent=2)

# Update last-deployed with new prices
new_deployed_prices = dict(current_prices)
for d in deployed:
    new_deployed_prices[d["product_id"]] = d["new_price"]

with open("data/history/last-deployed.json", "w") as f:
    json.dump({
        "deployed_at": deployed_at,
        "prices": [{"product_id": pid, "price": price} for pid, price in new_deployed_prices.items()]
    }, f, indent=2)

# Write deployment record
output = {
    "deployed_at": deployed_at,
    "summary": {
        "total_deployed": len(deployed),
        "total_skipped": len(skipped),
        "total_revenue_lift_pct": round(
            sum(d["expected_revenue_lift_pct"] for d in deployed) / len(deployed), 2
        ) if deployed else 0
    },
    "deployed": deployed,
    "skipped": skipped
}

with open("data/deployed-prices.json", "w") as f:
    json.dump(output, f, indent=2)

print(f"Deployed {len(deployed)} price changes")
for d in deployed:
    direction = "+" if d["change_pct"] > 0 else ""
    print(f"  {d['product_id']}: ${d['old_price']} → ${d['new_price']} ({direction}{d['change_pct']:.1f}%)")

if skipped:
    print(f"Skipped {len(skipped)} products (extend-test or rollback verdict)")
PYEOF
