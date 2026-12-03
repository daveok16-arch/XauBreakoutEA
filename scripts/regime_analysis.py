#!/usr/bin/env python3
"""Attribute H1 trades to the market regime they were opened in.

Diagnostic only: it reads tester reports and daily bars, and never touches the
EA. The point is to answer "which conditions does this strategy make money in"
without changing a single rule.

Regime measures, all computed from daily bars and lagged to the entry day so
nothing peeks at the future:

  ER20    Kaufman efficiency ratio over 20 days: |close_t - close_t-20| divided
          by the summed absolute daily moves. 1.0 is a straight line, 0.0 is
          pure chop. Measures how directional the recent path was.
  ATR14%  14-day average true range as a percent of price. Measures volatility.
  TREND60 sign of the 60-day change. Used to test whether the trade agreed
          with the prevailing direction.

Usage:
    python3 regime_analysis.py --daily xauusd_d1.csv --report a.htm [--report b.htm]
                               [--slip 0.10]
"""
import argparse
import csv
import sys
from collections import defaultdict

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from backtest_report import parse  # noqa: E402

CONTRACT = 100.0


def load_daily(path):
    rows = list(csv.DictReader(open(path)))
    bars = []
    for r in rows:
        bars.append({
            "date": r["date"],
            "open": float(r["open"]),
            "high": float(r["high"]),
            "low": float(r["low"]),
            "close": float(r["close"]),
        })
    return bars


def add_metrics(bars):
    c = [b["close"] for b in bars]
    h = [b["high"] for b in bars]
    l = [b["low"] for b in bars]
    for i, b in enumerate(bars):
        b["er20"] = None
        b["atr_pct"] = None
        b["trend60"] = None
        if i >= 20:
            net = abs(c[i] - c[i - 20])
            path = sum(abs(c[k] - c[k - 1]) for k in range(i - 19, i + 1))
            b["er20"] = net / path if path else 0.0
        if i >= 14:
            trs = [max(h[k] - l[k], abs(h[k] - c[k - 1]), abs(l[k] - c[k - 1]))
                   for k in range(i - 13, i + 1)]
            b["atr_pct"] = (sum(trs) / 14.0) / c[i] * 100.0
        if i >= 60:
            b["trend60"] = 1 if c[i] > c[i - 60] else -1
    return bars


def pair_trades(deals, slip):
    """Max one position, so in/out deals alternate. Rebuild each trade."""
    trades, pending = [], None
    for d in deals:
        closing = d["direction"] == "out" if d["direction"] else d["profit"] != 0.0
        if not closing:
            pending = d
            continue
        if pending is None:
            continue
        cost = 2.0 * slip * d["volume"] * CONTRACT
        trades.append({
            "entry_time": pending["time"],
            "direction": "long" if pending["type"] == "buy" else "short",
            "volume": d["volume"],
            "pl": d["profit"] + d["swap"] + d["commission"] - cost,
        })
        pending = None
    return trades


def regime_of(bars, entry_time):
    day = entry_time[:10].replace(".", "-")
    idx = None
    for i, b in enumerate(bars):
        bd = b["date"].replace(".", "-")
        if bd <= day:
            idx = i
        else:
            break
    return bars[idx] if idx is not None else None


def bucket_er(v):
    if v is None:
        return "unknown"
    if v < 0.15:
        return "ranging (<0.15)"
    if v < 0.30:
        return "mixed (0.15-0.30)"
    return "trending (>=0.30)"


def bucket_atr(v):
    if v is None:
        return "unknown"
    if v < 1.0:
        return "calm (<1.0%)"
    if v < 1.6:
        return "normal (1.0-1.6%)"
    return "volatile (>=1.6%)"


def summarise(rows):
    if not rows:
        return None
    wins = [r["pl"] for r in rows if r["pl"] > 0]
    losses = [r["pl"] for r in rows if r["pl"] < 0]
    gw, gl = sum(wins), -sum(losses)
    return {
        "n": len(rows),
        "win": 100.0 * len(wins) / len(rows),
        "pf": (gw / gl) if gl else float("inf"),
        "net": sum(r["pl"] for r in rows),
        "exp": sum(r["pl"] for r in rows) / len(rows),
    }


def table(title, groups, order):
    print(f"\n### {title}\n")
    print("| Group | Trades | Win % | PF | Net | Expectancy |")
    print("|---|---|---|---|---|---|")
    for key in order:
        s = summarise(groups.get(key, []))
        if not s:
            print(f"| {key} | 0 | - | - | - | - |")
            continue
        print(f"| {key} | {s['n']} | {s['win']:.1f} | {s['pf']:.2f} | "
              f"{s['net']:+.2f} | {s['exp']:+.2f} |")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--daily", required=True)
    ap.add_argument("--report", action="append", required=True)
    ap.add_argument("--slip", type=float, default=0.10)
    a = ap.parse_args()

    bars = add_metrics(load_daily(a.daily))

    trades = []
    for rpt in a.report:
        _, deals = parse(rpt)
        trades += pair_trades(deals, a.slip)

    for t in trades:
        b = regime_of(bars, t["entry_time"])
        t["er"] = b["er20"] if b else None
        t["atr"] = b["atr_pct"] if b else None
        t["trend60"] = b["trend60"] if b else None
        t["year"] = t["entry_time"][:4]

    print(f"# H1 regime attribution ({len(trades)} trades, slippage ${a.slip:.2f}/oz/side)")

    by_year = defaultdict(list)
    for t in trades:
        by_year[t["year"]].append(t)
    table("By year", by_year, sorted(by_year))

    by_er = defaultdict(list)
    for t in trades:
        by_er[bucket_er(t["er"])].append(t)
    table("By trend strength at entry (ER20)",
          by_er, ["ranging (<0.15)", "mixed (0.15-0.30)", "trending (>=0.30)", "unknown"])

    by_atr = defaultdict(list)
    for t in trades:
        by_atr[bucket_atr(t["atr"])].append(t)
    table("By volatility at entry (ATR14%)",
          by_atr, ["calm (<1.0%)", "normal (1.0-1.6%)", "volatile (>=1.6%)", "unknown"])

    by_agree = defaultdict(list)
    for t in trades:
        if t["trend60"] is None:
            by_agree["unknown"].append(t)
            continue
        same = (t["direction"] == "long") == (t["trend60"] == 1)
        by_agree["with 60d trend" if same else "against 60d trend"].append(t)
    table("By agreement with the 60-day trend",
          by_agree, ["with 60d trend", "against 60d trend", "unknown"])

    by_dir = defaultdict(list)
    for t in trades:
        by_dir[t["direction"]].append(t)
    table("By direction", by_dir, ["long", "short"])

    # cross-tab: direction x trend strength
    cross = defaultdict(list)
    for t in trades:
        cross[(bucket_er(t["er"]), t["direction"])].append(t)
    print("\n### Direction x trend strength\n")
    print("| Trend strength | Longs | Long net | Long exp | Shorts | Short net | Short exp |")
    print("|---|---|---|---|---|---|---|")
    for b in ["ranging (<0.15)", "mixed (0.15-0.30)", "trending (>=0.30)"]:
        lg = summarise(cross.get((b, "long"), []))
        sh = summarise(cross.get((b, "short"), []))
        lstr = f"{lg['n']} | {lg['net']:+.2f} | {lg['exp']:+.2f}" if lg else "0 | - | -"
        sstr = f"{sh['n']} | {sh['net']:+.2f} | {sh['exp']:+.2f}" if sh else "0 | - | -"
        print(f"| {b} | {lstr} | {sstr} |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
