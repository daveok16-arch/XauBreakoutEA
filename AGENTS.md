# AGENTS.md

## Project
MQL5 Expert Advisor development. Current target: `Experts/XauBreakoutEA/` — a
transparent XAUUSD breakout EA, structured after the *approach* (not code) of
"Gold Reaper" on the MQL5 Market.

## Layout
- `Experts/XauBreakoutEA/XauBreakoutEA.mq5` — EA entry point (signal + orchestration)
- `Include/RiskManager.mqh` — position sizing, exposure/daily-loss guards
- `Include/NewsGuard.mqh` — economic-calendar blackout filter
- `research/` — Python harness that validates the strategy idea on real gold data
  (COMEX futures `GC=F` as XAUUSD proxy). See `research/FINDINGS.md`.

## Validated findings (research/FINDINGS.md)
The breakout + ATR-stop + percent-risk idea was validated out-of-sample:
- Walk-forward daily: 6/6 folds positive OOS, mean OOS PF 1.79, IS->OOS gap 3.4 pts
- Survives 3x costs (PF 1.53 -> 1.37); bootstrap MC prob(loss) 0.2%
- `stop_atr` is the sensitive parameter; optimum sits at the aggressive edge of
  the tested range, so prefer the wider (1.5x ATR) setting.
Caveat: futures proxy, bar-level fidelity, no news filter in the harness.

## Scalping research (research/MARKET_SCAN.md, research/SCALPER_FINDINGS.md)
Scanned the MQL5 Market XAUUSD scalper listings (public pages only). Findings:
- No listing publishes machine-readable stats; ratings rank marketing, not edge.
- Tested 4 entry families on real gold data with a cost model:
  - breakout and momentum survive to 0.80 spread on H1 (PF 1.13 / 1.10)
  - M1-M5 dies at 0.60 spread: cost/trade is ~5x H1 (0.12R vs 0.025R)
  - reversion is flat (PF 1.00) at every cost; gold trends
  - pullback-limit entry is adversely selected (PF 0.76) - the limit only fills
    when momentum fails. This is the "impulse + correction" entry many vendors sell.
- OOS 60/40 at 0.40 spread: breakout PF 1.22 OOS (DD 8.9%), momentum 1.13 (DD 21%).
- `InpMaxCostR` gate: on M5 removes ~half the trades, PF 1.10->1.16, DD 18->13.6%.
  On H1 it barely binds. It self-adjusts; a fixed point cap does not.
Harness: `python3 research/scalper.py --tf h1|m5`.

## Deployment target: Deriv MT5
The user trades on **Deriv MT5**. See `DERIV_SETUP.md` for the full guide. Key points:
- Use the **Gold** or **Financial** account (real XAUUSD). The **Standard/Derived**
  account has only synthetic indices (Volatility, Boom/Crash) - NOT gold.
- `CRiskManager::Validate()` runs at init: it aborts if contract size, tick value,
  or bid are unusable, and warns on non-100-oz contracts. Sizing is contract-size
  agnostic (uses tick value), so micro contracts stay correct.
- **Minimum-lot trap**: on small accounts the risk-based size can fall below the
  broker minimum and get clamped up, over-risking. Verify on demo.
- Deriv server time offset is disputed in public sources - measure it, don't assume.
- Deriv charges no commission; harness shows the edge survives a 0.60 spread.

## Deployment target: Exness MT5 (verified on demo)
Tested live on `Exness-MT5Trial9` (hedging demo, 359 symbols). See
`research/EXNESS_TEST.md` for the run and its numbers.
- The gold symbol is **`XAUUSD`**, not `XAUUSDm`. `XAUUSDm` does not exist on this
  server; a tester run on it fails with "symbol XAUUSDm not exist".
- Specs: contract 100 oz, 3 digits, point 0.001, tick value $0.10/lot per 0.001,
  min/step volume 0.01, swap long ~-445 per lot. Standard 100-oz, so
  `CRiskManager::Validate()` passes without a warning.
- **Spread is ~139 points = $0.139.** A point-based cap is meaningless across
  brokers (2-digit gold quotes the same spread as 14 points), so
  `InpMaxSpreadPoints` now defaults to 0 and `InpMaxCostR` is the gate that
  travels. Set the point cap only if you know your broker's digit convention.
- **Small accounts cannot trade this.** At $480 with 0.75% risk the size is
  $3.60, but one 0.01 lot against a 1.5xATR gold stop risks ~$5-7. The EA skips
  rather than clamping up (correct), so it takes zero trades. Either fund to
  ~$2,000+ or use a cent account; do not raise risk to make the lot fit.
- Real tick history only goes back to 2026.09.11 on this server, so long
  "real ticks" runs are mostly synthesised - check History Quality in the report.
- Algo Trading must be enabled in the terminal before the EA will run; with it
  off the journal shows "loaded successfully" and nothing else.

## How it maps into a real MT5 install
MetaEditor resolves `<...>` includes against the terminal's `MQL5/` root, so:
- copy `Include/*.mqh`  -> `MQL5/Include/`
- copy `Experts/XauBreakoutEA/` -> `MQL5/Experts/XauBreakoutEA/`
Then compile in MetaEditor (F7). `MQL5/Experts` is what the Navigator shows.

## Strategy modes (v1.20)
`InpMode` selects the engine:
- `MODE_SCALP_M5` (default input) - pivot S/R breakout + retest on the chart
  TF, EMA 50/200 trend, RSI, volatility band, frequency caps.
- `MODE_BREAKOUT_H1` - original Donchian breakout. **Only mode with a
  measured edge.**

Exness XAUUSD, 2026.01-11, Model 1, 99% quality (v1.22, see
research/VALIDATION_REPORT.md):
- scalp M5 @ $5,000: 864 trades, PF 0.79, -$2,066.92, loses on both sides
- breakout H1 @ $5,000: 49 trades, PF 1.16, +$95.27, edge concentrated in longs
- scalp M5 @ $480: ~11 trades, 1,021 min-lot skips; needs ~$787 to size

The v1.20 H1 figure (PF 1.35) was measured while trailing read stale prices.
v1.22 refreshes the symbol per tick, so PF 1.16 is the honest number.

Long history (research/LONG_HISTORY_REPORT.md): reliable data starts 2022
(pre-2022 is 64% quality gap-fill). 2022-2026, $0.10/oz slippage:
- H1 IS 2022-2024: 186 trades, PF 0.92, -259.32, expectancy -1.39
- H1 OOS 2025-2026: 139 trades, PF 1.34, +634.35, expectancy +4.56, P(net>0) 92%
- M5 IS: 2,214 trades, PF 0.83, -7,885.76; M5 OOS: 1,919, PF 0.91, -3,819.86
H1 is regime-dependent, NOT validated: negative 2022-2024, positive 2025-2026.
M5 has no edge at any slippage level (P(net>0) 0-4%).

Regime (research/REGIME_ANALYSIS.md, CORRECTED by TREND_PERSISTENCE_STUDY.md):
the original ER20 used the entry day's own daily bar - look-ahead. With only
completed candles the ranging bucket is -161.30 (not -632.28) and the buckets
are no longer monotonic (mixed -274.80 is worse than ranging). The trending
bucket survives: PF 1.42, +811.13.

Trend persistence is NOT measurable in real time with ER20/ER120: classification
accuracy 44-53% vs 50% coin flip, Spearman vs forward ER ~0 with the sign
flipping between windows. A median-threshold filter improves IS (-259 -> +70) and
does nothing OOS (+634 -> +644). Do not add a regime filter. The 0.30 cut looks
good in both windows but that threshold is contaminated by full-sample
inspection - unverified, not validated.

CORRECTION: the earlier "shorts lose in 4/4 windows" claim was an artifact of a
10-month sample. Over 2022-2024 shorts were the profitable side (+254.67) and
longs lost (-513.99); it reversed in 2025-2026. There is no stable side
asymmetry - do not build a strategy change on it.

M5 is a research scaffold. Do not ship it without a walk-forward split.
Details in `research/SCALPING_M5_RESULTS.md`.

Independent-data validation (research/INDEPENDENT_DATA_VALIDATION.md):
HistData M1 2022-2025 imported as a custom MT5 symbol and tested with the same
EA/.set/dates as Exness. Hourly returns correlate 0.93 (0.98 per season) with
the broker feed, so it is the same instrument, not a proxy. Results:
- H1 IS 2022-2024: Exness PF 0.92 / -259 vs HistData PF 1.02 / +54. Both flat.
- H1 OOS 2025: Exness PF 1.36 / +437 vs HistData PF 1.65 / +850. Both positive,
  but ~100% long on both feeds - it is an uptrend capture, not a general edge.
- M5: negative in all four cells on both feeds at $0.14 spread + $0.10/oz slip
  (Exness -7.9k/-0.3k, HistData -3.1k/-1.3k). M5 is dead; this now holds on data
  the EA has never seen.
- H1 spread sensitivity: $0.25 spread halves 2025 profit and makes 2022-2024
  negative (PF 0.92).
Pipeline traps, all silent: HistData stamps are US Eastern WITH DST (a fixed
UTC-5 shifts bars 2h in winter and 4h in summer and yields zero trades);
custom symbols need tick value, a margin rate (they ignore account leverage),
and `Tester/Agent-*/bases` must be deleted before each run or the tester serves
stale bars. 3-digit gold: 1 point = $0.001, so a "$0.25 spread" is 250 points.

## Design rules (do not violate when extending)
- No grid, no martingale. Every position carries a hard stop loss.
- Position size is derived from the *actual* stop distance (see `LotsForRisk`).
- Signal logic runs only on completed bars (`NewBar()`); trailing runs per tick.
- Never hard-code a broker/symbol suffix; use `_Symbol` and `CSymbolInfo`.
- Marketplace rules: no DLLs. External HTTP requires an allowed URL. The news
  filter uses the built-in calendar to stay compliant.

## Testing workflow (the part that matters)
1. Compile in MetaEditor.
2. Strategy Tester: XAUUSD, **every tick based on real ticks**, real spread +
   commission + swap. "Open prices only" flatters results — don't trust it.
3. Optimize on a train window; validate on an unseen out-of-sample window.
4. Forward-test on a demo account for weeks before any live capital.
5. Perturb inputs ~10%; if the equity curve collapses, it is overfit.

## Environment note: compiling on Linux (works)
MQL5 *can* be compiled here. MetaEditor runs under Wine; the toolchain is:

- Wine **Staging** (`/opt/wine-staging/bin/wine`, 11.23). Debian's stock
  `wine` 10.0 fails: MetaEditor aborts at startup with "A debugger has been
  found running in your system" (its anti-debug scan false-positives under the
  Debian build). Staging does not. Do not downgrade to the distro package.
- Prefix `~/.mt5`, MT5 installed via `mt5setup.exe /auto`.
- The MQL5 standard library (`Include/Trade/...`) only appears after
  `terminal64.exe /portable` has been launched once.
- `scripts/compile_mql5.sh` wires the repo into the MQL5 tree and compiles.
  It maps a space-free `X:` drive, because MetaEditor silently fails when the
  source path contains spaces, and it parses the UTF-16LE log for `Result:`.
- MetaEditor's own exit code is unreliable; the log line is authoritative.

Running the EA still requires a real terminal + broker, which is not available
here — compilation is verified, execution is not.

