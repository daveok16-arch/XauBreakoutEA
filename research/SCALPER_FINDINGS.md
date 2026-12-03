# XAUUSD scalping families — cost study

Date: 2026-11-30
Data: COMEX gold futures (`GC=F`) as an XAUUSD proxy.
H1: 2024-07 → 2026-11 (13,725 bars). M5: 2026-09 → 2026-11 (13,353 bars).
Costs: spread + 0.07/oz/side commission, unless swept.

The question this answers: **which entry family can actually clear its costs on
gold?** A scalper's PnL is dominated by `(spread + fees) / stop distance`. At
M5 that ratio is an order of magnitude worse than at H1, so most "scalping"
products are selling a spread subsidy.

Reproduce: `python3 research/scalper.py --tf h1` (and `--tf m5`).

## Families tested

| Family | Entry |
|---|---|
| breakout | close beyond the prior 40-bar Donchian channel |
| momentum | completed impulse bar, body > 0.6 × ATR, continuation |
| reversion | fade a ±2σ z-score extension when a reversal bar closes back inside |
| pullback | after an impulse bar, rest a limit at 50% retracement of that bar |

All share: ATR(14) stop at 1.5×ATR, take profit at 1.2R, trailing armed at 1R,
0.75% risk per trade, one position at a time.

## Results — average cost per trade, in R

| TF | spread | cost/trade | breakout PF | momentum PF |
|---|---|---|---|---|
| H1 | 0.30 | 0.025R | 1.20 | 1.16 |
| H1 | 0.60 | 0.043R | 1.15 | 1.12 |
| H1 | 0.80 | 0.054R | 1.13 | 1.10 |
| M5 | 0.30 | 0.072R | 1.14 | 1.10 |
| M5 | 0.60 | 0.120R | 1.02 | 1.01 |
| M5 | 0.80 | 0.153R | 0.96 | 0.99 |

At M5 the same edge needs roughly 5× the spread just to break even. Retail
XAUUSD spreads sit at 0.30–0.60, so an M5 scalper is trading at or below
break-even before any slippage. On H1 the edge survives to 0.80.

## Families that do not survive at all

| Family | H1 PF @0.30 | Note |
|---|---|---|
| reversion | 1.00 | flat at every cost — gold trends, it does not mean-revert |
| pullback | 0.76 | adverse selection: a 50% retracement fills on down bars that keep going down |

The pullback result held across every retracement depth tested (0.05 → 0.75
of the impulse body) and every order lifetime (2 → 5 bars). It is not a
parameter problem, it is the wrong trade: the limit only fills when momentum
fails. This is exactly the "impulse + correction" entry that several Market
scalpers advertise, and on gold it loses money under a conservative
same-bar-stop assumption.

## Out-of-sample (60/40 split, H1, spread 0.40)

| | window | trades | PF | return | max DD |
|---|---|---|---|---|---|---|
| momentum IS | 2024-07 → 2025-12 | 1064 | 1.16 | 51.7% | 25.2% |
| momentum OOS | 2025-12 → 2026-11 | 714 | 1.13 | 41.0% | 21.4% |
| breakout IS | 2024-07 → 2025-12 | 420 | 1.14 | 16.4% | 9.8% |
| breakout OOS | 2025-12 → 2026-11 | 287 | 1.22 | 23.3% | 8.9% |

Both hold up out of sample. Breakout has the better risk-adjusted profile
(similar PF, less than half the drawdown); momentum has more return for more
drawdown. They are the same edge at different aggression.

## The cost gate

Refusing any trade whose `(spread + fees) / stop_distance` exceeds a fixed
fraction of R is the single most useful control:

| TF | gate | trades | PF | max DD |
|---|---|---|---|---|
| M5 | off | 1077 | 1.10 | 18.1% |
| M5 | 0.08R | 584 | 1.16 | 13.6% |
| H1 | off | 1786 | 1.14 | 25.2% |
| H1 | 0.08R | 1784 | 1.15 | 23.5% |

On M5 the gate throws away roughly half the trades and improves both PF and
drawdown: it removes exactly the trades that cannot pay for themselves. On H1
it barely binds because the stop is large relative to cost. That is the point:
the gate is self-adjusting to the timeframe, where a fixed point cap is not.

## Verdict

- **M1–M5 gold scalping is a spread subsidy** under retail cost. Do not trust a
  backtest that says otherwise unless it shows costs and a trade list.
- The survivable family is **breakout / momentum continuation on H1+**, which
  is what the serious Market gold products actually are behind the marketing.
- The controls worth taking from the Market are the risk and filter layers,
  plus a cost gate in R. They are now in `XauBreakoutEA.mq5`.

## Honest caveats

1. Futures proxy, not spot XAUUSD; bar-level fidelity, no tick path.
2. M5 history is 60 days — enough to show the cost effect, not enough for an
   OOS claim. H1 has 2.4 years, which is one regime.
3. Same-bar stop-vs-target is resolved adversely (stop first), which is
   conservative but not a substitute for real tick data.
4. No news filter in the harness; the MQL5 EA has one.
5. One asset, one family. No multi-asset or multi-regime evidence.
