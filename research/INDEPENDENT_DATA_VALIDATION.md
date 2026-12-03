# Validation on independent data (HistData, not Exness)

Research only. No rule changed, no filter added, no parameter tuned on these
results, PR #5 not merged. Risk 0.75%, demo guard on, M5 research-only.

**Purpose:** test whether the H1 and M5 modes behave the same way on price data
from a source that has nothing to do with the broker the EA was developed on.
If the conclusions survive a different feed, they are about the strategy. If
they do not, they were about the data.

**Result: they survive, with one honest exception.** H1 is roughly breakeven in
2022–2024 and clearly profitable in 2025 on both feeds. M5 loses money in both
windows on both feeds once realistic costs are charged. The exception is that
the 2022–2024 H1 window flips sign between brokers (−$259 on Exness, +$54 on
HistData) — both are effectively zero.

## 1. The data

| | Exness (existing) | HistData (new) |
|---|---|---|
| Source | broker's own MT5 server | HistData.com, an independent vendor |
| Instrument | XAUUSD spot | XAUUSD spot |
| Bars | H1, 2021-10 → 2026-12 | M1, 2022-01 → 2025-12 |
| M1 bars | n/a | 1,373,103 |
| Trading days | — | 1,239 (median 1,379 of 1,440 minutes) |
| Gaps > 12 h | — | 211, all weekend/holiday; largest 74 h |
| Overlap window used | 2022-01 → 2025-12 | 2022-01 → 2025-12 |

2026 is not yet published by HistData (the download token comes back empty for
the current year), so the independent sample stops at 2025-12-31. Both windows
are therefore 2022-01-01→2024-12-31 (IS) and 2025-01-01→2025-12-31 (OOS).

Dukascopy was tried first as a second independent source. Its API rate-limited
this host to roughly one file a minute, which made a four-year M1 pull
impractical, so it was dropped. HistData publishes one M1 file per year, which
made the whole job five requests.

## 2. Agreement between the two feeds

Hourly log-returns, matched bar for bar:

| Window | Correlation |
|---|---|
| All overlapping hours | **0.926** |
| Winter months only | 0.979 |
| Summer months only | 0.976 |

Two different brokers agreeing at 0.98 on hourly returns is a strong match; the
residual is bid/ask noise and different tick aggregation. Bar shape statistics
are also close:

| | Exness H1 | HistData H1 |
|---|---|---|
| Bars | 30,589 | 22,904 |
| Close in top 35% of range, given a bull bar | 68.1% | 67.2% |
| Body ≥ 0.25 ATR, given a bull bar | 63.3% | 63.0% |
| Median bar range | $5.71 | $4.83 |

So this is genuinely the same instrument, not a proxy, and not a different
market wearing the same ticker.

## 3. Four traps found while building the test (all fixed)

Worth recording, because each one silently produces believable but wrong
numbers.

1. **Timezone.** HistData stamps bars in US Eastern *with* DST; this broker's
   server clock is UTC. Assuming a fixed UTC−5 put every bar 2 h out in winter
   and 4 h out in summer. The cross-correlation table showed exactly that split
   (best lag −2 h in winter, −4 h in summer, correlation 0.995 and 0.976). After
   converting properly through `America/New_York` → UTC, the best lag is 0 h at
   correlation 0.98. **Before the fix the EA traded a session window shifted by
   hours and produced zero trades in six months of 2022** — which is exactly
   what a wrong clock looks like.
2. **Tick value.** A custom symbol is created with `tick_value = 0`, so the risk
   manager refuses to size anything. Set explicitly to 0.1 (0.001 × 100 oz).
3. **Margin.** Custom symbols do not inherit account leverage, so every entry
   was charged full notional and rejected with "not enough money". Fixed by
   setting an initial margin rate of 0.0005 (1:2000).
4. **Tester cache.** The strategy tester caches the agent's symbol bases. After
   changing the spread, the next run silently reused the old bars and reported
   numbers that had not moved. Every run in the final table was made after
   deleting `Tester/Agent-*/bases`. Two earlier "spread sensitivity" runs were
   discarded because of this.

A fifth, self-inflicted one: gold has three digits, so "25 points" is $0.025,
not $0.25. My first import used 14 and 25 points and understated the spread by
10×. The numbers below use 140 points ($0.14, matching the broker's observed
average) and 250 points ($0.25, a retail-standard spread).

## 4. Cost model

| Component | Treatment |
|---|---|
| Spread | $0.14 fixed (main), $0.25 fixed (sensitivity); applied per M1 bar |
| Commission | $0 (Exness charges none; kept at zero on both feeds for comparability) |
| Swap | −572.8 points per lot per day on longs, 0 on shorts — the broker's rates, set on the custom symbol so the tester books them |
| Slippage | $0.10/oz per side, charged on entry and exit on actual volume |

Slippage is applied outside the tester by `backtest_report.py`, which recomputes
every trade and both direction buckets. It is symmetric and applies to winners
and losers alike.

Note on win rates: the slippage charge flips a large share of trades from
tiny winners to tiny losers, because many exits land near breakeven. That is
why win% drops sharply between the "no slippage" and "with slippage" columns
while net profit moves only modestly. Net profit is the number to read.

## 5. No future information

- **Signals.** `NewBar()` gates all signal logic to the first tick of a new bar;
  every indicator read uses index 1 (the bar that just closed). There are three
  `CopyBuffer(handle, 0, 1, …)` calls in the signal path and no index-0 price
  reads. Trailing runs per tick against live quotes, which is not future data.
- **Test calculations.** H1 and M5 bars are aggregated from M1 minutes that fall
  inside their own interval, so no bar contains a price from after its close.
  Timestamps are the bar open, matching MT5.
- **This study's own analysis.** Nothing in this document is computed from
  forward-looking data. (The one place look-ahead did creep in — the earlier
  ER20 regime study — was found and corrected in
  `TREND_PERSISTENCE_STUDY.md`; no ER20/ER120 measure is used here at all.)

## 6. Results

All figures: $5,000 start, 0.75% risk, $0.14 spread, swap applied,
$0.10/oz/side slippage. Same EA binary, same `.set`, same dates on both feeds.

### H1, in-sample 2022-01-01 → 2024-12-31

| | Exness | HistData |
|---|---|---|
| Trades | 186 | 186 |
| Win % | 49.5% | 51.1% |
| Profit factor | 0.92 | **1.02** |
| Net | **−259.32** | **+53.94** |
| Max equity DD | — | 550.74 (9.6%) |
| Longs | 127, −513.99 | 120, −220.48 |
| Shorts | 59, +254.67 | 66, +274.42 |

Both are flat. The trade counts match to the unit, the direction split is
similar, and the sign of the total differs by about $300 on a $5,000 account
over three years. Neither feed supports a claim that 2022–2024 was profitable.

### H1, out-of-sample 2025-01-01 → 2025-12-31

| | Exness | HistData |
|---|---|---|
| Trades | 88 | 92 |
| Win % | 54.5% | 54.4% |
| Profit factor | 1.36 | **1.65** |
| Net | **+437.40** | **+849.73** |
| Max equity DD | — | 327.91 (5.8%) |
| Longs | 88, +437.40 | 91, +887.37 |
| Shorts | 0, 0.00 | 1, −37.64 |

Both feeds profitable, both with almost no shorts. **The 2025 result is a
long-only gold uptrend capture.** That is the single most important caveat in
this document: the out-of-sample edge is one direction in one trending year, and
an EA that only made money buying in 2025 has not demonstrated it can survive a
down year.

### M5, in-sample 2022-01-01 → 2024-12-31

| | Exness | HistData |
|---|---|---|
| Trades | 2,214 | 1,277 |
| Win % | 47.4% | 47.3% |
| Profit factor | 0.83 | 0.89 |
| Net | **−7,885.76** | **−3,067.35** |
| Max equity DD | — | 1,244.16 (18.4%) |
| Longs | 1,185, −3,806.33 | 646, −492.98 |
| Shorts | 1,029, −4,079.43 | 631, −2,574.37 |

### M5, out-of-sample 2025

| | Exness | HistData |
|---|---|---|
| Trades | 1,051 | 982 |
| Win % | 48.5% | 48.3% |
| Profit factor | 0.99 | 0.95 |
| Net | **−280.31** | **−1,256.01** |
| Max equity DD | — | 2,572.52 (35.1%) |
| Longs | 654, −270.90 | 617, −477.40 |
| Shorts | 397, −9.41 | 365, −778.61 |

M5 loses in every one of the four cells. Without slippage it looks mildly
positive on both feeds (PF 1.04–1.12), which is the trap: M5's gross edge is
smaller than the cost of trading it. At 1,000–2,200 trades per window the
slippage bill is several thousand dollars, and a 35% drawdown accompanies it.

## 7. Spread sensitivity (H1, HistData)

| Window | $0.14 spread | $0.25 spread |
|---|---|---|
| IS 2022–2024 | PF 1.02, +53.94 | PF 0.92, −246.86 |
| OOS 2025 | PF 1.65, +849.73 | PF 1.26, +482.69 |

H1 survives a $0.25 spread but gives up roughly half its 2025 profit and turns
2022–2024 negative. This is consistent with the EA's own cost gate, which
refuses entries whose cost exceeds 0.08R: at wide spreads the marginal trades
are simply not taken, and the ones that remain are the ones with wide stops.

M5 was not re-run at $0.25; it already fails at $0.14, and the direction of the
sensitivity is not in doubt.

## 8. What replicates and what does not

**Replicates across brokers:**

- Trade frequency (H1: 186 vs 186 in IS; 88 vs 92 in OOS).
- The long/short balance, including the near-total absence of shorts in 2025.
- H1 being flat-to-slightly-positive in 2022–2024.
- H1 being profitable in 2025.
- M5 losing money after realistic costs, in both windows, on both feeds.
- M5's gross edge being positive before costs and erased by them.

**Does not replicate:**

- The sign of the 2022–2024 H1 result (−$259 vs +$54). Both are noise around
  zero, but a $300 swing on 186 trades is a reminder that per-year results on
  this EA are not stable enough to argue about.
- The magnitude of 2025 (+$437 vs +$850). Same direction, nearly double the
  size. Part of this is trade count (92 vs 88) and part is path.

## 9. Limitations

1. **One OOS year, one direction.** 2025 was a strong gold uptrend and both
   feeds traded it almost exclusively long. This is not evidence of robustness
   across regimes.
2. **No commission on either feed.** Exness charges none; HistData is a data
   source with no execution. A raw-spread account with $7/lot round-turn
   commission would cost roughly $0.07/oz extra — material for M5, modest for H1.
3. **Fixed spread.** Real gold spread widens around news and the rollover. A
   fixed $0.14 is generous during those windows.
4. **Model 1 ticks.** Both feeds were tested with "every tick" generated from M1
   OHLC, not real tick data. Bar-level fidelity, identical on both sides, so the
   comparison is fair, but absolute results are not tick-accurate.
5. **HistData is a vendor, not a broker.** It aggregates from broker feeds. It is
   independent of Exness, which is what was needed, but it is not a second
   executable venue.
6. **Custom-symbol tester caveats.** Margin rate is a fixed 0.0005 rather than
   price-linked; at $4,300 gold this is slightly more permissive than a real
   1:2000 account.
7. **2026 is missing** from the independent sample.

## 10. Verdict

- **H1 is the only mode with a case.** It is flat over three years and positive
  in the one out-of-sample year, on two independent feeds. The 2025 profit is
  long-only, so the honest description is "captures a gold uptrend", not
  "has an edge in all conditions".
- **M5 should not be traded.** Four cells, two feeds, all negative after
  realistic costs, with a 35% drawdown in the best of them.
- **The earlier conclusion that M5 fails survives independent validation.** This
  is now the strongest result in the project, because it holds on data the EA
  has never seen.
- **Nothing here justifies changing a rule**, and nothing was changed.

## 11. Reproducing it

```
Scripts/ExportBars.mq5      # any timeframe to CSV
Scripts/ImportSymbol.mq5    # CSV -> custom MT5 symbol (spread, swap, tick value)
Scripts/SetProps.mq5        # margin rate (custom symbols ignore account leverage)
Scripts/ListSymbols.mq5     # diagnostics: confirm the symbol is registered
Scripts/DiagConfirm.mq5     # per-gate confirmation pass rates, feed vs feed
scripts/backtest_report.py  # costs, direction split, per-trade reconciliation
```

The tester config must use `Model=1`, and `Tester/Agent-*/bases` must be deleted
before each run whenever the underlying bars change.
