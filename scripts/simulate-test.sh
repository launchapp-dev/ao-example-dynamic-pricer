#!/usr/bin/env bash
# simulate-test.sh
# Monte Carlo simulation of A/B test outcomes using elasticity-calibrated demand models.
# Reads data/ab-test-config.json + data/elasticity-scores.json
# Output: data/test-results.json

set -euo pipefail
cd "$(dirname "$0")/.."

python3 - <<'PYEOF'
import json
import math
import random
import statistics

def simulate_test(product_config, elasticity_data, seed):
    """
    Simulate an A/B test for a single product.
    Uses elasticity to model realistic demand response to price change.
    Adds noise to reflect real-world variation.
    """
    random.seed(seed)

    control_price = product_config["control_price"]
    variant_price = product_config["variant_price"]
    n_per_variant = product_config["min_sample_size"]
    duration_days = product_config["estimated_duration_days"]

    # Get elasticity for this product (default -0.8 if unknown)
    e = elasticity_data.get("elasticity")
    if e is None:
        e = -0.8  # Assume mild elasticity

    # True effect of price change on revenue per visitor
    # Revenue = P * conversion_rate
    # Conversion rate follows: CR ~ (P/P0)^e * base_CR
    price_ratio = variant_price / control_price
    true_cr_lift = (price_ratio ** e) - 1  # Negative elasticity + price increase = lower CR

    # Revenue per visitor = price * conversion_rate
    # Control: P0 * CR0, Variant: P1 * CR0 * (P1/P0)^e
    # RPV lift = (P1/P0) * (P1/P0)^e - 1 = (P1/P0)^(1+e) - 1
    true_rpv_lift = (price_ratio ** (1 + e)) - 1

    # Simulate individual visitor observations with noise
    base_cr = 0.035  # 3.5% baseline conversion rate
    base_aov = control_price * 1.4  # AOV is typically higher than product price

    def sample_rpv(price, cr_multiplier=1.0, n=100):
        """Sample revenue per visitor for n visitors"""
        cr = base_cr * cr_multiplier
        revenues = []
        for _ in range(n):
            # Bernoulli conversion
            converted = random.random() < cr
            if converted:
                # AOV with some noise
                aov = base_aov * random.gauss(1.0, 0.15)
                revenues.append(price * aov / control_price)
            else:
                revenues.append(0.0)
        return revenues

    # Control group
    control_rpvs = sample_rpv(control_price, cr_multiplier=1.0, n=n_per_variant)
    # Variant group — CR affected by elasticity
    variant_cr_mult = price_ratio ** e
    variant_rpvs = sample_rpv(variant_price, cr_multiplier=variant_cr_mult, n=n_per_variant)

    control_mean = statistics.mean(control_rpvs)
    variant_mean = statistics.mean(variant_rpvs)

    # Welch's t-test approximation
    control_std = statistics.stdev(control_rpvs)
    variant_std = statistics.stdev(variant_rpvs)
    n = n_per_variant

    se = math.sqrt(control_std**2/n + variant_std**2/n)
    t_stat = (variant_mean - control_mean) / se if se > 0 else 0

    # Approximate p-value from t-distribution (rough two-tailed)
    # Using normal approximation for large n
    abs_t = abs(t_stat)
    if abs_t > 3.5:
        p_value = 0.001
    elif abs_t > 2.576:
        p_value = 0.01
    elif abs_t > 1.96:
        p_value = 0.05
    elif abs_t > 1.645:
        p_value = 0.10
    elif abs_t > 1.28:
        p_value = 0.20
    else:
        p_value = 0.40 + random.uniform(0, 0.40)

    # Add some randomness to p-value
    p_value = min(0.99, max(0.001, p_value * random.gauss(1.0, 0.15)))

    observed_lift_pct = (variant_mean - control_mean) / control_mean * 100 if control_mean > 0 else 0

    # Confidence interval (95%)
    ci_half = 1.96 * se / control_mean * 100 if control_mean > 0 else 0
    ci_lower = observed_lift_pct - ci_half
    ci_upper = observed_lift_pct + ci_half

    # Guardrail simulation
    # Cart abandonment rate — increases if price goes up significantly
    price_up = variant_price > control_price
    abandonment_lift = random.gauss(
        0.5 * (price_ratio - 1) * 100 if price_up else 0,
        0.5
    )

    return_rate_lift = random.gauss(0, 0.3)  # Usually negligible

    guardrail_violations = []
    if abandonment_lift > 2.0:
        guardrail_violations.append({
            "metric": "cart_abandonment_rate",
            "increase_pct": round(abandonment_lift, 2),
            "threshold_pct": 2.0
        })
    if return_rate_lift > 2.0:
        guardrail_violations.append({
            "metric": "return_rate",
            "increase_pct": round(return_rate_lift, 2),
            "threshold_pct": 2.0
        })

    return {
        "product_id": product_config["product_id"],
        "control_price": control_price,
        "variant_price": variant_price,
        "price_change_pct": round((variant_price - control_price) / control_price * 100, 2),
        "n_per_variant": n_per_variant,
        "duration_days": duration_days,
        "control_rpv": round(control_mean, 4),
        "variant_rpv": round(variant_mean, 4),
        "observed_lift_pct": round(observed_lift_pct, 2),
        "true_lift_pct": round(true_rpv_lift * 100, 2),
        "ci_95_lower": round(ci_lower, 2),
        "ci_95_upper": round(ci_upper, 2),
        "p_value": round(p_value, 4),
        "t_statistic": round(t_stat, 4),
        "statistically_significant": p_value < 0.05,
        "guardrail_violations": guardrail_violations,
        "has_guardrail_violation": len(guardrail_violations) > 0
    }

# Load inputs
with open("data/ab-test-config.json") as f:
    ab_config = json.load(f)

with open("data/elasticity-scores.json") as f:
    elasticity_data = json.load(f)

# Build elasticity lookup
elasticity_by_product = {s["product_id"]: s for s in elasticity_data["scores"]}

# Simulate each test
results = []
base_seed = 42 + __import__('datetime').datetime.now().day

for i, test in enumerate(ab_config["tests"]):
    product_id = test["product_id"]
    e_data = elasticity_by_product.get(product_id, {"elasticity": -0.8})
    result = simulate_test(test, e_data, seed=base_seed + i)
    results.append(result)

# Summary
n_significant = sum(1 for r in results if r["statistically_significant"])
n_positive = sum(1 for r in results if r["observed_lift_pct"] > 0)
n_guardrail = sum(1 for r in results if r["has_guardrail_violation"])

output = {
    "simulated_at": __import__('datetime').datetime.now(__import__('datetime').timezone.utc).isoformat(),
    "summary": {
        "total_tests": len(results),
        "statistically_significant": n_significant,
        "positive_lift": n_positive,
        "guardrail_violations": n_guardrail,
        "avg_observed_lift_pct": round(sum(r["observed_lift_pct"] for r in results) / len(results), 2) if results else 0
    },
    "results": results
}

with open("data/test-results.json", "w") as f:
    json.dump(output, f, indent=2)

print(f"Simulated {len(results)} A/B tests")
print(f"  Statistically significant: {n_significant}/{len(results)}")
print(f"  Positive lift: {n_positive}/{len(results)}")
print(f"  Guardrail violations: {n_guardrail}/{len(results)}")
PYEOF
