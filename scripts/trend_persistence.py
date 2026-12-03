#!/usr/bin/env python3
"""Can trend persistence be measured before entry, without look-ahead?

Research only. The EA is not modified, no filter is added, and nothing here
changes a trading rule. The question is whether a real-time measure computed
from completed candles can tell a trending market from a ranging one.

Design:

  Measures (inputs, all use completed candles strictly before the entry):
    er_d20_prior   20 daily bars, entry day excluded
    er_d20_leaky   same window but INCLUDING the entry day - the version used
                   in the earlier study. Kept only to quantify its bias.
    er_h1_120      last 120 completed H1 bars (5 trading days)

  Outcome label (evaluation only, never an input):
    fwd_er20       efficiency ratio over the 20 daily bars AFTER entry

  Protocol:
    IS  = 2022-2024, OOS = 2025-2026.
    The classification threshold is the IS median of the measure. It is frozen
    before OOS is looked at. No threshold is tuned on the full sample.

Usage:
    python3 trend_persistence.py --daily d1.csv --h1 h1.csv \
        --report is.htm --report oos.htm [--slip 0.10]
"""
import argparse
import csv
import sys
from datetime import datetime, timedelta

sys.path.insert(0, __file__.rsplit("/", 1)[0])
from backtest_report import parse  # noqa: E402

CONTRACT = 100.0
FMT_D = "%Y.%m.%d"
FMT_H = "%Y.%m.%d %H:%M"


def load(path, _fmt=None):
    """Daily exports may carry a HH:MM suffix; accept either form."""
    out = []
    for r in csv.DictReader(open(path)):
        raw = r["time"].strip()
        fmt = FMT_H if ":" in raw else FMT_D
        out.append({"t": datetime.strptime(raw, fmt), "close": float(r["close"])})
    return out


def efficiency(closes):
    """Net move over summed absolute moves. 1.0 straight line, 0.0 chop."""
    if len(closes) < 2:
        return None
    net = abs(closes[-1] - closes[0])
    path = sum(abs(closes[i] - closes[i - 1]) for i in range(1, len(closes)))
    return net / path if path else 0.0


def pair_trades(deals, slip):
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
            "entry": datetime.strptime(pending["time"].strip()[:19], "%Y.%m.%d %H:%M:%S"),
            "direction": "long" if pending["type"] == "buy" else "short",
            "pl": d["profit"] + d["swap"] + d["commission"] - cost,
        })
        pending = None
    return trades


def daily_measure(daily, entry, window=20, include_entry_day=False):
    """ER over daily closes. By default the entry day is excluded because its
    close is not known when the trade opens."""
    day = datetime(entry.year, entry.month, entry.day)
    past = [b for b in daily if b["t"] < day] if not include_entry_day else \
           [b for b in daily if b["t"] <= day]
    if len(past) < window + 1:
        return None
    return efficiency([b["close"] for b in past[-window - 1:]])


def forward_label(daily, entry, window=20):
    day = datetime(entry.year, entry.month, entry.day)
    fut = [b for b in daily if b["t"] >= day]
    if len(fut) < window + 1:
        return None
    return efficiency([b["close"] for b in fut[:window + 1]])


def h1_measure(h1, entry, window=120):
    """Only bars that had completed before the entry timestamp."""
    cutoff = entry - timedelta(hours=1)
    past = [b for b in h1 if b["t"] <= cutoff]
    if len(past) < window + 1:
        return None
    return efficiency([b["close"] for b in past[-window - 1:]])


def spearman(xs, ys):
    pairs = [(x, y) for x, y in zip(xs, ys) if x is not None and y is not None]
    if len(pairs) < 5:
        return None
    def rank(vals):
        order = sorted(range(len(vals)), key=lambda i: vals[i])
        r = [0.0] * len(vals)
        i = 0
        while i < len(order):
            j = i
            while j + 1 < len(order) and vals[order[j + 1]] == vals[order[i]]:
                j += 1
            avg = (i + j) / 2.0 + 1
            for k in range(i, j + 1):
                r[order[k]] = avg
            i = j + 1
        return r
    rx, ry = rank([p[0] for p in pairs]), rank([p[1] for p in pairs])
    n = len(rx)
    mx, my = sum(rx) / n, sum(ry) / n
    num = sum((a - mx) * (b - my) for a, b in zip(rx, ry))
    den = (sum((a - mx) ** 2 for a in rx) * sum((b - my) ** 2 for b in ry)) ** 0.5
    return num / den if den else None


def stats(rows):
    if not rows:
        return None
    w = [r["pl"] for r in rows if r["pl"] > 0]
    l = [r["pl"] for r in rows if r["pl"] < 0]
    gl = -sum(l)
    return {
        "n": len(rows),
        "net": sum(r["pl"] for r in rows),
        "pf": (sum(w) / gl) if gl else float("inf"),
        "win": 100.0 * len(w) / len(rows),
    }


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--daily", required=True)
    ap.add_argument("--h1", required=True)
    ap.add_argument("--report", action="append", required=True)
    ap.add_argument("--slip", type=float, default=0.10)
    a = ap.parse_args()

    daily = load(a.daily, FMT_D)
    h1 = load(a.h1, FMT_H)

    trades = []
    for rpt in a.report:
        _, deals = parse(rpt)
        trades += pair_trades(deals, a.slip)

    for t in trades:
        t["er_prior"] = daily_measure(daily, t["entry"])
        t["er_leaky"] = daily_measure(daily, t["entry"], include_entry_day=True)
        t["er_h1"] = h1_measure(h1, t["entry"])
        t["fwd"] = forward_label(daily, t["entry"])
        t["is"] = t["entry"].year <= 2024

    is_t = [t for t in trades if t["is"]]
    oos_t = [t for t in trades if not t["is"]]

    print(f"# Trend persistence: real-time measurement study")
    print(f"\n{len(trades)} H1 trades ({len(is_t)} IS 2022-2024, {len(oos_t)} OOS 2025-2026), "
          f"slippage ${a.slip:.2f}/oz/side.\n")

    #--- 1. look-ahead bias in the earlier measure
    print("## 1. Look-ahead bias check\n")
    print("| Measure | Spearman vs forward ER20 (all) |")
    print("|---|---|")
    for key, label in (("er_leaky", "ER20 including entry day (earlier study)"),
                       ("er_prior", "ER20 excluding entry day (correct)"),
                       ("er_h1", "ER over 120 completed H1 bars")):
        rho = spearman([t[key] for t in trades], [t["fwd"] for t in trades])
        print(f"| {label} | {rho:+.3f} |")

    #--- 2. predictiveness, IS vs OOS
    print("\n## 2. Does the measure predict the following regime?\n")
    print("| Measure | IS Spearman | OOS Spearman |")
    print("|---|---|---|")
    for key, label in (("er_prior", "ER20 (prior days)"), ("er_h1", "ER120 (prior H1 bars)")):
        ri = spearman([t[key] for t in is_t], [t["fwd"] for t in is_t])
        ro = spearman([t[key] for t in oos_t], [t["fwd"] for t in oos_t])
        print(f"| {label} | {ri:+.3f} | {ro:+.3f} |")

    #--- 3. classification with an IS-frozen threshold
    for key, label in (("er_prior", "ER20 prior"), ("er_h1", "ER120 H1")):
        vals = sorted(t[key] for t in is_t if t[key] is not None)
        thr_measure = vals[len(vals) // 2]
        fwd_is = sorted(t["fwd"] for t in is_t if t["fwd"] is not None)
        thr_fwd = fwd_is[len(fwd_is) // 2]

        print(f"\n## 3. Classification: {label} (threshold {thr_measure:.3f} from IS median, "
              f"outcome threshold {thr_fwd:.3f})\n")
        for tag, group in (("IS", is_t), ("OOS", oos_t)):
            cells = {"TT": [], "TR": [], "RT": [], "RR": []}
            for t in group:
                if t[key] is None or t["fwd"] is None:
                    continue
                pred_trend = t[key] >= thr_measure
                act_trend = t["fwd"] >= thr_fwd
                cells[("T" if pred_trend else "R") + ("T" if act_trend else "R")].append(t)
            n = sum(len(v) for v in cells.values())
            if not n:
                continue
            acc = 100.0 * (len(cells["TT"]) + len(cells["RR"])) / n
            print(f"**{tag}** (n={n}, accuracy {acc:.0f}%)")
            print(f"- predicted trending & outcome trending: {len(cells['TT'])}")
            print(f"- **false trending** (said trending, outcome ranging): {len(cells['TR'])} "
                  f"({100.0*len(cells['TR'])/n:.0f}%)")
            print(f"- **false ranging** (said ranging, outcome trending): {len(cells['RT'])} "
                  f"({100.0*len(cells['RT'])/n:.0f}%)")
            print(f"- predicted ranging & outcome ranging: {len(cells['RR'])}\n")

    #--- 4. counterfactual: what would skipping "ranging" have done
    print("## 4. Counterfactual filter (evaluation only - NOT implemented)\n")
    print("Rule evaluated: skip the trade when the measure is below the IS-median threshold.\n")
    print("| Measure | Window | Trades kept | Net | PF | Skipped winners | Skipped $ won | Skipped losers | Skipped $ lost |")
    print("|---|---|---|---|---|---|---|---|---|")
    for key, label in (("er_prior", "ER20 prior"), ("er_h1", "ER120 H1")):
        vals = sorted(t[key] for t in is_t if t[key] is not None)
        thr = vals[len(vals) // 2]
        for tag, group in (("IS", is_t), ("OOS", oos_t)):
            keep = [t for t in group if t[key] is not None and t[key] >= thr]
            skip = [t for t in group if t[key] is not None and t[key] < thr]
            s = stats(keep)
            skw = [t["pl"] for t in skip if t["pl"] > 0]
            skl = [t["pl"] for t in skip if t["pl"] < 0]
            print(f"| {label} | {tag} | {s['n']} | {s['net']:+.2f} | {s['pf']:.2f} | "
                  f"{len(skw)} | {sum(skw):+.2f} | {len(skl)} | {sum(skl):+.2f} |")

    #--- 5. baseline for comparison
    print("\n## 5. Baseline (unchanged EA, no filter)\n")
    print("| Window | Trades | Net | PF | Win % |")
    print("|---|---|---|---|---|")
    for tag, group in (("IS", is_t), ("OOS", oos_t), ("All", trades)):
        s = stats(group)
        print(f"| {tag} | {s['n']} | {s['net']:+.2f} | {s['pf']:.2f} | {s['win']:.1f} |")
    return 0


if __name__ == "__main__":
    sys.exit(main())
