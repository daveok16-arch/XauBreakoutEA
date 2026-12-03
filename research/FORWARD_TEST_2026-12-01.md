# Live demo session — 2026-12-01

Purpose: move off Strategy Tester results and confirm the EA against a live
Exness demo feed, distinguishing four things that are easy to conflate:

1. connecting to MT5
2. generating a signal
3. submitting an order
4. a broker-confirmed execution

**States 1 and 2 were reached. State 3 was reached and refused by the EA's own
risk gate. State 4 did not happen.** Details and the verbatim log below.

## Environment

| | |
|---|---|
| Terminal | MetaTrader 5, Exness build 6230, running under Wine 11.23 |
| Account | 477847603, `Exness-MT5Trial9`, **DEMO** (hedging) |
| Balance / equity | $480.00 / $493.49 |
| Leverage | 1:2000 |
| Chart | XAUUSD M5, Algo Trading enabled |
| EA | `XauBreakoutEA` v1.21, `MODE_SCALP_M5`, all defaults |
| Ping | 241 ms |

The EA verifies the account type itself. `InpDemoOnly` defaults to `true` and
`OnInit` returns `INIT_FAILED` on a real-money or contest account, so the demo
check is enforced in code rather than assumed by the operator:

```mql5
if(InpDemoOnly && acc_mode != ACCOUNT_TRADE_MODE_DEMO)
{
   PrintFormat("XauBreakoutEA refused to start: account %I64d is %s ...");
   return(INIT_FAILED);
}
```

## Verbatim Experts log

```
2026.12.01 11:15:42  XauBreakoutEA symbol check: XAUUSD contract=100.0 digits=3
                     point=0.00100 ticksize=0.00100 tickvalue=0.10000
                     pointvalue/lot=0.10
2026.12.01 11:15:42  XauBreakoutEA account check: 477847603, DEMO,
                     balance 480.00, leverage 1:2000
2026.12.01 11:15:42  XauBreakoutEA init on XAUUSD, digits=3, point=0.00100,
                     tickvalue=0.10000
2026.12.01 11:15:42  XauBreakoutEA mode=SCALP_M5, trendTF=PERIOD_CURRENT,
                     EMA 50/200, risk=0.75%, stop=1.50xATR, RR=2.00,
                     minLot=0.01, equity=493.49
2026.12.01 11:15:42  XauBreakoutEA WARNING: minimum 0.01 lot risks 5.86 over a
                     5.86 stop, but 0.75% of 493.49 equity is 3.70. Signals
                     will be skipped until balance grows or the stop tightens.
2026.12.01 11:15:43  XauBreakoutEA: no scalp signal; close=3658.41 res=3658.80
                     sup=3652.50 brokenRes=3656.67 brokenSup=0.00 atr=3.90
2026.12.01 11:20:00  XauBreakoutEA: trade skipped - 0.75% of 487.18 equity is
                     3.65, but the minimum 0.01 lot risks 5.90 over a 5.90
                     stop (5898 points).
```

Read that sequence as a pipeline:

- **11:15:42** - connected, symbol validated (contract 100, 3 digits), account
  confirmed DEMO, EMA 50/200 built on the chart TF.
- **11:15:43** - signal engine running on live ticks. It resolved four levels
  (resistance 3658.80, support 3652.50, broken resistance 3656.67) and found no
  entry.
- **11:20:00** - a signal cleared the session, spread, cost, news, volatility
  and confirmation filters and reached position sizing. `OrderCalcProfit` priced
  0.01 lot at a $5.90 loss against a $3.65 budget, so the EA refused and logged
  the arithmetic.

No order was submitted, because no order was sized. That is the designed
behaviour, not a failure to reach the broker.

## Why no execution, in one number

```
0.75% × $487.18 = $3.65 budget
0.01 lot × 5,898-point stop = $5.90 risk
                     shortfall = $2.25
```

Safe sizing needs `5.90 / 0.0075 = $787`. The account holds $480.

The same gate applies to the H1 mode, only harder: M15/H1 stops are wider, so
the required balance there is roughly $800-1,000.

## What this session does not prove

One bar of evaluation is not a forward test. It shows the plumbing works end to
end up to the risk gate. It says nothing about whether the scalp signal has an
edge — and the ten-month backtest in `SCALPING_M5_RESULTS.md` says it does not
(PF 0.87 over 627 trades).

## To get the 30-trade forward test

Neither blocker is code:

1. **A machine that stays up.** This container is destroyed between sessions
   (three times on 2026-11-30/12-01 alone), taking Wine, MT5 and the prefix with
   it. A Windows VPS or a local MT5 terminal is required for anything longer
   than a few hours.
2. **Enough equity to size.** $787 minimum for the M5 mode at 0.75% risk, or a
   cent account, which gives 100× finer granularity at the same balance.

Once both hold, `scripts/forward_report.py --log ... --history ...` produces the
trade count, win rate, profit factor, net, drawdown, per-direction breakdown and
the skip tally from MT5's own files. It refuses to infer a trade from a log
line: a trade exists only if the broker booked it and it appears in the history
export.
