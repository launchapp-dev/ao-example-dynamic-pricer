# Dynamic Pricing Engine Pipeline — Build Plan

## Overview

An autonomous dynamic pricing system for an e-commerce company that monitors competitor prices, analyzes demand elasticity, calculates optimal price points, designs A/B test configurations, evaluates test results, and deploys winning prices — with automated rollback on negative revenue signals.

This example demonstrates AO as a **revenue optimization engine** — a production pricing pipeline that could run daily to maximize margin while staying competitive.

## Data Flow

```
scripts/scrape-competitors.sh (simulate competitor price collection)
    → data/competitor-prices.json
        → market-researcher agent (analyze-market phase)
            → data/market-analysis.json
                → scripts/compute-elasticity.sh (demand elasticity calculation)
                    → data/elasticity-scores.json
                        → pricing-strategist agent (optimize-prices phase)
                            → data/price-recommendations.json
                                → test-designer agent (design-ab-test phase)
                                    → data/ab-test-config.json
                                        → scripts/simulate-test.sh (run A/B test simulation)
                                            → data/test-results.json
                                                → revenue-analyst agent (evaluate-results phase) — DECISION
                                                    │
                                                    ├─ deploy-winner → scripts/deploy-prices.sh → data/deployed-prices.json
                                                    │                    → reporter agent (generate-report)
                                                    ├─ extend-test → (rework to design-ab-test)
                                                    └─ rollback → scripts/rollback-prices.sh → data/rollback-log.json
                                                                    → reporter agent (generate-report)
```

## Agents

| Agent | Model | Role |
|---|---|---|
| **market-researcher** | claude-haiku-4-5 | Analyzes competitor pricing data, identifies market positioning |
| **pricing-strategist** | claude-sonnet-4-6 | Calculates optimal prices using elasticity data and market analysis |
| **test-designer** | claude-haiku-4-5 | Designs A/B test configurations — control/variant splits, duration, metrics |
| **revenue-analyst** | claude-sonnet-4-6 | Evaluates A/B test results, issues deploy/extend/rollback verdict |
| **pricing-reporter** | claude-sonnet-4-6 | Compiles pricing analytics reports with revenue impact |

## Phases

### 1. `scrape-competitors` (command)
- Runs `scripts/scrape-competitors.sh` to simulate competitor price collection
- Reads product catalog from `config/products.yaml`
- Produces `data/competitor-prices.json` with structured price observations
- Each observation: product_id, competitor, price, currency, url, scraped_at
- Simulates prices from 4 competitors across 20 products

### 2. `analyze-market` (agent: market-researcher)
- Reads `data/competitor-prices.json` + `config/products.yaml`
- Reads historical prices from `data/history/` for trend context
- Analyzes: price positioning (cheapest/premium/mid), price movements, competitor strategy signals
- Identifies products where current prices are significantly above/below market
- Calculates competitive index per product (own price / avg competitor price)
- Writes `data/market-analysis.json`

### 3. `compute-elasticity` (command)
- Runs `scripts/compute-elasticity.sh` — Python script for demand elasticity modeling
- Reads `data/history/sales-data.json` (seeded historical sales volumes + prices)
- Calculates price elasticity coefficient per product using log-log regression
- Identifies elastic products (|e| > 1) vs inelastic products (|e| < 1)
- Estimates revenue-maximizing price point per product
- Writes `data/elasticity-scores.json`

### 4. `optimize-prices` (agent: pricing-strategist)
- Reads `data/market-analysis.json` + `data/elasticity-scores.json` + `config/pricing-rules.yaml`
- Uses sequential-thinking MCP for structured price optimization
- For each product, recommends: new_price, change_pct, expected_revenue_impact, confidence
- Applies constraints from pricing-rules.yaml:
  - max single-day change: 15%
  - minimum margin floor (never price below cost + 10%)
  - premium brand products: never go below competitor average
  - promotional products: can undercut by up to 20%
- Writes `data/price-recommendations.json`

### 5. `design-ab-test` (agent: test-designer)
- Reads `data/price-recommendations.json` + `config/ab-test-defaults.yaml`
- Designs A/B test configuration for each price change:
  - Control group: current price, Variant group: recommended price
  - Traffic split (default 50/50, smaller for high-risk changes)
  - Minimum sample size per variant (calculated from expected effect size)
  - Test duration (based on traffic volume and required statistical power)
  - Primary metric: revenue per visitor, Secondary: conversion rate, AOV
  - Guardrail metrics: cart abandonment rate, return rate
- Writes `data/ab-test-config.json`

### 6. `simulate-test` (command)
- Runs `scripts/simulate-test.sh` — Python simulation of A/B test results
- Reads `data/ab-test-config.json` + `data/elasticity-scores.json`
- Generates realistic test outcomes using elasticity coefficients + noise
- Calculates per-product: p-value, confidence interval, lift, revenue delta
- Some products will show clear winners, some inconclusive, some negative
- Writes `data/test-results.json`

### 7. `evaluate-results` (agent: revenue-analyst) — DECISION PHASE
- Reads `data/test-results.json` + `data/price-recommendations.json` + `config/decision-thresholds.yaml`
- Uses sequential-thinking MCP to evaluate each test outcome:
  - Statistical significance: p-value < 0.05
  - Practical significance: lift > 1% revenue per visitor
  - Guardrail check: no metric degraded > 2% vs control
  - Portfolio impact: aggregate revenue change across all products
- Issues verdict per product AND aggregate:
  - `deploy-winner`: test is significant + positive, deploy the variant price
  - `extend-test`: promising but inconclusive, needs more data
  - `rollback`: negative result or guardrail violation, revert to current price
- Overall verdict determines workflow routing
- Writes `data/evaluation-results.json` with verdict, reasoning, evidence

### 8. `deploy-prices` (command) — only on deploy-winner
- Runs `scripts/deploy-prices.sh`
- Reads `data/evaluation-results.json` to get winning prices
- "Deploys" prices by writing `data/deployed-prices.json` (simulates API call)
- Logs deployment: product_id, old_price, new_price, change_pct, deployed_at
- Archives current prices to `data/history/`

### 9. `rollback-prices` (command) — only on rollback
- Runs `scripts/rollback-prices.sh`
- Reverts to previous prices from `data/history/last-deployed.json`
- Logs rollback: product_id, reverted_from, reverted_to, reason, timestamp
- Writes `data/rollback-log.json`

### 10. `generate-report` (agent: pricing-reporter)
- Reads all data artifacts
- Compiles comprehensive pricing analytics report:
  - Market position summary (competitive index heatmap)
  - Elasticity insights (elastic vs inelastic product breakdown)
  - A/B test results summary (winners, losers, inconclusive)
  - Revenue impact projection (expected daily/monthly revenue change)
  - Price change history (trailing 30 days)
  - Recommendations for next optimization cycle
- Writes `reports/pricing-report-YYYY-MM-DD.md`

## Workflow Routing

### `daily-optimization` (default)
```
scrape-competitors → analyze-market → compute-elasticity → optimize-prices
    → design-ab-test → simulate-test → evaluate-results
        ├─ deploy-winner → deploy-prices → generate-report
        ├─ extend-test → (rework to design-ab-test, max 2 attempts)
        └─ rollback → rollback-prices → generate-report
```

### `competitor-monitor` (scheduled — every 6 hours)
```
scrape-competitors → analyze-market → generate-report
```
Quick competitor check without full optimization cycle.

## MCP Servers

| Server | Purpose |
|---|---|
| `filesystem` | Read config, write data artifacts, write reports |
| `sequential-thinking` | Structured reasoning for price optimization and test evaluation |
| `fetch` | Could be used for real competitor scraping in production |

## Config Files

### `config/products.yaml`
- Product catalog: 20 products across 4 categories (electronics, apparel, home, accessories)
- Each: id, name, category, current_price, cost, min_margin, brand_tier (premium/standard/value)

### `config/pricing-rules.yaml`
- Max daily price change: 15%
- Minimum margin: cost + 10%
- Premium products: never below competitor average
- Value products: can undercut by up to 20%
- Promotional override rules

### `config/ab-test-defaults.yaml`
- Default traffic split: 50/50
- Minimum test duration: 3 days
- Required statistical power: 0.8
- Significance level: 0.05
- Guardrail degradation threshold: 2%

### `config/decision-thresholds.yaml`
- Deploy: p-value < 0.05, lift > 1%, no guardrail violations
- Extend: 0.05 < p-value < 0.15, or lift 0.5-1%
- Rollback: negative lift, or any guardrail violated > 2%

## Scripts

### `scripts/scrape-competitors.sh`
- Reads `config/products.yaml`, generates realistic competitor prices
- 4 competitors: BargainMart (undercuts 5-15%), PrimeGoods (matches +/- 5%), LuxeShop (premiums 10-25%), QuickBuy (random +/- 10%)
- Outputs structured JSON

### `scripts/compute-elasticity.sh`
- Python script: log-log regression on historical sales data
- Produces elasticity coefficient, R-squared, revenue-maximizing price per product
- Requires Python 3 with only stdlib (math, json, statistics)

### `scripts/simulate-test.sh`
- Python script: Monte Carlo simulation of A/B test
- Uses elasticity coefficients to generate realistic conversion/revenue data
- Adds realistic noise and statistical variation
- Some tests designed to succeed, some to fail, some inconclusive

### `scripts/deploy-prices.sh`
- Reads evaluation results, "deploys" winning prices
- Archives old prices to history/

### `scripts/rollback-prices.sh`
- Reads last deployed prices from history, reverts

## Sample Data

### `data/history/sales-data.json`
- 90 days of simulated sales data per product
- Columns: date, product_id, price, units_sold, revenue
- Includes natural price variation from past manual adjustments
- Some products have clear elastic demand, others are inelastic

### `data/history/last-deployed.json`
- Current production prices (used as rollback target)

## Key AO Features Demonstrated

1. **Scheduled workflows** — competitor monitoring every 6 hours, full optimization daily
2. **Command phases** — real Python scripts for elasticity calculation and test simulation
3. **Multi-agent pipeline** — 5 specialized agents with distinct roles
4. **Decision contracts** — revenue analyst issues deploy/extend/rollback verdicts
5. **Phase routing** — rework loop for inconclusive tests, rollback path for failures
6. **Mixed model usage** — Haiku for data processing, Sonnet for strategic decisions
7. **Config-driven behavior** — pricing rules, thresholds, and products all configurable
