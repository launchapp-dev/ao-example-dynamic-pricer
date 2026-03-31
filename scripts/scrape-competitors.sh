#!/usr/bin/env bash
# scrape-competitors.sh
# Simulates competitor price data collection for 20 products across 4 competitors.
# Reads config/products.yaml for current prices, generates realistic competitor observations.
# Output: data/competitor-prices.json

set -euo pipefail
cd "$(dirname "$0")/.."

mkdir -p data

python3 - <<'PYEOF'
import json
import random
import math
from datetime import datetime, timezone

# Seed for reproducibility — offset by day so each run is slightly different
day_of_year = datetime.now().timetuple().tm_yday
random.seed(day_of_year * 31337)

# Product catalog (mirrors config/products.yaml)
products = [
    {"id": "ELEC-001", "current_price": 149.99, "brand_tier": "standard"},
    {"id": "ELEC-002", "current_price": 34.99,  "brand_tier": "value"},
    {"id": "ELEC-003", "current_price": 89.99,  "brand_tier": "standard"},
    {"id": "ELEC-004", "current_price": 119.99, "brand_tier": "premium"},
    {"id": "ELEC-005", "current_price": 49.99,  "brand_tier": "standard"},
    {"id": "APRL-001", "current_price": 44.99,  "brand_tier": "standard"},
    {"id": "APRL-002", "current_price": 89.99,  "brand_tier": "premium"},
    {"id": "APRL-003", "current_price": 199.99, "brand_tier": "premium"},
    {"id": "APRL-004", "current_price": 24.99,  "brand_tier": "value"},
    {"id": "APRL-005", "current_price": 64.99,  "brand_tier": "standard"},
    {"id": "HOME-001", "current_price": 39.99,  "brand_tier": "standard"},
    {"id": "HOME-002", "current_price": 29.99,  "brand_tier": "value"},
    {"id": "HOME-003", "current_price": 74.99,  "brand_tier": "premium"},
    {"id": "HOME-004", "current_price": 54.99,  "brand_tier": "standard"},
    {"id": "HOME-005", "current_price": 19.99,  "brand_tier": "value"},
    {"id": "ACCS-001", "current_price": 59.99,  "brand_tier": "premium"},
    {"id": "ACCS-002", "current_price": 44.99,  "brand_tier": "standard"},
    {"id": "ACCS-003", "current_price": 22.99,  "brand_tier": "value"},
    {"id": "ACCS-004", "current_price": 34.99,  "brand_tier": "standard"},
    {"id": "ACCS-005", "current_price": 14.99,  "brand_tier": "value"},
]

# Competitor strategies
competitors = {
    "BargainMart": {
        "strategy": "undercut",
        "bias": -0.10,   # undercuts by 10% on average
        "variance": 0.05
    },
    "PrimeGoods": {
        "strategy": "match",
        "bias": 0.02,    # slight premium (~2% above our price)
        "variance": 0.04
    },
    "LuxeShop": {
        "strategy": "premium",
        "bias": 0.18,    # 18% premium
        "variance": 0.07
    },
    "QuickBuy": {
        "strategy": "random",
        "bias": 0.0,
        "variance": 0.10  # random +/- 10%
    },
}

observations = []
scraped_at = datetime.now(timezone.utc).isoformat()

for product in products:
    for comp_name, comp_config in competitors.items():
        base = product["current_price"]

        # Apply competitor bias + noise
        noise = random.gauss(0, comp_config["variance"])
        multiplier = 1.0 + comp_config["bias"] + noise

        # Premium brands — LuxeShop positions even higher
        if product["brand_tier"] == "premium" and comp_name == "LuxeShop":
            multiplier += 0.07

        # Value products — BargainMart is more aggressive
        if product["brand_tier"] == "value" and comp_name == "BargainMart":
            multiplier -= 0.05

        comp_price = round(base * max(0.5, min(2.0, multiplier)), 2)

        # 5% chance a competitor is out of stock (no listing)
        if random.random() < 0.05:
            continue

        observations.append({
            "product_id": product["id"],
            "competitor": comp_name,
            "price": comp_price,
            "currency": "USD",
            "our_price": base,
            "price_vs_ours_pct": round((comp_price - base) / base * 100, 2),
            "scraped_at": scraped_at,
            "url": f"https://{comp_name.lower().replace(' ', '')}.example.com/p/{product['id'].lower()}"
        })

output = {
    "scraped_at": scraped_at,
    "total_observations": len(observations),
    "competitors": list(competitors.keys()),
    "products_scraped": len(products),
    "observations": observations
}

with open("data/competitor-prices.json", "w") as f:
    json.dump(output, f, indent=2)

print(f"Scraped {len(observations)} competitor price observations across {len(products)} products")
PYEOF
