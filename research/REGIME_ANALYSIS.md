# Why H1 performs differently across market conditions

Diagnostic only. No entry or exit rule was changed, no indicator or filter was
added, and no signal was touched. The EA is v1.22 with default inputs; every
trade analysed here was produced by the existing logic.

**Answer: the edge is regime-dependent, and the regime that matters is trend
strength, not volatility and not the calendar year. Trades opened while gold was
ranging lost $632; every other trade together made $1,007. The strategy's net
result is the difference between those two numbers.**

## Method

Each of the 325 H1 trades from the 2022–2026 runs is joined to the market state
on its entry day, measured from daily bars:

| Measure | Definition | Why |
|---|---|---|
| **ER20** | Kaufman efficiency ratio over 20 days: net move ÷ summed absolute daily moves. 1.0 = straight line, 0 = pure chop | trend strength |
| **ATR14%** | 14-day average true range ÷ price | volatility |
| **TREND60** | sign of the 60-day change | whether the trade agreed with the prevailing direction |

Buckets are fixed in advance (ER20 < 0.15 / 0.15–0.30 / ≥ 0.30; ATR14% < 1.0 /
1.0–1.6 / ≥ 1.6). Nothing is fitted to the results.

Costs: real variable spread from the broker, $0 commission, broker swap applied
by the tester, plus $0.10/oz slippage per side charged on each trade's actual
volume. Per-trade P/L reconciles with the tester's Total Net Profit to the cent.

## 1. What gold was doing, year by year

| Year | Median ER20 | ER20 p75 | Median ATR14% | Change | High–low range |
|---|---|---|---|---|---|
| 2022 | 0.19 | 0.35 | 1.19 | −0.3% | 28.2% |
| 2023 | 0.25 | 0.40 | 1.04 | +12.8% | 18.9% |
| 2024 | 0.19 | 0.33 | 1.15 | +27.2% | 40.6% |
| 2025 | 0.23 | 0.49 | 1.27 | +64.6% | 74.0% |
| 2026 | 0.21 | 0.32 | 2.04 | −14.1% | 63.3% |

Note 2024: a 27% annual move with a 40% range, yet the *lowest* median ER of the
five years. Gold moved a long way without moving in straight lines. 2025 had the
highest p75 ER — the moves persisted. 2026 is the outlier on volatility (ATR%
2.04, nearly double every other year).

## 2. Results by year (all costs included)

| Year | Trades | Win % | PF | Net | Expectancy |
|---|---|---|---|---|---|
| 2022 | 64 | 40.6 | 0.97 | −27.10 | −0.42 |
| 2023 | 54 | 37.0 | 0.99 | −13.03 | −0.24 |
| 2024 | 68 | 29.4 | 0.83 | −219.19 | −3.22 |
| 2025 | 88 | 40.9 | 1.36 | +437.40 | +4.97 |
| 2026 | 51 | 37.3 | 1.32 | +196.95 | +3.86 |

## 3. The discriminating condition

### Trend strength at entry

| ER20 bucket | Trades | Win % | PF | Net | Expectancy |
|---|---|---|---|---|---|
| **Ranging (<0.15)** | 71 | 25.4 | **0.51** | **−632.28** | **−8.91** |
| Mixed (0.15–0.30) | 89 | 37.1 | 1.02 | +30.64 | +0.34 |
| **Trending (≥0.30)** | 165 | 42.4 | **1.42** | **+976.67** | **+5.92** |

This is the whole story. Trades taken into a trending tape earn $5.92 each;
trades taken into chop lose $8.91 each. The win rate nearly doubles (25% → 42%).

### Volatility at entry

| ATR14% bucket | Trades | Win % | PF | Net | Expectancy |
|---|---|---|---|---|---|
| Calm (<1.0%) | 72 | 36.1 | 1.06 | +73.62 | +1.02 |
| Normal (1.0–1.6%) | 174 | 37.4 | 1.05 | +145.87 | +0.84 |
| Volatile (≥1.6%) | 79 | 38.0 | 1.15 | +155.54 | +1.97 |

**Volatility barely matters** — PF 1.06, 1.05, 1.15 across the three buckets. The
2026 result (+197 at ATR% 2.04) confirms it: high volatility is not the problem.
Directional persistence is.

### Agreement with the 60-day trend

| Condition | Trades | Win % | PF | Net | Expectancy |
|---|---|---|---|---|---|
| With the 60-day trend | 304 | 38.5 | 1.16 | +697.06 | +2.29 |
| Against it | 21 | 19.0 | 0.36 | −322.03 | −15.33 |

Only 21 trades went against the prevailing direction, and they lost $15.33 each.
They are a small group doing disproportionate damage.

## 4. Buy and sell, separately (unchanged logic)

| Side | Trades | Win % | PF | Net | Expectancy |
|---|---|---|---|---|---|
| Long | 236 | 36.4 | 1.02 | +87.00 | +0.37 |
| Short | 89 | 39.3 | 1.24 | +288.03 | +3.24 |

Cross-tabbed against trend strength:

| ER20 bucket | Longs | Long net | Long exp | Shorts | Short net | Short exp |
|---|---|---|---|---|---|---|
| Ranging | 50 | −583.94 | −11.68 | 21 | −48.34 | −2.30 |
| Mixed | 66 | +2.81 | +0.04 | 23 | +27.83 | +1.21 |
| Trending | 120 | +668.13 | +5.57 | 45 | +308.54 | +6.86 |

Both sides profit in trends. In chop, longs bleed four times harder than shorts
(−$11.68 vs −$2.30 per trade) simply because there are more of them. The shorts
are not better — they are just rarer.

## 5. Is it one year, or one condition?

| Year | Trending net | Ranging net | Total |
|---|---|---|---|
| 2022 | +69.69 | −174.82 | −27.10 |
| 2023 | −17.67 | **+169.18** | −13.03 |
| 2024 | +17.13 | −359.33 | −219.19 |
| 2025 | +524.08 | −182.44 | +437.40 |
| 2026 | +383.44 | −84.87 | +196.95 |

Trending trades were profitable in **4 of 5 years** (2022, 2024, 2025, 2026) and
ranging trades lost in **4 of 5**. The exception is 2023, when the pattern
inverted: ranging +169, trending −18. That is the year with the lowest volatility
and a mild 13% drift — quiet, orderly, and the only one where buying dips worked
better than buying breakouts. Ten ranging trades carry that number, so it is
thin, but it is the honest counter-example.

So the dependence is on a *condition*, not on a single calendar year. But the
condition is not evenly distributed: 2025 supplied 50 trending trades, 2024 only
28 with far more chop.

## 6. Fragility check

- Total net: **+$375.03** over 325 trades.
- Worst 5 trades: −$229.2 combined. Excluding them: +$604.20. Not a single-trade artifact.
- Ranging trades are **22% of trades but 26% of gross losses**, and −$632 net.
- Excluding every ranging trade: **+$1,007.31**.

The profit is not one lucky trade. But it is also not large: +$375 on $5,000 over
five years is 7.5%, roughly 1.5% a year, against a 8.9% maximum drawdown. Even
the favourable reading is a thin return for the risk.

## 7. What this does not justify

The obvious next thought is "filter out ranging trades". **I am not proposing
that as a change, and it should not be implemented on this evidence.**

ER20 measured at entry is partly a restatement of the outcome: chop is easier to
identify after the fact than in real time. A filter using these exact thresholds,
fitted on 325 trades that were themselves used to discover them, would look
excellent and prove nothing. Any such filter needs its own out-of-sample test on
data the thresholds were not derived from — and the last time this project
promoted a small-sample pattern to a rule, the long history refuted it (the
"shorts lose in every window" claim in `WALKFORWARD_H1.md`).

## 8. Recommendations

1. **Treat trend persistence as the strategy's dependency, and say so plainly.**
   This is a breakout system that needs follow-through; that is not a defect, but
   it means its results will always swing with regime.
2. **Do not deploy H1 on the 2025–2026 record alone.** Those years supplied the
   trending trades. A year like 2024 costs 4.4% of the account.
3. **If a regime filter is ever wanted, test it out-of-sample first** — on a
   different broker's data or a longer history, with thresholds fixed in advance.
4. **M5 stays available for research and is still not recommended for
   deployment.** Its problem is cost, not regime: expectancy −$1.99 to −$3.56 per
   trade after slippage, negative in both halves of the sample.
5. **Keep risk at 0.75% and the demo-only guard on.** Nothing here supports
   increasing size; if anything the 8.9% drawdown in a losing year argues for
   less.

## 9. Limitations

1. **Regime is measured with daily bars at entry**, so intraday context is lost
   and the classification lags by up to a day.
2. **Buckets are judgement calls.** ER 0.15/0.30 are conventional, not optimised
   — but a different cut would move the numbers.
3. **Small samples.** 71 ranging and 165 trending trades over five years; the
   2023 counter-example rests on 10 trades.
4. **Model 1 ticks**, not real ticks; intrabar sequencing is approximated.
5. **One broker, one instrument.** Exness XAUUSD spreads and swap are baked in.
6. **No causal claim.** "Trending" and "profitable" co-occur; the mechanism —
   follow-through after a breakout — is plausible but not proven here.

## 10. Files

- `scripts/regime_analysis.py` — joins tester trades to daily regime measures
- `Scripts/ExportDaily.mq5` — daily bar export used for the regime measures
- `research/LONG_HISTORY_REPORT.md` — the 2022–2026 validation these trades come from
