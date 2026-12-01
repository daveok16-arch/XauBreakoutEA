#!/usr/bin/env python3
"""Generate an MT5 .set file from an EA's input declarations.

MT5's headless tester ignores ExpertParameters= in the config and reloads
MQL5/Profiles/Tester/<Expert>.set instead, so a run needs a real .set file.
That file is UTF-16LE with a BOM and one `Name=value||start||step||stop||flag`
line per input - editing it as plain text silently does nothing.

Usage:
    python3 make_set.py EA.mq5 OUT.set [Name=Value ...]
"""
import re
import sys

ENUMS = {
    "ENUM_EA_MODE": {"MODE_BREAKOUT_H1": 0, "MODE_SCALP_M5": 1},
    "ENUM_SIGNAL_MODE": {"SIGNAL_BREAKOUT": 0, "SIGNAL_MOMENTUM": 1, "SIGNAL_BOTH": 2},
    "ENUM_TIMEFRAMES": {
        "PERIOD_CURRENT": 0, "PERIOD_M1": 1, "PERIOD_M5": 5, "PERIOD_M15": 15,
        "PERIOD_M30": 30, "PERIOD_H1": 16385, "PERIOD_H4": 16388,
        "PERIOD_D1": 16408, "PERIOD_W1": 32769, "PERIOD_MN1": 49153,
    },
}

INPUT_RE = re.compile(
    r"^\s*input\s+(\w+)\s+(\w+)\s*=\s*([^;]+);", re.MULTILINE
)


def coerce(typename: str, raw: str):
    raw = raw.strip()
    if typename == "bool":
        return 1 if raw.lower() == "true" else 0
    if typename in ("int", "long", "ulong", "uint", "short", "char"):
        return int(float(raw))
    if typename in ("double", "float"):
        return float(raw)
    if typename in ENUMS:
        if raw in ENUMS[typename]:
            return ENUMS[typename][raw]
        return int(raw)
    return raw


def main() -> int:
    if len(sys.argv) < 3:
        print(__doc__)
        return 2
    src, out = sys.argv[1], sys.argv[2]
    overrides = dict(a.split("=", 1) for a in sys.argv[3:])

    text = open(src, encoding="utf-8").read()
    rows, seen = [], set()
    for typename, name, default in INPUT_RE.findall(text):
        if name in seen:
            continue
        seen.add(name)
        value = coerce(typename, overrides.get(name, default))
        if isinstance(value, float):
            rows.append(f"{name}={value}||{value}||0.0||0.0||N")
        else:
            rows.append(f"{name}={value}||{value}||1||0||N")

    missing = set(overrides) - seen
    if missing:
        print(f"unknown input(s): {', '.join(sorted(missing))}", file=sys.stderr)
        return 1

    with open(out, "wb") as fh:
        fh.write(b"\xff\xfe")
        fh.write(("\r\n".join(rows) + "\r\n").encode("utf-16-le"))
    print(f"{len(rows)} inputs -> {out}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
