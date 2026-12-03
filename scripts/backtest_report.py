#!/usr/bin/env python3
"""Extract honest metrics from an MT5 Strategy Tester .htm report.

Handles the two things that are easy to get wrong:

1. Direction. MT5 books a long's profit on its closing SELL deal, so summing
   by deal type inverts the long/short split. Deals are translated back to
   trade direction here.
2. Slippage. The tester does not model it. Every trade is charged
   `2 x slip_price x volume x contract_size` (entry and exit) and the metrics
   are recomputed, so the report can show what the edge looks like after it.

Usage:
    python3 backtest_report.py report.htm [--slip 0.10] [--json]
"""
import argparse
import html
import json
import re
import sys

CONTRACT = 100.0  # XAUUSD, 100 oz per lot


def load(path):
    raw = open(path, "rb").read()
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        return raw.decode("utf-16")
    for enc in ("utf-8", "cp1252"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode("latin-1")


def cells_of(row):
    return [html.unescape(re.sub(r"<[^>]+>", "", c)).strip()
            for c in re.findall(r"<t[dh][^>]*>(.*?)</t[dh]>", row, re.S | re.I)]


def pct(s):
    """Pull the percentage out of MT5's combined cells, e.g. "25 (24.00%)"."""
    m = re.search(r"\(\s*(-?\d+(?:\.\d+)?)\s*%\)", s)
    return float(m.group(1)) if m else 0.0


def num(s):
    s = s.replace("\u00a0", "").replace(" ", "").replace(",", "")
    m = re.search(r"-?\d+(?:\.\d+)?", s)
    return float(m.group()) if m else 0.0


def parse(path):
    text = load(path)
    rows = re.findall(r"<tr[^>]*>(.*?)</tr>", text, re.S | re.I)
    flat = [x for r in rows for x in cells_of(r)]

    def after(label):
        for i, c in enumerate(flat):
            if c.startswith(label):
                for j in range(i + 1, min(i + 4, len(flat))):
                    if re.search(r"-?\d", flat[j]):
                        return flat[j]
        return ""

    headline = {
        "net": num(after("Total Net Profit")),
        "pf": num(after("Profit Factor")),
        "trades": int(num(after("Total Trades"))),
        "win_pct": pct(after("Profit Trades (% of total)")),
        "dd_abs": num(after("Equity Drawdown Absolute")),
        "dd_max": num(after("Equity Drawdown Maximal")),
        "dd_pct": pct(after("Equity Drawdown Maximal")),
        "avg_win": num(after("Average profit trade")),
        "avg_loss": num(after("Average loss trade")),
        "quality": after("History Quality"),
    }

    hdr, deals = None, []
    for r in rows:
        c = cells_of(r)
        if "Time" in c and "Type" in c and "Profit" in c and "Volume" in c:
            hdr = c
            continue
        if hdr and len(c) == len(hdr):
            typ = c[hdr.index("Type")].lower()
            if typ in ("buy", "sell"):
                direction = c[hdr.index("Direction")].lower() if "Direction" in hdr else ""
                deals.append({
                    "time": c[hdr.index("Time")],
                    "type": typ,
                    "direction": direction,
                    "volume": num(c[hdr.index("Volume")]),
                    "profit": num(c[hdr.index("Profit")]),
                    "swap": num(c[hdr.index("Swap")]) if "Swap" in hdr else 0.0,
                    "commission": num(c[hdr.index("Commission")]) if "Commission" in hdr else 0.0,
                })
    return headline, deals


def metrics(deals, slip_price):
    """Trade-direction metrics with optional per-trade slippage charge."""
    # a closing SELL belongs to a long trade; a closing BUY belongs to a short
    buckets = {"long": [], "short": []}
    for d in deals:
        # only closing deals carry P/L; a flat trade must still be counted
        closing = d["direction"] == "out" if d["direction"] else d["profit"] != 0.0
        if not closing:
            continue
        side = "long" if d["type"] == "sell" else "short"
        cost = 2.0 * slip_price * d["volume"] * CONTRACT
        # swap and commission are booked on the closing deal and belong in the
        # trade's result; omitting them makes every figure optimistic on gold,
        # where the long swap is large
        buckets[side].append(d["profit"] + d["swap"] + d["commission"] - cost)

    out = {}
    for side, pls in buckets.items():
        if not pls:
            out[side] = {"trades": 0, "win_pct": 0.0, "net": 0.0}
            continue
        wins = [p for p in pls if p > 0]
        out[side] = {
            "trades": len(pls),
            "win_pct": 100.0 * len(wins) / len(pls),
            "net": sum(pls),
        }
    allpl = [p for pls in buckets.values() for p in pls]
    gross_w = sum(p for p in allpl if p > 0)
    gross_l = -sum(p for p in allpl if p < 0)
    out["total"] = {
        "trades": len(allpl),
        "net": sum(allpl),
        "pf": (gross_w / gross_l) if gross_l else 0.0,
        "win_pct": 100.0 * len([p for p in allpl if p > 0]) / len(allpl) if allpl else 0.0,
    }
    return out


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("report")
    ap.add_argument("--slip", type=float, default=0.10,
                    help="slippage in USD per oz per side (default 0.10)")
    ap.add_argument("--json", action="store_true")
    a = ap.parse_args()

    headline, deals = parse(a.report)
    result = {"headline": headline}
    for tag, slip in (("gross", 0.0), ("slip", a.slip)):
        result[tag] = metrics(deals, slip)

    if a.json:
        print(json.dumps(result))
        return 0

    h = headline
    print(f"trades={h['trades']}  win={h['win_pct']:.1f}%  PF={h['pf']:.2f}  "
          f"net={h['net']:.2f}  DD={h['dd_max']:.2f} ({h['dd_pct']:.1f}%)  "
          f"avgW={h['avg_win']:.2f} avgL={h['avg_loss']:.2f}  quality={h['quality']}")
    for tag, label in (("gross", "no slippage"), ("slip", f"slip ${a.slip:.2f}/oz/side")):
        r = result[tag]
        print(f"  {label:22} net={r['total']['net']:9.2f}  PF={r['total']['pf']:.2f}  "
              f"longs={r['long']['trades']:3} ({r['long']['win_pct']:.0f}%) {r['long']['net']:8.2f}  "
              f"shorts={r['short']['trades']:3} ({r['short']['win_pct']:.0f}%) {r['short']['net']:8.2f}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
