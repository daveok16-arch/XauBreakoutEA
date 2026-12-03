# Walk-forward validation — H1 breakout vs out-of-sample

Question: does the H1 breakout's in-sample profit survive on data it was not
measured on?

**Answer: not demonstrated.** One of the two out-of-sample windows holds and one
fails, and the confidence intervals on every window include zero. The honest
statement is that H1 is *not proven* to have an edge, not that it is profitable.

## Test configuration

| | |
|---|---|
| EA | `XauBreakoutEA` v1.22 |
| Mode | `MODE_BREAKOUT_H1` (H1 chart), `MODE_SCALP_M5` (M5 chart) |
| Instrument | Exness `XAUUSD`, contract 100, 3 digits |
| Model | 1 — every tick generated from M1 OHLC |
| Deposit | $5,000, leverage 1:2000 |
| History quality | 99–100% |
| Spread | real, variable, taken from the broker's own history |
| Commission | $0 (`InpCommPerLotUSD = 0`) |
| Slippage | **not modelled by the tester**; applied afterwards at $0.10/oz per side |
| Inputs | all defaults |

Default inputs in force: risk 0.75%, stop 1.5×ATR, target 2R, EMA 50/200 trend,
RSI 55/45, session 07:00–20:00 server, cost gate 0.08R, one position, daily loss
cap 2%, break-even at 1R, trailing from 1.25R at 2×ATR. Reversal, recovery and
time-based exits all disabled (`InpTimeStopBars = 0`).

Slippage is charged as `2 × $0.10 × volume × 100` per trade — entry and exit, on
the actual volume of each trade. That is roughly a third of the spread per side.

## Folds

Chronological, no shuffling. Each in-sample window ends where its out-of-sample
window begins.

| Fold | In-sample | Out-of-sample |
|---|---|---|
| A | 2026-01-01 → 2026-06-30 | 2026-07-01 → 2026-11-01 |
| B | 2026-01-01 → 2026-08-31 | 2026-09-01 → 2026-11-01 |

Fold B's OOS window sits inside fold A's, so the two OOS results are not
independent. With ten months of history there is no way to make them
independent without shrinking them below usefulness.

## Results — H1, with $0.10/oz slippage

| Window | Trades | Win % | PF | Net | Max DD | Avg win | Avg loss |
|---|---|---|---|---|---|---|---|
| A in-sample | 27 | 55.6 | 1.15 | +46.05 | 2.5% | 23.60 | −25.44 |
| **A out-of-sample** | 22 | 54.5 | **1.15** | **+42.61** | 3.1% | 27.67 | −28.55 |
| B in-sample | 36 | 55.6 | 1.33 | +140.49 | 3.0% | 28.26 | −26.32 |
| **B out-of-sample** | 13 | 53.9 | **0.70** | **−51.83** | 3.2% | 17.25 | −28.27 |

Without slippage the same runs give PF 1.17 / 1.17 / 1.35 / 0.71. Slippage
costs about $4 per window, which is small against a $46 net — the result is not
slippage-sensitive at this size.

### Long vs short

| Window | Longs | Long win % | Long net | Shorts | Short win % | Short net |
|---|---|---|---|---|---|---|
| A IS | 14 | 36 | +82.16 | 13 | 23 | −36.11 |
| A OOS | 6 | 67 | +105.51 | 16 | 38 | −62.90 |
| B IS | 20 | 45 | +187.67 | 16 | 25 | −47.18 |
| B OOS | **0** | — | 0.00 | 13 | 38 | −51.83 |

Two patterns hold across all four windows: **shorts lose every time**, and the
long side carries the profit whenever it trades at all. In fold B's OOS window
the H4 trend filter permitted no longs for three months, and the strategy's
entire profit engine was absent.

## Statistical reality

Bootstrapping each window's trade sequence 10,000 times (slippage included):

| Window | Trades | Net | Median PF | 5–95% net | P(net > 0) |
|---|---|---|---|---|---|
| A IS | 27 | +46.05 | 1.13 | −222 to +332 | 59.3% |
| A OOS | 22 | +42.61 | 1.14 | −207 to +294 | 59.8% |
| B IS | 36 | +140.49 | 1.33 | −185 to +483 | 75.6% |
| B OOS | 13 | −51.83 | 0.68 | −203 to +111 | 29.0% |

Every interval contains zero. The best window gives a 76% chance of being
positive — a coin-flip-plus, not an edge you can size a business on. A 13-trade
window cannot demonstrate anything either way.

This is the part that matters: **PF 1.16 on 22 trades is not evidence of
profitability**, and neither is PF 0.70 on 13 trades evidence of failure. Both
are noise around zero.

## M5, same folds

| Window | Trades | Win % | PF | Net | Max DD |
|---|---|---|---|---|---|
| A IS (Jan–Jun) | 505 | 44.4 | 0.70 | −2,260.66 | 46.9% |
| A OOS (Jul–Nov) | 350 | 47.4 | 0.90 | −636.88 | 15.6% |

M5 loses in-sample and out-of-sample, on both sides, with and without slippage.
There is nothing to validate here — a strategy that fails in-sample does not
earn an out-of-sample test.

## A testing failure worth recording

The first batch of six runs silently produced results from **MT5's built-in
"Moving Average" sample EA**, not this EA. A shell-escaping bug wrote
`Expert=XauBreakoutEA\\XauBreakoutEA.ex5` with a doubled backslash into the
tester config; MT5 could not resolve the path and fell back to the default
expert without error. The giveaway was two different date ranges producing
byte-identical reports, and a 6% win rate with $6,372 average wins.

Every report in this document was re-verified against its own header
(`Expert: XauBreakoutEA`, correct `Period:` and plausible `Bars:`) before any
number was used. `scripts/backtest_report.py` also reconciles the trade count
from the summary against the deals table, which is what caught a zero-profit
trade being dropped.

## Verdict

- **H1 out-of-sample profitability is not demonstrated.** Fold A holds its PF,
  fold B collapses from 1.33 to 0.70. One pass and one fail on 22 and 13 trades
  is not a result.
- **No claim of profitability is supported by these numbers.** Every bootstrap
  interval spans zero.
- The one consistent signal is structural, not statistical: shorts lose in four
  of four windows, and the long side is what makes money. That is worth
  investigating before any further parameter work — but it is a hypothesis from
  62 trades, not a finding.
- **M5 fails in both windows** and needs no further validation in its current
  form.

What would change this: more history. Ten months of gold at one trade per week
cannot answer the question. Either extend the window to several years of H1
data, or accept that this strategy's edge cannot be established at this trade
frequency and stop spending effort on it.
