# Demo deployment record

Forward testing on the user's Exness **demo** account. No strategy change, no
rule change, PR #5 still open and unmerged.

## Account (verified from the terminal, not assumed)

| Field | Value |
|---|---|
| Login | 477847603 |
| Server | Exness-MT5Trial9 |
| Company | Exness Technologies Ltd |
| **Account type** | **DEMO** (`ACCOUNT_TRADE_MODE_DEMO`; journal: "demo account - hedging mode") |
| Currency | USD |
| Balance / equity | 503.46 / 503.46 |
| Leverage | 1:2000 |
| Account trading allowed | true |
| Expert trading allowed | true |
| Terminal trading allowed (Algo Trading) | true |

## XAUUSD contract (verified)

| Field | Value |
|---|---|
| Path | Pro\Forex\XAUUSD |
| Digits / point | 3 / 0.001 |
| Contract size | 100 oz |
| Tick size / value | 0.001 / $0.10 |
| Volume min / step / max | 0.01 / 0.01 / 200.00 |
| Stops level / freeze | 0 / 0 |
| Spread at check | 140 points ($0.14) |
| Symbol trade mode | FULL |
| Swap long / short | -572.80 / 0.00 points |
| Bid / ask at check | 3753.302 / 3753.442 |

## Deployment

| Setting | Value |
|---|---|
| EA | `XauBreakoutEA\XauBreakoutEA.ex5` (unmodified) |
| Chart | XAUUSD, **H1** |
| Mode | **MODE_BREAKOUT_H1** (`mode=BREAKOUT, trendTF=PERIOD_H4`) |
| Risk | 0.75% per trade |
| Max positions | 1 |
| Max daily loss | 2.00% |
| Max total risk | 3.00% |
| Cost gate | 0.08R |
| Demo-only guard | `InpDemoOnly=true` (confirmed in the init log) |
| Preset | `MQL5/Presets/XauBreakoutEA.set` (53 inputs read) |
| Magic | 20261003 |

Mode choice: H1 breakout, not M5. M5 lost money in all four independent-data
cells and is not deployed. The EA's compiled default is M5, so the preset
explicitly sets `InpMode=0` — this was caught and corrected during deployment
(the first attach silently loaded defaults and logged `mode=SCALP_M5`).

## Init log (verbatim)

```
XauBreakoutEA symbol check: XAUUSD contract=100.0 digits=3 point=0.00100 ticksize=0.00100 tickvalue=0.10000 pointvalue/lot=0.10000 bid=3740.81
XauBreakoutEA account check: 477847603, DEMO, balance 503.46, leverage 1:2000
XauBreakoutEA init on XAUUSD, digits=3, point=0.00100, tickvalue=0.10000
XauBreakoutEA mode=BREAKOUT, trendTF=PERIOD_H4, EMA 50/200, risk=0.75%, stop=1.50xATR, RR=2.00, minLot=0.01, equity=503.46
XauBreakoutEA WARNING: minimum 0.01 lot risks 44.36 over a 44.36 stop, but 0.75% of 503.46 equity is 3.78. Signals will be skipped until balance grows or the stop tightens.
XauBreakoutEA: entry blocked by high-impact news filter
```

Journal:

```
'477847603': trading has been enabled, demo account - hedging mode
'477847603': balance management has been disabled - demo account
53 inputs read from expert 'XauBreakoutEA\XauBreakoutEA.ex5' set file "...\MQL5\Presets\XauBreakoutEA.set"
expert XauBreakoutEA (XAUUSD,H1) loaded successfully
```

## The blocking issue: minimum lot exceeds the risk budget

The EA is running and evaluating signals, but **it cannot legally place a trade
on this balance** — by design.

- H1 ATR(14) at deploy time: ~29.5 points ($29.5)
- Stop = 1.5 × ATR ≈ $44.4
- 0.01 lots = 1 oz, so the loss at that stop ≈ **$44.36**
- 0.75% of $503.46 = **$3.78**
- Ratio: **11.7× over budget**

`CRiskManager::NormalizeLots()` floors the size and returns 0 when it falls
below the broker minimum; it never rounds up. The caller then logs the skip and
returns. So every signal is rejected with the WARNING above and **no position is
opened**. That is the protection working as intended, not a malfunction.

Balance needed for a 0.01-lot trade at this volatility: 44.36 / 0.0075 ≈ **$5,915**.
Equivalently, at $503 the stop would have to be ~$3.78, i.e. ATR ≈ 2.5 points,
which does not occur on gold H1.

Options, none applied without approval:

1. Reset the demo balance to ~$6,000+ (demo only, no real money involved).
2. Approve a higher `InpRiskPercent` for the demo (would breach the 0.75% rule).
3. Leave it running as-is: it monitors, logs skips, and trades nothing.

## Environment caveat

MT5 runs under Wine inside this container. The EA keeps running while the
container is alive; if the container stops, forward testing stops. For
weeks-long unattended testing it should run on a machine that stays up (or the
MT5 VPS the terminal itself suggests).

## Evidence files

- `research/deployment_evidence/01_terminal.png` — terminal, balance, chart
- `research/deployment_evidence/04_experts_tab.png` — Experts log: account DEMO, mode, risk, min-lot warning
- `research/deployment_evidence/05_journal_tab.png` — Journal: "demo account - hedging mode", preset loaded
- `research/deployment_evidence/03_chart.png` — XAUUSD H1 chart with EA attached
