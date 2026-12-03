# M5 scalping mode — test results

Branch: `feature/m5-scalping-mode`. EA version 1.20.

The request was to add an M5 scalping engine to lift the number of quality
opportunities on a $480 Exness account, keeping the H1 breakout as an option.
The engine was built and it does generate many more trades. **On Exness gold
data it also loses money at every deposit size tested.** The H1 mode stays
profitable. Those two facts are the whole report.

## Test setup

| | |
|---|---|
| Instrument | Exness `XAUUSD` (contract 100, 3 digits, point 0.001) |
| Period | 2026-01-01 → 2026-11-01 (10 months) |
| Model | 1 (every tick from M1 OHLC), real spread |
| History quality | 99% |
| Leverage | 1:2000 |
| Costs | Exness raw spread (~139 points at scan time), no commission |

Model 4 (real ticks) was not used here: on this server real-tick history only
starts 2026-09-11, which would have left 80% of the window on generated ticks.
Model 1 over ten months is the more honest comparison.

## Results

| Mode | Chart TF | Deposit | Trades | Win % | PF | Net | Max DD |
|---|---|---|---|---|---|---|---|
| **Scalp (S/R breakout + retest)** | M5 | $480 | 11 | 36.4 | 1.10 | **+2.25** | 4.4% |
| **Scalp (S/R breakout + retest)** | M5 | $5,000 | 627 | 30.9 | **0.87** | **−1,414.27** | 40.5% |
| **Breakout (Donchian)** | H1 | $5,000 | 47 | 40.4 | **1.35** | **+270.51** | 3.6% |

The scalp mode produced 627 trades against 47 for the breakout — thirteen times
the opportunity count — and turned $5,000 into $3,586.

## Why it loses

The arithmetic is not subtle. Average win $47.04, average loss $24.34, so the
payoff ratio is 1.93:1. A strategy with a 1.93 payoff ratio needs to win

    1 / (1 + 1.93) = 34.1%

of the time to break even. The scalp wins **30.9%**. It is short by 3.2
percentage points on every single trade, which over 627 trades is
−$1,414. Both directions lose: shorts win 37.3%, longs only 25.1%.

This is not a cost-accounting artifact that a tighter stop or a wider target
would fix. It is the signal itself having no edge on M5 gold. Note that the
cost gate fired only 7 times: with a 1.5×ATR M5 stop near $4.80 and a $0.139
spread, cost is 0.029R — comfortably inside the 0.08R limit. The losses are
not spread; they are a 31% hit rate on a 2:1 target.

I deliberately did **not** tune the M5 parameters against this window. Fitting
`InpStopAtrMult`, `InpSRBufferAtr` and `InpMinBarsBetween` until the equity
curve turns up would produce a backtest that describes 2026 gold and nothing
else. A parameter sweep on a 10-month sample with 627 trades is precisely the
setup that manufactures overfits.

## The $480 question

The scalp mode *can* trade a $480 account, which the H1 mode cannot — M5 stops
are tighter, so 0.01 lot sometimes fits under the $3.60 budget. It happened 11
times in ten months, against **1,021 skips**:

```
XauBreakoutEA: trade skipped - 0.75% of 480.00 equity is 3.60, but the
minimum 0.01 lot risks 4.80 over a 4.80 stop (4797 points).
Need 1.20 more risk budget or a 25% tighter stop.
```

Typical M5 stop at gold ~3,650 is $4.80 (1.5 × ATR(14) ≈ 1.5 × $3.20). Sizing
that safely needs

    $4.80 / 0.0075 = $640

so **$480 is still short by about $160**, and 11 trades is not a sample anyone
should draw a conclusion from. The 36% win rate on those 11 trades is noise.

## What is in the branch

New, all off by default only where it makes sense:

- `InpMode` — `MODE_SCALP_M5` (default) or `MODE_BREAKOUT_H1` (legacy).
- Pivot-based S/R detection (`InpSRPivotWing`, `InpSRLookbackBars`), breakout
  with an ATR buffer (`InpSRBufferAtr`) and retest entries
  (`InpSRRetestTolAtr`, `InpSRRetestWindow`).
- EMA 50/200 read on the chart TF in scalp mode, H4 in breakout mode.
- RSI momentum confirmation (already present, unchanged).
- Volatility band as ATR % of price (`InpMinAtrPercent`, `InpMaxAtrPercent`) —
  a percentage, not points, so it means the same thing at any broker.
- Frequency caps (`InpMaxTradesPerDay`, `InpMinBarsBetween`).
- Skip diagnostics that print the actual money: budget vs minimum-lot risk.

Unchanged on purpose: risk manager, news guard, ATR stop/TP, break-even,
trailing, session filter, cost gate, daily loss cap, position cap.

## Recommendation

1. Keep `MODE_BREAKOUT_H1` as the deployed mode. It is the only variant with a
   positive edge in this repo's tests, and it survives 3× costs in the Python
   harness.
2. Treat `MODE_SCALP_M5` as a research scaffold. It is useful for exploring
   entry logic, not for funding.
3. If the goal is genuinely more trades on $480, the binding constraint is
   contract size, not strategy: a cent account gives 100× finer sizing and
   makes 0.75% risk fit at 0.01 lots. That is the cheap fix; another entry
   engine is not.
4. Any future M5 work should be validated on a walk-forward split before it is
   believed, not on this single window.
