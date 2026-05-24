#!/usr/bin/env bash
# Render a filled HTML template to a 1080x1080 PNG via headless Chromium.
# Usage: render-card.sh <filled-html-path> <output-png-path>
#
# Looks for, in order:
#   1. CLAUDE_PLUGIN_ROOT/mcp/linkedin/node_modules/puppeteer/.local-chromium  (if puppeteer was installed)
#   2. /Applications/Google Chrome.app/Contents/MacOS/Google Chrome
#   3. /Applications/Chromium.app/Contents/MacOS/Chromium
#   4. $(which chromium-browser)
#   5. $(which chromium)
# Fails with a helpful message if none are found.

set -euo pipefail

if [ "$#" -ne 2 ]; then
  echo "usage: render-card.sh <html-path> <out-png-path>" >&2
  exit 1
fi

HTML_PATH="$1"
OUT_PATH="$2"

if [ ! -f "$HTML_PATH" ]; then
  echo "error: html file not found: $HTML_PATH" >&2
  exit 1
fi

mkdir -p "$(dirname "$OUT_PATH")"

CHROME=""
for cand in \
  "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome" \
  "/Applications/Chromium.app/Contents/MacOS/Chromium" \
  "$(command -v chromium-browser 2>/dev/null || true)" \
  "$(command -v chromium 2>/dev/null || true)" \
  "$(command -v google-chrome 2>/dev/null || true)"
do
  if [ -n "$cand" ] && [ -x "$cand" ]; then CHROME="$cand"; break; fi
done

if [ -z "$CHROME" ]; then
  cat >&2 <<EOF
error: no Chrome/Chromium found.

Install one of:
  - Google Chrome: https://www.google.com/chrome/
  - Chromium via Homebrew: brew install --cask chromium

Or set CHROME_PATH to a binary explicitly.
EOF
  exit 2
fi

# Use file:// URL so relative paths to render.css resolve correctly.
FILE_URL="file://$(realpath "$HTML_PATH")"

"$CHROME" \
  --headless=new \
  --disable-gpu \
  --no-sandbox \
  --hide-scrollbars \
  --window-size=1080,1080 \
  --default-background-color=00000000 \
  --screenshot="$OUT_PATH" \
  "$FILE_URL" >/dev/null 2>&1

if [ ! -s "$OUT_PATH" ]; then
  echo "error: chrome produced no output (or empty file)" >&2
  exit 3
fi

echo "$OUT_PATH"
