# Dynamic Pricer

Autonomous dynamic pricing pipeline — competitor monitoring, demand elasticity analysis, A/B testing, automated price optimization, and revenue tracking.

## What It Does

This pipeline runs daily to maximize revenue by:
1. Scraping competitor prices across 20 products
2. Analyzing market positioning and competitive intelligence
3. Computing demand elasticity via log-log regression on 90-day sales history
4. Optimizing price recommendations within business constraints
5. Designing and simulating A/B tests for each price change
6. Evaluating statistical significance and issuing deploy/extend/rollback verdicts
7. Deploying winning prices or rolling back failures
8. Publishing a comprehensive pricing analytics report

## Workflow Diagram

```
┌─────────────────────────────────────────────────────────────────────────┐
│                     DAILY PRICE OPTIMIZATION                            │
└─────────────────────────────────────────────────────────────────────────┘

  [scrape-competitors] ──► [analyze-market] ──► [compute-elasticity]
        (cmd)                (market-researcher)        (cmd)
                                                          │
                                                          ▼
                                                  [optimize-prices]
                                                 (pricing-strategist)
                                                          │
                                                          ▼
                                                  [design-ab-test]  ◄──┐
                                                   (test-designer)     │ extend-test
                                                          │             │ (max 2x)
                                                          ▼             │
                                                  [simulate-test]       │
                                                        (cmd)           │
                                                          │             │
                                                          ▼             │
                                                  [evaluate-results] ───┤
                                                  (revenue-analyst)     │
                                                   DECISION PHASE       │
                                                 /         |         \  │
                                    deploy-winner    extend-test   rollback
                                         │                │            │
                                         ▼                └────────────┘
                                  [deploy-prices]                │
                                       (cmd)               [rollback-prices]
                                         │                       (cmd)
                                         └──────────┬────────────┘
                                                    ▼
                                            [generate-report]
                                            (pricing-reporter)


┌─────────────────────────────────────────────────────────────────────────┐
│                     COMPETITOR MONITOR (every 6h)                       │
└─────────────────────────────────────────────────────────────────────────┘

  [scrape-competitors] ──► [analyze-market] ──► [generate-report]
```

## Quick Start

```bash
cd workflows/dynamic-pricer

# Run the full daily optimization
ao daemon start
ao workflow run daily-optimization

# Run quick competitor check only
ao workflow run competitor-monitor

# Watch live
ao daemon stream --pretty
```

## Agents

| Agent | Model | Role |
|---|---|---|
| **market-researcher** | claude-haiku-4-5 | Analyzes competitor prices, calculates competitive index, identifies market positioning |
| **pricing-strategist** | claude-sonnet-4-6 | Calculates optimal price points using elasticity + competitive data, applies business constraints |
| **test-designer** | claude-haiku-4-5 | Designs statistically rigorous A/B test configs — traffic splits, sample sizes, guardrails |
| **revenue-analyst** | claude-sonnet-4-6 | Evaluates test results, issues deploy/extend/rollback verdicts per product and aggregate |
| **pricing-reporter** | claude-sonnet-4-6 | Compiles comprehensive pricing analytics report with revenue impact projections |

## AO Features Demonstrated

- **Scheduled workflows** — competitor monitoring every 6 hours, full optimization at 6am daily
- **Command phases** — bash/Python scripts for elasticity calculation and test simulation
- **Multi-agent pipeline** — 5 specialized agents with distinct roles and models
- **Decision contracts** — revenue analyst issues structured verdicts with required fields
- **Phase routing** — rework loop for extend-test (max 2 attempts), separate rollback path
- **Mixed model usage** — Haiku for data-processing agents, Sonnet for strategic decisions
- **Config-driven behavior** — pricing rules, thresholds, A/B defaults all externalized to YAML

## Requirements

### API Keys
None required — this example uses local scripts and filesystem only.

### Tools
- Python 3 (stdlib only — `math`, `json`, `statistics`, `random`)
- Bash

### MCP Servers
| Server | Package | Purpose |
|---|---|---|
| filesystem | `@modelcontextprotocol/server-filesystem` | Read config files, write data artifacts |
| sequential-thinking | `@modelcontextprotocol/server-sequential-thinking` | Structured reasoning for complex decisions |

## Directory Structure

```
dynamic-pricer/
├── .ao/workflows/
│   ├── agents.yaml          # 5 agent profiles
│   ├── phases.yaml          # 10 phases
│   ├── workflows.yaml       # daily-optimization + competitor-monitor
│   ├── schedules.yaml       # 6am daily + every 6h cron
│   └── mcp-servers.yaml     # filesystem + sequential-thinking
├── config/
│   ├── products.yaml        # 20-product catalog with costs and brand tiers
│   ├── pricing-rules.yaml   # Business constraints (max change, margin floors)
│   ├── ab-test-defaults.yaml # Statistical test parameters
│   └── decision-thresholds.yaml # Deploy/extend/rollback thresholds
├── scripts/
│   ├── scrape-competitors.sh  # Simulates competitor price collection
│   ├── compute-elasticity.sh  # Python log-log regression for elasticity
│   ├── simulate-test.sh       # Monte Carlo A/B test simulation
│   ├── deploy-prices.sh       # Deploys winning prices + archives history
│   └── rollback-prices.sh     # Reverts to last-deployed prices
├── data/
│   └── history/
│       ├── sales-data.json    # 90 days of simulated sales history
│       └── last-deployed.json # Current production prices (rollback target)
└── reports/                   # Generated pricing reports
```
