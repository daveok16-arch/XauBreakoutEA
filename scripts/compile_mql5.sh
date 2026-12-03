#!/usr/bin/env bash
# Compile the EA with MetaEditor under Wine (Linux).
# Requires a Wine Staging prefix with MetaTrader 5 installed - see AGENTS.md.
set -uo pipefail

export WINEPREFIX="${WINEPREFIX:-$HOME/.mt5}"
export WINEARCH=win64
export WINEDEBUG=-all
export WINEDLLOVERRIDES="mscoree,mshtml="
export PATH=/opt/wine-staging/bin:$PATH

REPO="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
MT5="$WINEPREFIX/drive_c/Program Files/MetaTrader 5"
MQL5="$MT5/MQL5"
EA_WIN='X:\Experts\XauBreakoutEA\XauBreakoutEA.mq5'
LOG=/tmp/mql5_compile.log

[[ -f "$MT5/MetaEditor64.exe" ]] || { echo "MetaEditor not found under $MT5" >&2; exit 1; }
[[ -f "$MQL5/Include/Trade/Trade.mqh" ]] || { echo "MQL5 standard library missing; run terminal64.exe once" >&2; exit 1; }

XVFB_PID=""
if [[ -z "${DISPLAY:-}" ]]; then
   for n in 91 92 93 94; do
      if [[ ! -e "/tmp/.X${n}-lock" ]]; then
         Xvfb ":$n" -screen 0 1280x1024x24 -nolisten tcp >/tmp/xvfb_build.log 2>&1 &
         XVFB_PID=$!
         export DISPLAY=":$n"
         break
      fi
   done
   trap '[[ -n "$XVFB_PID" ]] && kill "$XVFB_PID" 2>/dev/null' EXIT
   sleep 2
fi

# MetaEditor silently fails on paths containing spaces, so compile via X:.
ln -sfn "$MQL5" "$WINEPREFIX/dosdevices/x:"
ln -sfn "$REPO/Experts/XauBreakoutEA" "$MQL5/Experts/XauBreakoutEA"
for f in RiskManager.mqh NewsGuard.mqh; do
   ln -sfn "$REPO/Include/$f" "$MQL5/Include/$f"
done

rm -f "$LOG"
( cd "$MT5" && wine MetaEditor64.exe /compile:"$EA_WIN" /log:'Z:\tmp\mql5_compile.log' >/dev/null 2>&1 )

RESULT="$(iconv -f UTF-16LE -t UTF-8 "$LOG" 2>/dev/null | tr -d '\r' | grep -a 'Result:' | tail -1)"
if [[ -z "$RESULT" ]]; then
   echo "No compiler result - MetaEditor did not run (display/Wine problem)" >&2
   exit 1
fi
echo "$RESULT"
iconv -f UTF-16LE -t UTF-8 "$LOG" 2>/dev/null | tr -d '\r' | grep -aE ': (error|warning)' || true
[[ "$RESULT" == *"0 errors"* ]] || exit 1
