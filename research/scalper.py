#!/usr/bin/env python3
"""
Cost-aware comparison of XAUUSD scalping families.

The MQL5 Market is full of "scalping" gold EAs whose pages show a backtest
screenshot and no machine-readable statistics. This script asks the only
question that matters for a scalper: does the edge survive the spread?

It runs three entry families through the same bar engine, the same risk sizing
and the same cost model as `strategy.py`:

  breakout  - Donchian break of the prior N bars (the existing EA's family)
  momentum  - strong impulse bar, continuation
  reversion - fade a z-score extension when a reversal bar closes back inside

For each family it reports full-sample metrics, then sweeps the spread from
0.10 to 0.80 to show the break-even cost. Scalping PnL is dominated by
cost/stop-distance, so a family that looks great at 0.10 and dies at 0.40 is
not a scalper, it is a spread subsidy.

Usage:
    python3 research/scalper.py --tf m5
    python3 research/scalper.py --tf h1 --family reversion
"""
from __future__ import annotations

import argparse
import os
import sys
from dataclasses import dataclass

import numpy as np
import pandas as pd

import fetch_data
from strategy import atr_wilder, Params, backtest, metrics, report


@dataclass
class ScalpParams(Params):
    family: str = "breakout"
    z_window: int = 20          # reversion: SMA/std window
    z_entry: float = 2.0        # reversion: |z| to fade
    impulse_atr: float = 0.60   # momentum: body size in ATR to qualify
    pull_frac: float = 0.50     # pullback: retrace fraction of the impulse bar
    pull_valid: int = 3         # pullback: bars a resting limit stays live
    reward_risk: float = 1.20   # scalps target less than the breakout's 2R
    max_cost_r: float = 0.0     # skip entry if (spread+2*comm)/stop_dist exceeds this


def _signals(df: pd.DataFrame, p: ScalpParams):
    """Return (long_signal, short_signal) boolean arrays aligned to bars."""
    close = df["Close"]
    openp = df["Open"]
    atr = atr_wilder(df, p.atr_period)

    if p.family == "breakout":
        hh = df["High"].rolling(p.lookback).max().shift(1)
        ll = df["Low"].rolling(p.lookback).min().shift(1)
        return (close > hh).to_numpy(), (close < ll).to_numpy()

    if p.family == "momentum":
        body = close - openp
        return ((body > p.impulse_atr * atr).to_numpy(),
                (body < -p.impulse_atr * atr).to_numpy())

    if p.family == "pullback":
        body = close - openp
        return ((body > p.impulse_atr * atr).to_numpy(),
                (body < -p.impulse_atr * atr).to_numpy())

    if p.family == "reversion":
        mid = close.rolling(p.z_window).mean()
        sd = close.rolling(p.z_window).std()
        z = (close - mid) / sd
        up_bar = close > openp
        dn_bar = close < openp
        return ((z < -p.z_entry) & up_bar).to_numpy(), ((z > p.z_entry) & dn_bar).to_numpy()

    raise ValueError(f"unknown family {p.family}")


def _cost_blocked(p: ScalpParams, stop_dist: float) -> bool:
    if p.max_cost_r <= 0.0 or stop_dist <= 0.0:
        return False
    return (p.spread + 2.0 * p.commission_per_side) / stop_dist > p.max_cost_r


def backtest_family(df: pd.DataFrame, p: ScalpParams):
    """Backtest using a pluggable signal, reusing strategy.backtest's loop."""
    import strategy

    long_sig, short_sig = _signals(df, p)
    # strategy.backtest reads Donchian levels itself, so we run a tiny variant
    # here that accepts precomputed signals but is otherwise identical.
    return _run(df, p, long_sig, short_sig)


def _run(df: pd.DataFrame, p: ScalpParams, long_sig, short_sig):
    from strategy import Trade

    n = len(df)
    close = df["Close"].to_numpy()
    high = df["High"].to_numpy()
    low = df["Low"].to_numpy()
    openp = df["Open"].to_numpy()
    idx = df.index
    atr = atr_wilder(df, p.atr_period).to_numpy()

    half_spread = p.spread / 2.0
    cost_per_side = half_spread + p.commission_per_side

    equity = p.start_equity
    peak = equity
    max_dd = 0.0
    curve = np.full(n, np.nan)
    pos = None
    pending = None
    trades: list[Trade] = []
    warmup = max(p.lookback, p.atr_period, p.z_window) + 2
    day_start_equity = equity
    cur_day = idx[0].date()

    def close_pos(bar_i, price, reason):
        nonlocal equity, pos
        gross = ((price - pos["entry"]) if pos["side"] == "long"
                 else (pos["entry"] - price)) * pos["size"]
        net = gross - cost_per_side * pos["size"]
        equity += net
        trades.append(Trade(
            side=pos["side"], entry_time=pos["entry_time"], entry=pos["entry"],
            exit_time=idx[bar_i], exit=price, size=pos["size"], pnl=net,
            r_multiple=net / pos["risk_money"] if pos["risk_money"] else 0.0,
            reason=reason, bars_held=bar_i - pos["entry_bar"],
        ))
        pos = None

    for i in range(warmup, n):
        if idx[i].date() != cur_day:
            cur_day = idx[i].date()
            day_start_equity = equity

        if pos is not None:
            if pos["side"] == "long":
                if low[i] <= pos["sl"]:
                    close_pos(i, pos["sl"], "stop")
                elif high[i] >= pos["tp"]:
                    close_pos(i, pos["tp"], "target")
                else:
                    pos["hw"] = max(pos["hw"], high[i])
                    if p.use_trailing:
                        sd = pos["entry"] - pos["init_sl"]
                        if pos["hw"] - pos["entry"] >= p.trail_start_r * sd:
                            pos["sl"] = max(pos["sl"], pos["hw"] - p.trail_atr * pos["atr"])
            else:
                if high[i] >= pos["sl"]:
                    close_pos(i, pos["sl"], "stop")
                elif low[i] <= pos["tp"]:
                    close_pos(i, pos["tp"], "target")
                else:
                    pos["lw"] = min(pos["lw"], low[i])
                    if p.use_trailing:
                        sd = pos["init_sl"] - pos["entry"]
                        if pos["entry"] - pos["lw"] >= p.trail_start_r * sd:
                            pos["sl"] = min(pos["sl"], pos["lw"] + p.trail_atr * pos["atr"])

        # ---- 2a) resting limit order for the pullback family -----------
        if pos is None and pending is not None:
            if i - pending["bar"] > p.pull_valid:
                pending = None
            else:
                filled = ((pending["side"] == "long" and low[i] <= pending["limit"])
                          or (pending["side"] == "short" and high[i] >= pending["limit"]))
                if filled:
                    side = pending["side"]
                    sd = pending["stop_dist"]
                    entry = pending["limit"] + (half_spread if side == "long" else -half_spread)
                    sl = entry - sd if side == "long" else entry + sd
                    tp = entry + p.reward_risk * sd if side == "long" else entry - p.reward_risk * sd
                    risk_money = equity * p.risk_pct / 100.0
                    size = risk_money / sd
                    equity -= cost_per_side * size
                    pos = dict(side=side, entry=entry, init_sl=sl, sl=sl, tp=tp,
                               size=size, atr=pending["atr"], entry_bar=i, entry_time=idx[i],
                               risk_money=risk_money, hw=entry, lw=entry)
                    pending = None
                    # same-bar resolution, adverse side first (conservative)
                    if side == "long":
                        if low[i] <= sl:
                            close_pos(i, sl, "stop")
                        elif high[i] >= tp:
                            close_pos(i, tp, "target")
                    else:
                        if high[i] >= sl:
                            close_pos(i, sl, "stop")
                        elif low[i] <= tp:
                            close_pos(i, tp, "target")

        # ---- 2b) entries (only when flat, on last completed bar) --------
        if pos is None and pending is None and i >= 1 and not np.isnan(atr[i - 1]):
            blocked = (p.max_daily_loss_pct > 0
                       and equity < day_start_equity * (1 - p.max_daily_loss_pct / 100.0))
            if not blocked and (long_sig[i - 1] or short_sig[i - 1]):
                side = "long" if long_sig[i - 1] else "short"
                a = atr[i - 1]
                stop_dist = p.stop_atr * a
                if stop_dist > 0 and not _cost_blocked(p, stop_dist):
                    if p.family == "pullback":
                        body = close[i - 1] - openp[i - 1]
                        limit = close[i - 1] - p.pull_frac * body
                        pending = dict(side=side, limit=limit, stop_dist=stop_dist,
                                       atr=a, bar=i)
                    else:
                        entry = openp[i] + (half_spread if side == "long" else -half_spread)
                        sl = entry - stop_dist if side == "long" else entry + stop_dist
                        tp = (entry + p.reward_risk * stop_dist if side == "long"
                              else entry - p.reward_risk * stop_dist)
                        risk_money = equity * p.risk_pct / 100.0
                        size = risk_money / stop_dist
                        equity -= cost_per_side * size
                        pos = dict(side=side, entry=entry, init_sl=sl, sl=sl, tp=tp,
                                   size=size, atr=a, entry_bar=i, entry_time=idx[i],
                                   risk_money=risk_money, hw=entry, lw=entry)

        if pos is not None:
            unreal = ((close[i] - pos["entry"]) if pos["side"] == "long"
                      else (pos["entry"] - close[i])) * pos["size"]
            mark = equity + unreal
        else:
            mark = equity
        curve[i] = mark
        peak = max(peak, mark)
        max_dd = max(max_dd, (peak - mark) / peak if peak > 0 else 0.0)

    if pos is not None:
        close_pos(n - 1, close[n - 1], "eod")

    curve = pd.Series(curve, index=idx).ffill()
    return curve, trades, max_dd


def cost_sweep(df: pd.DataFrame, base: ScalpParams, spreads):
    rows = []
    for s in spreads:
        p = ScalpParams(**{**base.__dict__, "spread": s})
        curve, trades, dd = _run(df, p, *_signals(df, p))
        m = metrics(curve, trades, dd, p)
        if m.get("trades", 0) == 0:
            continue
        # average cost in R: (spread + 2*commission) / stop distance
        stop_d = base.stop_atr * atr_wilder(df, base.atr_period)
        cost_r = ((s + 2 * base.commission_per_side) / stop_d).replace([np.inf], np.nan).dropna()
        rows.append(dict(spread=s, pf=m["profit_factor"], ret=m["total_return_pct"],
                         dd=m["max_dd_pct"], trades=m["trades"], avg_r=m["avg_r"],
                         cost_r=float(cost_r.mean())))
    return pd.DataFrame(rows)


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--tf", default="m5", choices=["h1", "m5"])
    ap.add_argument("--family", default="all",
                    choices=["all", "breakout", "momentum", "reversion", "pullback"])
    args = ap.parse_args()

    df = fetch_data.load(args.tf)
    families = (["breakout", "momentum", "reversion", "pullback"] if args.family == "all"
                else [args.family])
    spreads = [0.10, 0.20, 0.30, 0.40, 0.60, 0.80]

    print(f"# data: {args.tf} {df.index.min()} -> {df.index.max()} ({len(df)} bars)\n")
    for fam in families:
        base = ScalpParams(family=fam, lookback=40, reward_risk=1.2,
                           stop_atr=1.5, trail_start_r=1.0)
        curve, trades, dd = _run(df, base, *_signals(df, base))
        print(report(metrics(curve, trades, dd, base),
                     f"{fam} [{args.tf}] spread={base.spread}"))
        sw = cost_sweep(df, base, spreads)
        print("  spread sweep (PF / return% / avg cost in R):")
        for _, r in sw.iterrows():
            print(f"    {r['spread']:.2f}  PF {r['pf']:.2f}  ret {r['ret']:6.1f}%  "
                  f"dd {r['dd']:5.1f}%  cost {r['cost_r']:.3f}R  n={int(r['trades'])}")
        print()
    return 0


if __name__ == "__main__":
    sys.exit(main())
