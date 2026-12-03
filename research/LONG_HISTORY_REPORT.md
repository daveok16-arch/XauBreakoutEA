# Long-history validation — XAUUSD, 2022–2026

Scope: the longest reliable XAUUSD history this broker provides, H1 and M5 tested
separately, chronological in-sample and out-of-sample, with spread, commission,
swap and slippage accounted for. No strategy changes.

**Bottom line: neither mode demonstrates a stable edge. H1 lost in 2022–2024 and
made money in 2025–2026; M5 loses in both periods and is destroyed by slippage.
Nothing here supports a profitability claim.**

## 1. What data actually exists

Measured with `Scripts/DataAudit.mq5` against the Exness terminal, not assumed
from a requested date range:

| Series | Bars held | First bar | Note |
|---|---|---|---|
| M1 | 100,000 | 2026-08-24 | chart "max bars" cap; tester reaches deeper |
| M5 | 100,000 | 2025-07-08 | same cap |
| H1 | 13,411 | 2024-08-28 | full chart series |

The Strategy Tester can reach back to 2015, but asking for it reveals the real
limit:

| Requested window | H1 bars | History quality |
|---|---|---|
| 2015-01-01 → 2025-12-31 | 27,199 | **64%** |
| 2022-01-01 → 2022-12-31 | 5,908 | **99%** |
| 2023 | 5,887 | 99% |
| 2024 | 5,909 | 99% |
| 2025 | 5,890 | 99% |

Below 2022 the terminal gap-fills and synthesises ticks; 64% quality means most
of that history is reconstruction, not market data. **2022-01-01 is the start of
the reliable record**, giving 4 years 10 months for both H1 and M5 at 98–99%.

Gap profile (H1, full chart series): 586 gaps over one hour, 122 over one day,
largest 74 hours. Those align with weekends and holidays, not data corruption.

Contract facts from the same audit: digits 3, contract 100 oz, spread ~140
points, **swap long −572.8 points per lot per day**, swap short 0, stops level 0.

## 2. Configuration

| | |
|---|---|
| EA | `XauBreakoutEA` v1.22, all default inputs |
| Risk | 0.75% per trade, `OrderCalcProfit()` sizing, no upward rounding |
| Deposit / leverage | $5,000 / 1:2000 |
| Model | 1 — every tick generated from M1 OHLC |
| Spread | real, variable, from broker history |
| Commission | $0 |
| Swap | applied by the tester from the broker's schedule |
| Slippage | not modelled by the tester — charged afterwards, see below |

Slippage is charged as `2 × slip × volume × 100` per trade (entry and exit) on
each trade's actual volume. Three levels are reported: 0, $0.05 and $0.10 per
oz per side. The spread is already inside the tester's fill prices, so this is
slippage *on top* of spread.

## 3. Verification that the intended EA ran

Every report was checked against its own header before any number was used:

| Run | Expert field | Period | Bars | Quality |
|---|---|---|---|---|
| H1 IS | `XauBreakoutEA` | H1 2022.01.01–2024.12.31 | 17,704 | 98% |
| H1 OOS | `XauBreakoutEA` | H1 2025.01.01–2026.11.01 | 10,841 | 98% |
| M5 IS | `XauBreakoutEA` | M5 2022.01.01–2024.12.31 | 211,980 | 98% |
| M5 OOS | `XauBreakoutEA` | M5 2025.01.01–2026.11.01 | 129,905 | 98% |

This check exists because an earlier batch silently ran MT5's built-in *Moving
Average* sample EA after a config-escaping bug; see `WALKFORWARD_H1.md`.

Parser integrity: per-trade sums (profit + swap + commission) reconcile with the
tester's own "Total Net Profit" to the cent in all four runs.

## 4. H1 breakout

### Chronological split: IS 2022–2024, OOS 2025–2026

| Window | Trades | Win % | PF | Net | Expectancy | Max DD |
|---|---|---|---|---|---|---|
| **IS** (no slippage) | 186 | 41.9 | 0.98 | −75.72 | −0.41 | 8.9% |
| **IS** ($0.05) | 186 | 36.6 | 0.95 | −167.52 | −0.90 | 8.9% |
| **IS** ($0.10) | 186 | 35.5 | **0.92** | **−259.32** | **−1.39** | 8.9% |
| **OOS** (no slippage) | 139 | 44.6 | 1.38 | +694.35 | +5.00 | 5.6% |
| **OOS** ($0.05) | 139 | 39.6 | 1.36 | +664.35 | +4.78 | 5.6% |
| **OOS** ($0.10) | 139 | 39.6 | **1.34** | **+634.35** | **+4.56** | 5.6% |

### By direction ($0.10 slippage)

| Window | Side | Trades | Win % | Net | Expectancy |
|---|---|---|---|---|---|
| IS | long | 127 | 32.3 | −513.99 | −4.05 |
| IS | short | 59 | 42.4 | +254.67 | +4.32 |
| OOS | long | 109 | 41.3 | +600.99 | +5.51 |
| OOS | short | 30 | 33.3 | +33.36 | +1.11 |

### Year by year (no slippage)

| Year | Trades | Win % | PF | Net |
|---|---|---|---|---|
| 2022 | 64 | 51.6 | 1.10 | +86.04 |
| 2023 | 54 | 46.3 | 1.10 | +90.39 |
| 2024 | 68 | 30.9 | 0.91 | −104.43 |
| 2025 | 88 | 45.5 | 1.46 | +539.69 |
| 2026 (Jan–Nov) | 49 | 55.1 | 1.16 | +95.27 |

### Bootstrap (5,000 resamples, $0.10 slippage)

| Window | Net | 5–95% net | P(net > 0) |
|---|---|---|---|
| IS | −259.32 | −1,118 to +646 | 31.8% |
| OOS | +634.35 | −100 to +1,399 | 91.8% |

## 5. M5 scalping

| Window | Trades | Win % | PF | Net | Expectancy | Max DD |
|---|---|---|---|---|---|---|
| **IS** (no slippage) | 2,214 | 48.6 | 0.97 | −1,056.96 | −0.48 | 36.6% |
| **IS** ($0.05) | 2,214 | 34.3 | 0.90 | −4,471.36 | −2.02 | 36.6% |
| **IS** ($0.10) | 2,214 | 33.5 | **0.83** | **−7,885.76** | **−3.56** | 36.6% |
| **OOS** (no slippage) | 1,919 | 44.6 | 0.98 | −624.46 | −0.33 | 51.6% |
| **OOS** ($0.05) | 1,919 | 34.7 | 0.94 | −2,222.16 | −1.16 | 51.6% |
| **OOS** ($0.10) | 1,919 | 34.4 | **0.91** | **−3,819.86** | **−1.99** | 51.6% |

### By direction ($0.10 slippage)

| Window | Side | Trades | Win % | Net | Expectancy |
|---|---|---|---|---|---|
| IS | long | 1,185 | 34.4 | −3,806.33 | −3.21 |
| IS | short | 1,029 | 32.4 | −4,079.43 | −3.96 |
| OOS | long | 1,097 | 33.7 | −3,217.99 | −2.93 |
| OOS | short | 822 | 35.3 | −601.87 | −0.73 |

Bootstrap P(net > 0) at $0.10 slippage: **IS 0.0%, OOS 3.8%**. This is not a
marginal result — it is a confident loss.

The win rate falling from 48.6% to 33.5% when slippage is applied is the whole
story: M5 stops are roughly $2–3, and $0.20 of round-trip slippage converts a
large share of small winners into losers.

## 6. A correction to what I reported last time

I previously wrote that "shorts lose in 4 of 4 windows" and called it the one
consistent structural pattern. **That was an artifact of a ten-month sample and
the long history refutes it:**

- 2022–2024: shorts were the *profitable* side (+254.67), longs lost (−513.99).
- 2025–2026: it reversed — longs +600.99, shorts +33.36.

There is no stable side asymmetry. I was wrong to elevate a 62-trade observation
to a pattern, and the correction matters because it was heading toward a
strategy change I would have justified with it.

## 7. Limitations

1. **History starts 2022.** Anything earlier is 64% quality gap-fill and should
   not be trusted. 4.8 years is a small sample for a strategy taking ~40 trades
   a year.
2. **Model 1, not real ticks.** Ticks are generated from M1 OHLC. Real tick
   history at this broker only begins 2026-09-11. Intrabar stop/TP sequencing
   inside a minute is therefore an approximation, which flatters results.
3. **Slippage is modelled, not observed.** $0.10/oz per side is an assumption.
   For M5 it is decisive; for H1 it is minor.
4. **Swap is material and asymmetric.** Long gold pays −572.8 points per lot per
   day. H1 longs held for days pay it; the OOS long profit is after swap.
5. **Single broker, single instrument.** Exness XAUUSD only. Spreads and swap
   differ elsewhere.
6. **No walk-forward optimisation.** Parameters were never fitted, so there is
   no IS→OOS degradation to measure — but also no evidence the defaults are
   near-optimal rather than merely not-bad.
7. **Trade counts are small on H1** (186 and 139), so yearly figures (49–88
   trades) are individually meaningless.

## 8. What the numbers say

**H1 is regime-dependent, not validated.** It lost over 2022–2024 (PF 0.92–0.98)
and made money over 2025–2026 (PF 1.34–1.38). The out-of-sample period is
profitable with 92% bootstrap confidence, but it is a single 23-month stretch
during a strong gold trend. A strategy that is negative in-sample and positive
out-of-sample has not been validated — it has been exposed as unstable. The
honest reading is that it works when gold trends and does not when it chops.

**M5 has no edge at all.** Negative before costs, catastrophic after. Its
expectancy is −$1.99 to −$3.56 per trade depending on the window and slippage
assumption. There is no configuration of these results that supports deploying
it.

**Nothing here justifies a profitability claim**, and the earlier statement that
H1 was "the only variant with a measured edge" was too generous — it has a
measured edge *in one regime*.

## 9. Recommendations

1. **Do not deploy M5.** Retire it as a research scaffold or delete it. The
   cost-to-stop ratio on M5 gold (~7% per side) leaves no room for a signal this
   weak.
2. **Do not deploy H1 on these results alone.** 2025–2026 looks good; 2022–2024
   does not. Deploying now means betting that the trending regime persists.
3. **If you continue with H1**, the cheapest decisive test is a demo forward
   run through a choppy period — the EA is already built for it
   (`research/FORWARD_TEST_2026-12-01.md`), and `scripts/forward_report.py`
   produces the report from MT5's own files.
4. **Fix the economics before the signal.** M5 fails on cost, not on direction.
   Any future scalp needs stops where round-trip cost is under ~10% of the stop,
   which on gold means stops of $2+ against a $0.28 round trip — currently
   marginal at best.
5. **Buy more history.** Four years is not enough to separate regime luck from
   edge. A multi-broker dataset back to 2015, or real tick data, would change
   what can be concluded.
6. **Keep the demo guard and the risk limits exactly as they are.** Nothing in
   this study argues for loosening them.

## 10. Files

- `Scripts/DataAudit.mq5` — history depth and gap audit
- `scripts/backtest_report.py` — report parser: direction mapping, swap, slippage
- `research/WALKFORWARD_H1.md` — earlier 10-month walk-forward
- `research/VALIDATION_REPORT.md` — v1.22 bug fixes and requirements audit
