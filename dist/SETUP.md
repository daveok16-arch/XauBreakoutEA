# XauBreakoutEA — drop-in package

Everything needed to run the EA on **your own** MT5 (Winlator, PC, or VPS).
Demo account only. No grid, no martingale, every position carries a hard stop.

## Contents

```
MQL5/Experts/XauBreakoutEA/XauBreakoutEA.mq5   EA source
MQL5/Include/RiskManager.mqh                   sizing, exposure and daily-loss guards
MQL5/Include/NewsGuard.mqh                     economic-calendar blackout
MQL5/Presets/XauBreakoutEA.set                 tested inputs (H1 breakout, 0.75%, demo-only)
MQL5/Scripts/AccountCheck.mq5                  pre-flight: account type, contract, min-lot risk
SETUP.md                                       this file
```

No `.ex5` is included on purpose. The one sitting in the repo is dated 1 Dec
while the source changed on 3 Dec, so it is stale. Compile from source — it
takes seconds.

## Install

1. In MT5: **File → Open Data Folder**. This opens your `MQL5` root.
2. Extract the `MQL5` folder from this zip over it and allow merging.
3. Open **MetaEditor**, load `Experts/XauBreakoutEA/XauBreakoutEA.mq5`, press **F7**.
   Expect `0 errors, 0 warnings`. If `RiskManager.mqh` / `NewsGuard.mqh` are not
   found, step 2 put them in the wrong place — they must be in `MQL5/Include/`.
4. Restart the terminal, or right-click **Navigator → Refresh**.
5. Open an **XAUUSD, H1** chart.
6. Drag `XauBreakoutEA` from Navigator onto the chart. In the dialog tick
   **Allow Algo Trading** and press OK.
7. In the EA dialog go to the **Inputs** tab → **Load** → `XauBreakoutEA.set`.
8. Confirm the toolbar **Algo Trading** button is green.

## Verify before you trust it

Run `AccountCheck` once (drag it onto the chart). It writes `account_check.txt`
to `MQL5/Files/`. Check the account line says **DEMO**, and note the
`min_lot / min_risk / budget` line at the bottom.

Then read the **Experts** tab. You should see:

```
XauBreakoutEA symbol check: XAUUSD contract=100.0 digits=3 point=0.00100 ...
XauBreakoutEA account check: <login>, DEMO, balance <x>, leverage 1:<y>
XauBreakoutEA mode=BREAKOUT, trendTF=PERIOD_H4, EMA 50/200, risk=0.75%, stop=1.50xATR, RR=2.00, minLot=0.01
```

If `mode=` says `SCALP_M5`, the preset did not load. M5 is the compiled default
and it lost money on independent data — do not run it. Fix the preset before
going further.

If the account line does not say **DEMO**, the EA will refuse to start
(`InpDemoOnly=true`). That is intended.

## The minimum-lot trap (read this)

The EA sizes from the real stop distance and **floors** to the broker's lot
step. When the risk-based size falls below the minimum it returns 0, logs a
warning, and **skips the trade**. It never rounds up.

On a small account that means it will simply not trade:

```
H1 ATR ~29.5  ->  stop 1.5xATR ~44.4  ->  0.01 lot risks ~44.4
0.75% of 503.46 equity = 3.78          ->  11.7x over budget -> SKIP
```

You will see this in the Experts tab:

```
XauBreakoutEA WARNING: minimum 0.01 lot risks 44.36 over a 44.36 stop,
but 0.75% of 503.46 equity is 3.78. Signals will be skipped until balance
grows or the stop tightens.
```

Balance needed for a legal 0.01-lot trade at that volatility: `44.36 / 0.0075`
≈ **5,900 USD**. Below that, the honest options are to fund the demo or accept
that it will not trade. Do not raise the risk percentage to force a trade.

## What "running" looks like

Signal logic runs only on **completed bars**, so the EA writes to the Experts
tab about once per H1 bar, plus on events. Silence between bars is normal. If
you want proof it is alive, watch for a line at the top of each hour.

On a live chart it will also print `entry blocked by high-impact news filter`
around economic releases — that is the calendar guard working.

## Settings you should leave alone

| Input | Value | Why |
|---|---|---|
| `InpDemoOnly` | true | refuses non-demo accounts |
| `InpRiskPercent` | 0.75 | your rule |
| `InpMaxPositions` | 1 | one position at a time |
| `InpMaxDailyLossPct` | 2.00 | daily circuit breaker |
| `InpMaxCostR` | 0.08 | spread/slippage must stay under 8% of risk |
| `InpMode` | `MODE_BREAKOUT_H1` | the only mode with a case |

`InpMaxSpreadPoints` is `0` (hard cap disabled) in the tested configuration —
spread is controlled by `InpMaxCostR`. Set it only if you accept a config that
was not the one validated.

## Gotchas

- The **Load** dialog in the Inputs tab reads from `MQL5/Presets/`. Putting a
  `.set` in `MQL5/Profiles/Tester/` will not show up there — and a startup
  config pointing at the wrong path silently loads defaults instead.
- The news filter uses the built-in calendar, so the terminal must be online.
- Custom symbols from the earlier research (`XAUUSD_HD`, `XAUUSD_HD250`) are
  not part of this package; you only need the broker's own `XAUUSD`.

## Status

Forward testing has not happened yet in any durable way. One short run on a
demo account confirmed the wiring (account DEMO, mode BREAKOUT, 0.75%, guards
firing) but it was inside a temporary container that was destroyed. Treat this
package as the start of the forward test, not the continuation of one.
