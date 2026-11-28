#!/bin/bash
# LocalNVR.app launcher: starts the bundled local server (if not already running)
# and opens the viewer in its own window. Everything stays on 127.0.0.1.
APP_CONTENTS="$(cd "$(dirname "$0")/.." && pwd)"
SRC="$APP_CONTENTS/Resources/app"
DATA="$HOME/Library/Application Support/LocalNVR"
PORT="${LOCALNVR_PORT:-8765}"
URL="http://127.0.0.1:$PORT"
mkdir -p "$DATA"

find_python() {
  local c
  for c in /Library/Frameworks/Python.framework/Versions/Current/bin/python3 \
           /Library/Frameworks/Python.framework/Versions/3.*/bin/python3 \
           /opt/homebrew/bin/python3 /usr/local/bin/python3 /usr/bin/python3; do
    [ -x "$c" ] || continue
    if "$c" -c 'import sys; sys.exit(0 if sys.version_info >= (3, 8) else 1)' >/dev/null 2>&1; then
      echo "$c"; return 0
    fi
  done
  return 1
}

if ! curl -s -o /dev/null -m 1 "$URL/api/devices" -H "Host: 127.0.0.1:$PORT"; then
  PY="$(find_python)"
  if [ -z "$PY" ]; then
    r=$(osascript -e 'display dialog "LocalNVR needs Python 3 (free from python.org).\n\nInstall Python 3, then open LocalNVR again." buttons {"Cancel", "Get Python"} default button "Get Python" with icon caution with title "LocalNVR"' 2>/dev/null)
    case "$r" in *"Get Python"*) open "https://www.python.org/downloads/macos/" ;; esac
    exit 1
  fi
  LOCALNVR_DATA="$DATA" nohup "$PY" "$SRC/server.py" >> "$DATA/server.log" 2>&1 &
  for i in $(seq 1 50); do curl -s -o /dev/null -m 1 "$URL/" && break; sleep 0.2; done
fi

if [ -d "/Applications/Google Chrome.app" ]; then
  open -na "Google Chrome" --args --app="$URL" --user-data-dir="$DATA/chrome-window" \
    --no-first-run --no-default-browser-check
else
  open "$URL"
fi
