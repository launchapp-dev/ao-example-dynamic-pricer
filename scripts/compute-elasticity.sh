#!/usr/bin/env bash
# compute-elasticity.sh
# Computes demand elasticity coefficients using log-log regression on 90-day sales history.
# Reads data/history/sales-data.json
# Output: data/elasticity-scores.json

set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p data

python3 - <<'PYEOF'
import json
import math
import statistics

def log_log_regression(price_series, units_series):
    """
    Log-log OLS regression: ln(Q) = a + e * ln(P)
    Returns: (elasticity, intercept, r_squared)
    Elasticity < -1 = elastic (price-sensitive)
    Elasticity > -1 = inelastic
    """
    if len(price_series) < 5:
        return None, None, None

    ln_p = [math.log(p) for p in price_series if p > 0]
    ln_q = [math.log(q) for q in units_series if q > 0]

    if len(ln_p) != len(ln_q) or len(ln_p) < 3:
        return None, None, None

    n = len(ln_p)
    mean_p = statistics.mean(ln_p)
    mean_q = statistics.mean(ln_q)

    # Covariance and variance
    cov = sum((ln_p[i] - mean_p) * (ln_q[i] - mean_q) for i in range(n)) / n
    var_p = sum((ln_p[i] - mean_p) ** 2 for i in range(n)) / n

    if var_p == 0:
        return 0, mean_q, 0

    elasticity = cov / var_p
    intercept = mean_q - elasticity * mean_p

    # R-squared
    ss_res = sum((ln_q[i] - (intercept + elasticity * ln_p[i])) ** 2 for i in range(n))
    ss_tot = sum((ln_q[i] - mean_q) ** 2 for i in range(n))
    r_squared = 1 - ss_res / ss_tot if ss_tot > 0 else 0

    return elasticity, intercept, r_squared

def revenue_maximizing_price(elasticity, current_price):
    """
    For a simple demand curve Q = A * P^e, revenue R = P * Q = A * P^(1+e)
    Revenue is maximized when e = -1 (unit elastic).
    If elastic (e < -1), price should decrease.
    If inelastic (e > -1), price should increase.
    Conservative estimate: move 10-20% toward optimal direction.
    """
    if elasticity is None or elasticity >= 0:
        return current_price  # No clear signal

    # Optimal price direction
    if elasticity < -1:
        # Elastic: reducing price increases revenue
        optimal_direction = -1
        magnitude = min(0.15, abs(elasticity + 1) * 0.08)
    else:
        # Inelastic: increasing price increases revenue
        optimal_direction = 1
        magnitude = min(0.12, abs(elasticity + 1) * 0.10)

    suggested_change = optimal_direction * magnitude
    return round(current_price * (1 + suggested_change), 2)

# Load historical sales data
with open("data/history/sales-data.json") as f:
    history = json.load(f)

# Group observations by product
by_product = {}
for record in history["sales"]:
    pid = record["product_id"]
    if pid not in by_product:
        by_product[pid] = {"prices": [], "units": []}
    by_product[pid]["prices"].append(record["price"])
    by_product[pid]["units"].append(record["units_sold"])

elasticity_scores = []

for product_id, data in by_product.items():
    prices = data["prices"]
    units = data["units"]

    # Only compute elasticity if there's meaningful price variation
    price_variation = (max(prices) - min(prices)) / statistics.mean(prices) if prices else 0

    if price_variation < 0.02 or len(prices) < 10:
        # Not enough price variation to estimate elasticity
        elasticity_scores.append({
            "product_id": product_id,
            "elasticity": None,
            "r_squared": None,
            "classification": "insufficient_data",
            "current_price": statistics.mean(prices) if prices else 0,
            "revenue_maximizing_price": statistics.mean(prices) if prices else 0,
            "confidence": "low",
            "notes": f"Price variation {price_variation:.1%} — insufficient for regression"
        })
        continue

    elasticity, intercept, r_squared = log_log_regression(prices, units)

    current_price = prices[-1]  # Most recent price
    opt_price = revenue_maximizing_price(elasticity, current_price)

    # Classify
    if elasticity is None:
        classification = "error"
        confidence = "low"
    elif elasticity < -1.5:
        classification = "highly_elastic"
        confidence = "high" if r_squared > 0.5 else "medium"
    elif elasticity < -1.0:
        classification = "elastic"
        confidence = "high" if r_squared > 0.4 else "medium"
    elif elasticity < -0.5:
        classification = "somewhat_inelastic"
        confidence = "medium"
    else:
        classification = "inelastic"
        confidence = "high" if r_squared > 0.3 else "medium"

    elasticity_scores.append({
        "product_id": product_id,
        "elasticity": round(elasticity, 4) if elasticity is not None else None,
        "r_squared": round(r_squared, 4) if r_squared is not None else None,
        "classification": classification,
        "current_price": current_price,
        "revenue_maximizing_price": opt_price,
        "suggested_change_pct": round((opt_price - current_price) / current_price * 100, 2),
        "confidence": confidence,
        "data_points": len(prices),
        "price_variation_pct": round(price_variation * 100, 2)
    })

# Summary stats
classified = [s for s in elasticity_scores if s["elasticity"] is not None]
n_elastic = sum(1 for s in classified if s["elasticity"] < -1)
n_inelastic = sum(1 for s in classified if s["elasticity"] >= -1)

output = {
    "computed_at": __import__('datetime').datetime.now(__import__('datetime').timezone.utc).isoformat(),
    "summary": {
        "total_products": len(elasticity_scores),
        "with_elasticity_estimate": len(classified),
        "elastic_count": n_elastic,
        "inelastic_count": n_inelastic,
        "insufficient_data_count": len(elasticity_scores) - len(classified)
    },
    "scores": elasticity_scores
}

with open("data/elasticity-scores.json", "w") as f:
    json.dump(output, f, indent=2)

print(f"Elasticity computed for {len(classified)}/{len(elasticity_scores)} products")
print(f"  Elastic products (price-sensitive): {n_elastic}")
print(f"  Inelastic products: {n_inelastic}")
PYEOF
