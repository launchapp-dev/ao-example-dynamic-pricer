#!/usr/bin/env bash
# rollback-prices.sh
# Reverts prices to last-deployed snapshot for products with rollback verdicts.
# Output: data/rollback-log.json

set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p data

python3 - <<'PYEOF'
import json
from datetime import datetime, timezone

rolled_back_at = datetime.now(timezone.utc).isoformat()

# Load evaluation results
with open("data/evaluation-results.json") as f:
    evaluation = json.load(f)

# Load last deployed prices (rollback target)
with open("data/history/last-deployed.json") as f:
    last_deployed = {p["product_id"]: p["price"] for p in json.load(f)["prices"]}

# Find rollback products
rollback_products = [p for p in evaluation.get("products", []) if p["verdict"] == "rollback"]

rollbacks = []
for product in rollback_products:
    pid = product["product_id"]
    reverted_from = product.get("variant_price", product.get("control_price"))
    reverted_to = last_deployed.get(pid, product.get("control_price"))

    rollbacks.append({
        "product_id": pid,
        "reverted_from": reverted_from,
        "reverted_to": reverted_to,
        "price_diff": round(reverted_to - reverted_from, 2),
        "reason": product.get("reasoning", "negative lift or guardrail violation"),
        "guardrail_violations": product.get("guardrail_violations", []),
        "rolled_back_at": rolled_back_at
    })

# Write rollback log
output = {
    "rolled_back_at": rolled_back_at,
    "summary": {
        "total_rollbacks": len(rollbacks),
        "reason": evaluation.get("overall_reasoning", "Test results did not meet deployment thresholds")
    },
    "rollbacks": rollbacks
}

with open("data/rollback-log.json", "w") as f:
    json.dump(output, f, indent=2)

print(f"Rolled back {len(rollbacks)} products")
for r in rollbacks:
    print(f"  {r['product_id']}: ${r['reverted_from']} → ${r['reverted_to']} | {r['reason'][:60]}")
PYEOF
