# Can trend persistence be measured before entry?

Research only. The EA is unchanged: no filter added or activated, no threshold
wired into the code, no rule modified. Risk stays 0.75%, the demo guard stays on,
M5 stays research-only, PR #5 is not merged.

**Answer: no, not reliably. Two measures built only from completed candles were
about as accurate as a coin flip at telling trending from ranging markets
(44–53%), and neither predicted the next 20 days' trendiness (Spearman ≈ 0).
Worse, this study found look-ahead bias in my own earlier regime report, which
inflated the effect it described.**

## 1. The measurement and the protocol

Three measures, each computed only from candles that had **completed before the
trade opened**:

| Measure | Input | Look-ahead |
|---|---|---|
| `er_d20_prior` | 20 daily bars, entry day excluded | none |
| `er_h1_120` | last 120 completed H1 bars (5 trading days) | none |
| `er_d20_leaky` | 20 daily bars **including** the entry day | **yes** — kept only to measure the bias in my previous report |

Efficiency ratio = \|close_last − close_first\| ÷ Σ\|daily changes\|. 1.0 is a
straight line, 0.0 is pure chop.

**Outcome label** (used only to score the measure, never as an input):
`fwd_er20`, the efficiency ratio over the 20 daily bars *after* entry.

**Protocol:** IS = 2022–2024 (186 trades), OOS = 2025–2026 (139 trades). The
classification threshold is the **IS median**, frozen before OOS is examined. No
threshold was tuned on the full sample.

Costs: real variable spread, $0 commission, broker swap, plus $0.10/oz slippage
per side on actual volume. Baseline is the unchanged EA over the same trades.

## 2. Look-ahead bias in my earlier report

The previous regime study measured ER20 using `date <= entry day`, which
includes the entry day's **closing** price — unknown when the trade opens. That
is future information, and it sits on top of the trade's own outcome.

| Measure | Spearman vs own trade P/L |
|---|---|
| ER20 including entry day (earlier) | **+0.125** |
| ER20 excluding entry day (correct) | **+0.059** |

The effect halves once the entry day is removed. In bucket terms:

| ER20 bucket | Earlier (leaky) | Corrected (prior) |
|---|---|---|
| Ranging (<0.15) | 71 trades, PF 0.51, **−632.28**, exp −8.91 | 112 trades, PF 0.91, **−161.30**, exp −1.44 |
| Mixed (0.15–0.30) | 89 trades, PF 1.02, +30.64, exp +0.34 | 77 trades, PF 0.80, **−274.80**, exp −3.57 |
| Trending (≥0.30) | 165 trades, PF 1.42, +976.67, exp +5.92 | 136 trades, PF 1.42, +811.13, exp +5.96 |

Two things changed. The ranging loss shrank from −$632 to −$161, so **my earlier
claim that chop costs $632 was overstated roughly fourfold**. And the ordering
stopped being monotonic: the middle bucket is now worse than the bottom one.
"More trend = better" is no longer what the data says.

The trending bucket's PF 1.42 is the one part that survived unchanged.

## 3. Does the measure predict the next regime?

| Measure | IS Spearman | OOS Spearman | All |
|---|---|---|---|
| ER20 (prior days) | −0.112 | +0.036 | −0.036 |
| ER120 (prior H1 bars) | −0.051 | −0.132 | −0.087 |

All effectively zero, and the sign flips between windows. Past trendiness says
nothing about whether the next month will trend.

## 4. Can it classify trending vs ranging in real time?

Threshold = IS median, frozen. Outcome = whether `fwd_er20` landed above or below
its own IS median.

### ER20 prior (threshold 0.211)

| | IS (n=186) | OOS (n=139) |
|---|---|---|
| Accuracy | **44%** | **53%** |
| True trending | 41 | 44 |
| **False trending** (said trending, outcome ranged) | 52 (28%) | 39 (28%) |
| **False ranging** (said ranging, outcome trended) | 53 (28%) | 26 (19%) |
| True ranging | 40 | 30 |

### ER120 H1 (threshold 0.156)

| | IS (n=186) | OOS (n=139) |
|---|---|---|
| Accuracy | **48%** | **47%** |
| True trending | 45 | 31 |
| **False trending** | 48 (26%) | 35 (25%) |
| **False ranging** | 49 (26%) | 39 (28%) |
| True ranging | 44 | 34 |

A coin flip would score 50%. Neither measure beats it in a way that would
survive contact with a different sample. Roughly one trade in four is
misclassified in each direction.

## 5. What a filter would have done (evaluated, not implemented)

Counterfactual: skip the trade when the measure is below the frozen IS-median
threshold. **This is not in the EA and I am not proposing it.**

| Measure | Window | Trades kept | Net | PF | Skipped winners | $ won | Skipped losers | $ lost |
|---|---|---|---|---|---|---|---|---|
| ER20 prior | IS | 93 | +69.65 | 1.04 | 31 | +1,249.40 | 62 | −1,578.37 |
| ER20 prior | OOS | 83 | +643.67 | 1.61 | 19 | +768.36 | 37 | −777.68 |
| ER120 H1 | IS | 93 | −188.66 | 0.88 | 35 | +1,469.18 | 58 | −1,539.84 |
| ER120 H1 | OOS | 66 | +182.44 | 1.20 | 31 | +1,367.46 | 42 | −915.55 |
| **Baseline** | IS | 186 | −259.32 | 0.92 | — | — | — | — |
| **Baseline** | OOS | 139 | +634.35 | 1.34 | — | — | — | — |

The ER20 filter improves IS (−259 → +70) and does **nothing** out of sample
(+634 → +644). That is the signature of a threshold that fits the past and does
not generalise.

The H1-based filter is worse than useless out of sample: it cuts OOS profit from
+634 to +182 by skipping 31 winners worth +1,367.

## 6. The one cut that still looks good — and why I will not claim it

At a threshold of **0.30** the separation holds in both windows:

| Window | prior ER ≥ 0.30 | prior ER < 0.30 |
|---|---|---|
| IS | 71 trades, PF 1.09, +104.70, exp +1.47 | 115 trades, PF 0.81, −364.02, exp −3.17 |
| OOS | 65 trades, PF 1.98, +706.43, exp +10.87 | 74 trades, PF 0.94, −72.08, exp −0.97 |

That looks like a working filter. I am not claiming it, for three reasons:

1. **The threshold is contaminated.** 0.30 came from the bucket boundaries in my
   earlier report, which had already looked at this data — and that report used
   the leaky measure. Choosing it now is selection on the full sample, exactly
   what this study was told not to do.
2. **The OOS economic gain is marginal.** +706 versus a baseline of +634, on
   **half** the trades. The filter mostly reduces activity rather than adding
   profit.
3. **It discards real winners.** OOS it would have skipped 24 winners worth
   +1,047.93 (largest +79.90); IS, 38 winners worth +1,584.46.

A clean test would fix 0.30 in advance and run it on data none of this touched —
another broker, or years not in this sample. Until then it is a hypothesis.

## 7. Verdict

- **Trend persistence cannot be measured reliably in real time** with these
  completed-candle measures. Classification accuracy 44–53%, predictive
  correlation ≈ 0, and the sign flips between windows.
- **My earlier regime report overstated the effect** by using the entry day's
  own bar. The corrected ranging loss is −$161, not −$632, and the buckets are no
  longer monotonic.
- **The strategy's regime sensitivity is real but weaker and less predictable
  than I described.** The trending bucket's PF 1.42 survives the correction; the
  claim that chop is the dominant loss driver does not survive it in the same
  magnitude.
- **No filter is justified by this evidence**, and none was added.

## 8. Limitations

1. **The outcome label is itself an efficiency ratio** over a fixed 20-day
   forward window; a different horizon would give different accuracy numbers.
2. **Small samples** — 186 and 139 trades, split into four cells each.
3. **Two measures only.** I deliberately did not sweep lookbacks or thresholds;
   a sweep would have produced a good-looking cell somewhere by chance.
4. **Daily and H1 bars, Model 1 ticks**; intraday structure below one hour is not
   represented.
5. **One instrument, one broker.** Any persistence effect is gold-specific.
6. **The 0.30 cut was not tested cleanly**, so its apparent strength is
   unverified rather than disproven.

## 9. Recommendations

1. **Do not add a regime filter on this evidence.** It does not generalise, and
   the one threshold that looks good is contaminated.
2. **Treat the earlier regime conclusion as revised.** Chop costs less than
   reported; the buckets are not monotonic; the trending bucket remains the only
   durable pattern.
3. **If this question is pursued**, the clean design is: fix the measure and
   threshold now, then test on a different broker's gold data or on years outside
   2022–2026. Anything tuned on this sample will look better than it is.
4. **Keep the EA as it is** — 0.75% risk, demo guard on, M5 research-only.

## 10. Files

- `scripts/trend_persistence.py` — the study (measures, protocol, counterfactual)
- `Scripts/ExportBars.mq5` — bar export for any timeframe
- `research/REGIME_ANALYSIS.md` — the earlier report this corrects
