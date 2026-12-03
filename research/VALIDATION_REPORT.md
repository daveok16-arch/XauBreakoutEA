# Validation report — v1.22

Scope: audit of the approved feature list, three verified bug fixes, and fresh
backtests. No strategy change. Nothing merged.

## Compilation

```
Result: 0 errors, 0 warnings, 1009 ms elapsed, cpu='X64 Regular'
```

MetaEditor 5, Exness terminal build 6230, Wine 11.23.

## Test setup

| | |
|---|---|
| Instrument | Exness `XAUUSD`, contract 100, 3 digits, point 0.001 |
| Period | 2026-01-01 → 2026-11-01 |
| Model | 1 — every tick generated from M1 OHLC |
| Spread | real, variable, from the broker's history (≈139 points at test time) |
| Commission | `InpCommPerLotUSD = 0` — Exness charges none on this account |
| Slippage | **not modelled** |
| Leverage | 1:2000 |
| History quality | 99% |
| Deposit | $5,000 |

Slippage being unmodelled flatters every number below. The Python harness in
`research/` shows the breakout idea survives a 0.60 spread, but this report does
not include a slippage term.

## Results

| Mode | TF | Trades | Win % | PF | Net | Max DD | Avg win | Avg loss |
|---|---|---|---|---|---|---|---|---|
| `MODE_SCALP_M5` | M5 | 864 | 45.7 | **0.79** | **−2,066.92** | 46.9% | 19.97 | −21.23 |
| `MODE_BREAKOUT_H1` | H1 | 49 | 55.1 | **1.16** | **+95.27** | 3.1% | 25.41 | −26.85 |

### By direction

MT5 books a long's P/L on its closing **sell** deal, so summing by deal type
inverts the picture. The figures below are translated back to trade direction:

| Mode | Longs | Long net | Shorts | Short net |
|---|---|---|---|---|
| M5 | 447 (43.9% won) | **−1,748.99** | 417 (47.7% won) | **−312.77** |
| H1 | 20 (55.0% won) | **+191.87** | 29 (55.2% won) | **−92.61** |

Both sides of the M5 engine lose. On H1 the edge is concentrated in longs; the
short side is a net drag, which on 29 trades is too small a sample to call.

## Why trades were skipped (M5, $5,000)

| Reason | Count |
|---|---|
| Trading session filter | 24,224 |
| Maximum position limit | 5,737 |
| Daily loss limit | 2,817 |
| Spacing rule | 502 |
| Daily trade cap | 74 |
| Volatility spike | 69 |
| Minimum lot (risk budget) | 26 |
| Cost gate (spread/stop) | 7 |

The session filter dominates because the EA evaluates every completed M5 bar and
most fall outside London/NY. That is the filter working, not a fault.

## What moved since the last report, and why

These numbers differ from the v1.20 figures, so here is the reconciliation
rather than a silent replacement:

| | v1.20 | v1.22 | Cause |
|---|---|---|---|
| M5 trades | 627 | 864 | the retest bug fix admits genuine retests the old test wrongly included and vice versa |
| M5 PF | 0.87 | 0.79 | more retest entries; average win fell to $19.97 against a $21.23 loss |
| M5 win % | 30.9 | 45.7 | retest entries close winners more often but much smaller |
| H1 PF | 1.35 | 1.16 | `sym.RefreshRates()` at tick start: break-even and trailing now act on the current tick's prices instead of the previous tick's |
| H1 net | +270.51 | +95.27 | same |

The H1 figure is the one to notice. The earlier PF 1.35 was measured on a build
whose trailing stop read stale prices, which made it look better than it is.
**PF 1.16 is the honest number for the code as it stands**, and it is a much
thinner edge than previously reported.

M5 still loses, and it loses on both sides. The break-even win rate for a 0.94
payoff ratio is 51.5%; the engine delivers 45.7%.

## Verified bugs fixed

1. **Stale prices in trailing.** `ManageTrailing()` runs at the top of `OnTick`
   and reads `sym.Bid()/Ask()`, but nothing refreshed the symbol before it, so
   break-even and trailing decisions used the previous tick's prices. Fixed with
   `sym.RefreshRates()` at tick entry. This is what moved the H1 result.
2. **Silent no-op inputs.** In `MODE_SCALP_M5`, `InpTrendTF`, `InpLookbackBars`,
   `InpSignalMode`, `InpImpulseAtr` and `InpRequireCloseOut` are ignored, with no
   warning. A user setting `InpTrendTF = H1` would see no effect. `OnInit` now
   logs which inputs are inactive in the active mode.
3. **No broker stops-level check.** If the ATR stop fell inside
   `SYMBOL_TRADE_STOPS_LEVEL`, the server would reject the order and the EA
   would log a generic failure. It now skips with an explicit message naming the
   broker minimum.

## Requirements audit

Every item on the approved list is implemented: EMA 50/200 trend, RSI momentum,
completed-bar confirmation, pivot S/R, breakout and retest entries, 1.5×ATR
stop, 2R target, break-even, ATR trailing, frequency caps, sessions, spread and
cost gates, volatility band, news filter, single position, daily loss cap, total
risk cap, `OrderCalcProfit()` sizing, no upward rounding, skip-with-reason,
demo-only guard, no martingale/grid/recovery/averaging.

Deliberately absent, per instruction:

- **Reversal entries** — not implemented. No rules were supplied; nothing fires.
- **Recovery / re-entry after a failed breakout** — not implemented, not
  approved.
- **Partial closes, multiple targets, second entries** — not implemented.

Present but not on the approved list, disabled by default:

- **`InpTimeStopBars` / `InpTimeStopMinR`** — a time-based exit, default `0`
  (off). It predates this round and cannot affect results while off. Say the
  word and I will remove it.

## Signals vs orders vs executions

Nothing in this report is a demo execution. All figures come from the Strategy
Tester, which simulates fills against historical ticks; no order reached a
broker. The only live evidence in this repository remains
`research/FORWARD_TEST_2026-12-01.md`, where the EA connected, generated signals,
and refused to size a trade on a $480 account.

## Recommendation

Do not merge. The M5 engine fails validation on its own terms — 864 trades, PF
0.79, losing on both sides — and the H1 engine's edge is now measured at PF 1.16
rather than 1.35. Both are worth your review before any further work.

The next honest step is not another feature. It is either a walk-forward split
on H1 to see whether PF 1.16 survives out of sample, or a decision that the
feature set is complete and the strategy simply does not have enough edge on
this instrument at these costs.
