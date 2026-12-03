#!/usr/bin/env python3
"""Turn an MT5 forward-test into the report the project asks for.

Two inputs, both optional, both produced by MT5 itself:

  --log      the Experts log (MQL5/Logs/YYYYMMDD.log, UTF-16LE). Gives the
             count of every rejected signal and skipped trade by reason.
  --history  an account-history export (Toolbox > History > right click >
             Report/Export). Gives the closed trades.

Nothing here infers a trade from a log line. A trade only exists if the broker
booked it and it appears in the history export.

Usage:
    python3 forward_report.py --log MQL5/Logs/20261201.log
    python3 forward_report.py --history history.csv --log 20261201.log
"""
import argparse
import csv
import re
import sys
from collections import Counter, defaultdict
from datetime import datetime, timezone


def read_text(path: str) -> str:
    """MT5 writes UTF-16LE with a BOM; editors and tests produce UTF-8.

    Sniff the BOM instead of trying codecs in order - UTF-16 decoding accepts
    almost any byte string, so a blind attempt silently turns a UTF-8 log into
    mojibake and every pattern match fails.
    """
    raw = open(path, "rb").read()
    if raw.startswith(b"\xff\xfe") or raw.startswith(b"\xfe\xff"):
        return raw.decode("utf-16")
    for enc in ("utf-8-sig", "utf-8", "cp1252"):
        try:
            return raw.decode(enc)
        except UnicodeDecodeError:
            continue
    return raw.decode("latin-1")


def parse_log(path: str):
    text = read_text(path)
    skips = Counter()
    signals = 0
    rejections = 0
    entries = 0
    for line in text.splitlines():
        if "no scalp signal" in line or "no signal on completed bar" in line:
            signals += 1
        elif "entry blocked by" in line:
            m = re.search(r"entry blocked by ([a-z ]+?)(?: \(|$)", line)
            skips["blocked: " + (m.group(1).strip() if m else "unknown")] += 1
        elif "trade skipped" in line:
            skips["skipped: minimum lot"] += 1
        elif "rejected by confirmation" in line:
            skips["rejected: confirmation"] += 1
        elif "entry rejected" in line or "request" in line and "rejected:" in line:
            rejections += 1
        elif "entry confirmed" in line:
            entries += 1
    return {
        "signal_checks": signals,
        "rejections": rejections,
        "entries_confirmed": entries,
        "skips": skips,
    }


def parse_history(path: str):
    """Closed trades from an MT5 history export. Tolerant of column order."""
    rows = list(csv.reader(open(path, newline="", encoding="utf-8", errors="ignore"),
                           delimiter="\t" if "\t" in open(path, errors="ignore").readline() else ","))
    if not rows:
        return []
    header = [h.strip().lower() for h in rows[0]]

    def col(*names):
        for n in names:
            if n in header:
                return header.index(n)
        return None

    i_type = col("type")
    i_profit = col("profit")
    i_vol = col("volume", "size")
    i_time = col("time", "open time")
    i_price = col("price", "open price")
    if None in (i_type, i_profit, i_vol):
        return []

    trades = []
    for r in rows[1:]:
        if len(r) <= max(i_type, i_profit, i_vol):
            continue
        kind = r[i_type].strip().lower()
        if kind not in ("buy", "sell"):
            continue
        try:
            profit = float(r[i_profit].replace(" ", "").replace(",", "."))
        except ValueError:
            continue
        trades.append({
            "type": kind,
            "volume": float(r[i_vol].replace(",", ".")),
            "profit": profit,
            "time": r[i_time].strip() if i_time is not None else "",
            "price": r[i_price].strip() if i_price is not None else "",
        })
    return trades


def summarise(trades):
    if not trades:
        return None
    wins = [t for t in trades if t["profit"] > 0]
    losses = [t for t in trades if t["profit"] < 0]
    gross_win = sum(t["profit"] for t in wins)
    gross_loss = -sum(t["profit"] for t in losses)
    net = sum(t["profit"] for t in trades)

    equity = peak = dd = 0.0
    for t in trades:
        equity += t["profit"]
        peak = max(peak, equity)
        dd = max(dd, peak - equity)

    by_dir = {}
    for kind in ("buy", "sell"):
        sub = [t for t in trades if t["type"] == kind]
        if sub:
            w = sum(1 for t in sub if t["profit"] > 0)
            by_dir[kind] = {
                "count": len(sub),
                "win_rate": 100.0 * w / len(sub),
                "net": sum(t["profit"] for t in sub),
            }

    return {
        "trades": len(trades),
        "wins": len(wins),
        "losses": len(losses),
        "win_rate": 100.0 * len(wins) / len(trades),
        "pf": (gross_win / gross_loss) if gross_loss else float("inf"),
        "net": net,
        "avg_win": (gross_win / len(wins)) if wins else 0.0,
        "avg_loss": (-gross_loss / len(losses)) if losses else 0.0,
        "max_dd": dd,
        "by_dir": by_dir,
    }


def main() -> int:
    ap = argparse.ArgumentParser()
    ap.add_argument("--log")
    ap.add_argument("--history")
    args = ap.parse_args()
    if not args.log and not args.history:
        ap.error("need --log and/or --history")

    print("# Forward-test report\n")
    print(f"Generated: {datetime.now(timezone.utc):%Y-%m-%d %H:%M} UTC\n")

    if args.log:
        lg = parse_log(args.log)
        print("## Signal pipeline (from the Experts log)\n")
        print(f"- Signal checks evaluated: {lg['signal_checks']}")
        print(f"- Entries confirmed by the broker: {lg['entries_confirmed']}")
        print(f"- Order requests rejected: {lg['rejections']}")
        if lg["skips"]:
            print("\n### Why trades did not happen\n")
            print("| Reason | Count |")
            print("|---|---|")
            for reason, n in lg["skips"].most_common():
                print(f"| {reason} | {n} |")
        print()

    if args.history:
        trades = parse_history(args.history)
        s = summarise(trades)
        if not s:
            print("## Trades\n\nNo closed trades in the history export.\n")
        else:
            print("## Closed trades\n")
            print("| Metric | Value |")
            print("|---|---|")
            print(f"| Trades | {s['trades']} |")
            print(f"| Win rate | {s['win_rate']:.1f}% ({s['wins']}W / {s['losses']}L) |")
            print(f"| Profit factor | {s['pf']:.2f} |")
            print(f"| Net | {s['net']:.2f} |")
            print(f"| Average win | {s['avg_win']:.2f} |")
            print(f"| Average loss | {s['avg_loss']:.2f} |")
            print(f"| Max drawdown (closed-trade curve) | {s['max_dd']:.2f} |")
            print("\n### By direction\n")
            print("| Side | Trades | Win rate | Net |")
            print("|---|---|---|---|")
            for kind, d in s["by_dir"].items():
                print(f"| {kind} | {d['count']} | {d['win_rate']:.1f}% | {d['net']:.2f} |")
            if s["trades"] < 30:
                print(f"\n**{s['trades']} trades is below the 30-trade threshold.** "
                      "Do not draw conclusions from it.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
