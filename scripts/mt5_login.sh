#!/usr/bin/env bash
# Log the terminal into a broker account, then report what the terminal says.
# Credentials come from the environment so they never appear in argv:
#   EXNESS_LOGIN, EXNESS_PASSWORD, EXNESS_SERVER
set -uo pipefail

export WINEPREFIX="${WINEPREFIX:-$HOME/.mt5}"
export WINEARCH=win64
export WINEDEBUG=-all
export WINEDLLOVERRIDES="mscoree,mshtml="
export PATH=/opt/wine-staging/bin:$PATH

MT5="$WINEPREFIX/drive_c/Program Files/MetaTrader 5"
LOGIN="${EXNESS_LOGIN:?set EXNESS_LOGIN}"
PASS="${EXNESS_PASSWORD:?set EXNESS_PASSWORD}"
SERVER="${EXNESS_SERVER:?set EXNESS_SERVER}"
INI="$MT5/login.ini"
TODAY="$(date +%Y%m%d)"
TLOG="$MT5/logs/$TODAY.log"

if [[ -z "${DISPLAY:-}" ]]; then
   Xvfb :95 -screen 0 1280x1024x24 -nolisten tcp >/tmp/xvfb_login.log 2>&1 &
   XVFB_PID=$!
   export DISPLAY=:95
   trap 'kill "$XVFB_PID" 2>/dev/null' EXIT
   sleep 2
fi

wineserver -k 2>/dev/null
sleep 2
umask 077
printf '[Common]\nLogin=%s\nPassword=%s\nServer=%s\nKeepPrivate=0\n' "$LOGIN" "$PASS" "$SERVER" > "$INI"
chmod 600 "$INI"
trap 'rm -f "$INI"; [[ -n "${XVFB_PID:-}" ]] && kill "$XVFB_PID" 2>/dev/null' EXIT

( cd "$MT5" && wine terminal64.exe /portable /config:'C:\Program Files\MetaTrader 5\login.ini' >/dev/null 2>&1 & )

for _ in $(seq 1 24); do
   sleep 5
   if grep -qa "authorized on" "$TLOG" 2>/dev/null; then
      echo "LOGIN OK"
      grep -aE "authorized on|login [0-9]+" "$TLOG" | tail -3
      exit 0
   fi
   if grep -qaE "invalid account|Invalid account|account disabled|Authorization failed" "$TLOG" 2>/dev/null; then
      echo "LOGIN FAILED"
      grep -aiE "invalid account|disabled|authorization failed|no connection" "$TLOG" | tail -3
      exit 1
   fi
done
echo "TIMEOUT - no authorization line in $TLOG"
tail -5 "$TLOG" 2>/dev/null
exit 1
