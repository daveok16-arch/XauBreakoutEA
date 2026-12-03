# XauBreakoutEA — Exness demo backtest

Date: 2026-11-30
Broker: Exness Technologies Ltd, `Exness-MT5Trial9`, hedging demo, 359 symbols.
Symbol: `XAUUSD` (spot gold, not the futures proxy used elsewhere in `research/`).
Window: 2026-01-01 → 2026-11-01, M15. Deposit 5000 USD, leverage 1:2000.
Tool: MT5 build 6361 Strategy Tester, driven headless through `terminal64.exe /config`.

This is the first run on real broker data rather than the `GC=F` proxy. It answers
two questions: does the edge survive real spreads, and can the EA actually trade
an Exness account?

## Symbol specification (read from the account)

| Field | Value |
|---|---|
| Contract size | 100 oz |
| Digits / point | 3 / 0.001 |
| Tick value | 0.10 USD per 0.001 per lot |
| Min / max / step volume | 0.01 / 200 / 0.01 |
| Spread at probe | 139 points = 0.139 USD |
| Swap long / short | -445.5 / 0.0 |
| Trade mode | full, calc mode forex |

Standard 100-oz contract, so `CRiskManager::Validate()` passed with no warning.

## Results

| Metric | 1-min OHLC | Real ticks |
|---|---|---|
| Total trades | 134 | 134 |
| Net profit | +319.10 (+6.4%) | +315.97 (+6.3%) |
| Profit factor | 1.13 | 1.12 |
| Expected payoff | 2.38 | 2.36 |
| Win rate | 35.8% (48/134) | 35.8% |
| Avg win / avg loss | 59.16 / -29.31 | 59.47 / -29.52 |
| Largest win / loss | 77.38 / -39.63 | 77.67 / -39.81 |
| Max balance DD | 10.47% | 10.72% |
| Max equity DD | 11.59% | 11.84% |
| Recovery factor | 0.53 | 0.52 |
| Sharpe | 2.80 | 4.81 |
| History quality | - | 16% real ticks |

Real tick history on this server begins 2026-09-11, so only the last seven weeks
of the "real ticks" run are genuinely tick-accurate. That the two models land
within 0.01 PF of each other is more informative than the label.

Reproduced on a clean install (fresh Wine prefix, fresh terminal, no `.set` preset
present): identical output, 134 trades / PF 1.13 / +319.10 / 11.59% DD, with the
tester reporting `InpMaxSpreadPoints=0.0` and `InpMaxCostR=0.08` straight from the
EA defaults. The spread fix travels with the source; no per-broker preset needed.

## Reading the numbers

- The payoff ratio is 2.01, as designed (`InpRewardRisk` = 2.0). Break-even win
  rate at 2:1 is 33.3%; actual is 35.8%. The edge is ~2.5 points of win rate,
  which is thin enough that it should be assumed to be noise until a longer
  sample says otherwise.
- Recovery factor 0.52: an 11.8% drawdown buys 6.3% in ten months.
- 134 trades in ten months is ~3/week. This is an intraday breakout, not a
  scalper, despite the M15 timeframe.

## What blocked it before it could trade

**Spread gate.** `InpMaxSpreadPoints` was 60. Exness quotes gold to 3 decimals,
so a normal 0.139 spread reads as 139 points and every entry was refused
(33,420 blocks, zero trades). The cap is now 0 by default and `InpMaxCostR`
(spread as a fraction of stop distance) is the gate, because it is the only one
that means the same thing on a 2-digit and a 3-digit quote.

**Minimum lot.** At the account's real 480 USD balance and 0.75% risk, size is
3.60 USD while the smallest allowed 0.01 lot risks 5-7 USD against a 1.5xATR
stop. All 234 signals that survived the confirmation filters were skipped with
"calculated safe lot size is below broker minimum". The EA declines rather than
clamping up to the minimum, which is the correct behaviour and the reason the
run above needed a 5000 USD deposit. Raising `InpRiskPercent` to force the lot
to fit would breach the 2% daily-loss cap in a single trade.

**Position cap.** 1,055 entries were rejected by `InpMaxPositions` = 1: signals
cluster while a position is open. Worth measuring whether a second slot helps.

## Live check (2026-12-01)

Attached to a live `XAUUSD` M15 chart on the demo account with Algo Trading on.
OnInit printed the symbol check (`contract=100.0 digits=3 point=0.00100
tickvalue=0.10000`) and the init line, then the EA began evaluating completed
bars (`no signal on completed bar; close=... upper=... lower=...`). No errors,
no "trade disabled" warnings. The live path works; what remains is account
sizing, not code.

## Reproduce

```
terminal64.exe /portable /config:C:\run_tester.ini
```

with `[Tester]` set to `Symbol=XAUUSD`, `Period=M15`, `Model=1` (or `4`),
`FromDate=2026.01.01`, `ToDate=2026.11.01`, `Deposit=5000`.

Note: the tester reloads the last-used inputs from
`MQL5/Profiles/Tester/<Expert>.set`, which is UTF-16LE. Editing it as plain text
silently does nothing; convert with `iconv` first.

## Verdict

PF 1.12-1.13 on real broker spreads with a 16% tick-quality caveat. Not
live-ready: the edge is inside the noise band for a 134-trade sample, and the
account that would run it (480 USD) cannot place the minimum lot at a sane risk
level. Next steps are a longer window, a forward demo run, and a decision on
whether the 0.75% risk / 2R target pair is right for a ~3 trades-per-week system.
