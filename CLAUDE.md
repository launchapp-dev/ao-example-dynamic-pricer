# Dynamic Pricer — Project Context

This is an autonomous dynamic pricing engine that runs a full optimization cycle: competitor scraping → market analysis → demand elasticity → price optimization → A/B testing → statistical evaluation → deployment or rollback.

## Key Files

### Config (read-only for agents)
- `config/products.yaml` — 20-product catalog: id, name, category, current_price, cost, min_margin, brand_tier
- `config/pricing-rules.yaml` — Business constraints: max 15% daily change, margin floors, brand rules
- `config/ab-test-defaults.yaml` — A/B test parameters: traffic split, significance level, test duration
- `config/decision-thresholds.yaml` — Verdict thresholds: p-value cutoffs, lift requirements

### Data (written by pipeline, read by agents)
- `data/competitor-prices.json` — Raw competitor price observations (4 competitors, 20 products)
- `data/market-analysis.json` — Competitive index, market position, competitor strategies
- `data/elasticity-scores.json` — Demand elasticity coefficients and revenue-maximizing prices
- `data/price-recommendations.json` — Optimized price recommendations with confidence scores
- `data/ab-test-config.json` — A/B test configurations per product
- `data/test-results.json` — Simulated test outcomes: p-values, lift, confidence intervals
- `data/evaluation-results.json` — Per-product verdicts with reasoning
- `data/deployed-prices.json` — Successfully deployed price changes (if deploy-winner)
- `data/rollback-log.json` — Rollback actions taken (if rollback verdict)
- `data/history/sales-data.json` — 90-day historical sales for elasticity modeling
- `data/history/last-deployed.json` — Current production prices (rollback target)

### Reports
- `reports/pricing-report-YYYY-MM-DD.md` — Generated pricing analytics report

## Workflow Logic

The `daily-optimization` workflow runs the full cycle. The key decision point is `evaluate-results`:
- **deploy-winner**: Proceeds to `deploy-prices` then `generate-report`
- **extend-test**: Loops back to `design-ab-test` (max 2 times), then proceeds to deploy or rollback
- **rollback**: Proceeds to `rollback-prices` then `generate-report`

The `competitor-monitor` workflow is lighter — just scrape + analyze + report, no pricing changes.

## Agent Notes

### market-researcher
- Focus on competitive intelligence, not pricing strategy
- Calculate competitive_index = our_price / avg_competitor_price
- Flag products with index > 1.15 (overpriced) or < 0.85 (underpriced)

### pricing-strategist
- Start from elasticity-derived optimal price, adjust for competitive position
- ALWAYS check pricing-rules.yaml constraints before recommending any change
- Use sequential-thinking for products with conflicting signals (elastic but premium brand)

### test-designer
- Reduce traffic split for large price changes (e.g., 70/30 instead of 50/50 for >10% changes)
- Calculate minimum sample size based on expected effect size from elasticity coefficient
- Set guardrails: cart abandonment and return rate max +2% vs control

### revenue-analyst
- This is a DECISION phase — output MUST end with a JSON verdict on the last line
- Write evaluation-results.json FIRST, then emit the verdict JSON
- Apply thresholds from config/decision-thresholds.yaml strictly
- Consider portfolio impact: a few rollbacks don't invalidate the whole cycle

### pricing-reporter
- Use markdown tables for market position and test results
- Calculate projected revenue impact in both daily and monthly terms
- Always include "next cycle recommendations" section
