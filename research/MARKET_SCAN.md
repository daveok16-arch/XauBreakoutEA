# MQL5 Market scan — XAUUSD "scalping" EAs

Date: 2026-11-30
Method: public Market listings and product pages only
(`/en/market/mt5/expert?filter=gold|scalp|xauusd` and the individual product
pages). No proprietary code was accessed — Market EAs ship as compiled `.ex5`,
and copying a paid product would be piracy. This document records what is
publicly claimed, and separates it from what can actually be verified.

## The short version

There is no single "best" XAUUSD scalper, and the Market cannot tell you which
one it is. Listings rank on rating and review count, not on verified live
results, and the numbers that would settle the question are not published in a
machine-readable form. When the same families are tested on real gold data with
a realistic cost model, the M1–M5 "scalping" category is the one that fails
first. The edge that survives lives on H1 and above, in the same
breakout/momentum family this repository already uses.

## What the Market actually shows

Ranked by rating × review count across the gold/scalp/XAUUSD listings. Price is
the listing price at scan time; almost every page runs a permanent "limited
time" discount.

| EA | Author | Rating (n) | Price | TF | Disclosed logic |
|---|---|---|---|---|---|
| Scalping Robot Pro MT5 | MQL TOOLS SL | 4.41 (180) | $1,599 | M1 | none — "market filters", "AI geopolitical filter" |
| TwisterPro Scalper | J. L. G. de Araujo Dias | 4.22 (143) | $399 | M15 | "5 validation layers", 2 modes |
| GOLD Scalper PRO MT5 | Lachezar Krastev | 4.49 (43) | $167 | — | "impulse + correction" continuation |
| Dark Gold MT5 | Marco Solito | 4.60 (102) | $199 | M5–H1 | support/resistance, trend or counter-trend |
| Smart Gold Hunter | B. B. Kortarla | 4.00 (84) | $249 | — | no grid/martingale, SL+TP |
| TALON Gold Scalper | Eusebiu Dascalu | 3.83 (24) | $97 | — | 11 internal entry modules, fixed SL + trailing |
| Ghost Scalper MT5 | T. C. Lipka | 4.19 (31) | $649 | — | 4 independent breakout/momentum strategies |
| ThunderGold Scalper | J. L. G. de Araujo Dias | 3.42 (33) | $199 | M15 | market structure + candle + volume filters |
| Adaptive Gold Scalper | Fan Yang | 3.56 (39) | $399 | — | breakout; warns it needs ECN/raw + ultra-low latency |
| Diamond Scalper MT5 | Lo Thi Mai Loan | 5.00 (11) | $399 | — | 3 strategies (trend, 2 breakout), trailing engine |
| Machinegun Breakout Scalper | Yassir Lamrichi | 5.00 (1) | $299 | — | dynamic channels, tick velocity |
| Xauusd M1 Sniper Plus | Meng Jie Zhong | — | $68 | M1 | 9 buy + 4 sell strategies, virtual SL, hedging |
| The Gold Reaper MT5 | Profalgo Limited | 4.37 (117) | $949 | — | breakout + recovery logic |
| Scalping Index Pro MT5 | MQL TOOLS SL | 5.00 (7) | $899 | — | indices, not gold |

The two most-reviewed entries (Scalping Robot Pro, TwisterPro) disclose the
least concrete logic. The best-reviewed gold *breakout* products describe the
same mechanism this repo already implements.

## What the genuine ones have in common

Reading the pages that actually describe a mechanism, the overlap is narrow:

1. **A continuation trigger** — Donchian/channel breakout, or an impulse bar
   with follow-through. Nobody credible sells a pure mean-reversion gold scalper.
2. **Hard risk control** — ATR-based SL/TP, break-even, trailing, risk-based
   lot sizing. The reputable pages all say "no grid, no martingale".
3. **Filters** — session window, spread cap, high-impact news blackout,
   volatility floor/ceiling.
4. **Selectivity** — "fewer trades, better trades". Even the M1 products claim
   to skip most bars.

Point 4 is the tell. A real M1 gold scalper that traded constantly would be
paying the broker, not making money. The ones that survive are selective, which
means they are not really M1 scalpers — they are H1/H4 systems wearing a fast
timeframe for marketing.

## What cannot be verified (and why it matters)

- **Stats are screenshots, not data.** Product pages show backtest images.
  There is no downloadable trade list or audited equity curve behind the
  headline numbers. A backtest screenshot is reproducible by anyone with a
  curve-fitting script; it is not evidence.
- **Ratings are a marketing signal.** Ratings reflect buyer sentiment and
  support quality, not strategy edge. A 5.0 with 6 reviews is noise.
- **"AI" is mostly branding.** Only one product (AI Scalping MT5) describes a
  concrete model (ONNX inference exported from an external trainer). The rest
  use "AI" to mean "some rules".
- **Live signals are self-selected.** A vendor links the signal that survived.
  Without the full set of accounts and a stated start date, a live signal link
  proves little.
- **"Limited price / N copies left" is a sales device.** It is on nearly every
  page, permanently.

## What is worth copying

Not the products — the controls. The defensible design is:

1. Continuation trigger (breakout and/or impulse), evaluated on closed bars.
2. ATR stop, fixed-R target, break-even + trailing.
3. Risk-based sizing from the actual stop distance.
4. Session, news and spread filters.
5. **A cost gate measured in R, not in points.** This is the control almost no
   listing advertises and the one that matters most for gold (see
   `SCALPER_FINDINGS.md`).
6. A time stop, so a scalp that stops moving is closed instead of held.

All six are now implemented in `Experts/XauBreakoutEA/XauBreakoutEA.mq5`.

## Caveat

This is a scan of public marketing pages, not an audit. Nothing here proves any
listed EA loses money, and nothing here proves this repo's EA makes money. It
shows what is disclosed, what is not, and which design choices survive an
honest cost model.
