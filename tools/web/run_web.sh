#!/bin/bash
# Builds the GMWebXR demo for HTML5 (Igor), serves it and runs a plan in headless Edge with an emulated headset (IWER).
# Laptop (Windows, Git Bash):  bash tools/web/run_web.sh <plan.json> [config] [url query]
#   NOBUILD=1 reuses the last build.   Work folder: $GMWEBXR_WORK or D:/gmx_webxr/<config>.
set -u
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
PLAN="$(cd "$(dirname "$1")" && pwd)/$(basename "$1")"
CONFIG="${2:-Default}"
QUERY="${3:-}"
WORK="${GMWEBXR_WORK:-D:/gmx_webxr/$CONFIG}"
mkdir -p "$WORK"
[ -d "$ROOT/tools/web/iwer/node_modules/iwer" ] || (cd "$ROOT/tools/web/iwer" && npm install --no-audit --no-fund)
if [ -z "${NOBUILD:-}" ]; then
  python "$ROOT/tools/gen_project.py" || exit 1
  echo "== build ($CONFIG)"
  powershell -NoProfile -ExecutionPolicy Bypass -File "$(cygpath -w "$ROOT/../GameNetworkingSockets/tools/html5_check/build_html5.ps1")" \
      -Project "$(cygpath -w "$ROOT/source/GMWebXR_gml/GMWebXR.yyp")" -Out "$(cygpath -w "$WORK")" -Config "$CONFIG"
  [ -f "$WORK/out/game.zip" ] || { echo "BUILD FAILED"; iconv -f utf-16 -t utf-8 "$WORK/build.log" | grep -iE "error" | head -20; exit 1; }
  rm -rf "$WORK/site"; mkdir -p "$WORK/site"; (cd "$WORK/site" && unzip -q ../out/game.zip)
fi
PORT=$((20000 + RANDOM % 20000))
python "$ROOT/../GameNetworkingSockets/tools/html5_check/serve.py" "$WORK/site" $PORT > "$WORK/serve.log" 2>&1 &
SERVER=$!
sleep 1
RUN="$WORK/run_$(date +%H%M%S)"
echo "== run (port $PORT, output $RUN)"
node "$ROOT/tools/web/xr_cdp.mjs" "http://127.0.0.1:$PORT/index.html$QUERY" "$RUN" "$PLAN"
kill $SERVER 2>/dev/null
echo "$RUN" > "$WORK/last_run.txt"
grep -E "PROTO|GMWebXR|GMXR|IWER-BOOT|\[exception\]|\[timeout\]|\[eval\]|\[error\]|Unhandled|\[cdp-error\]" "$RUN/console.txt" | cut -c1-600
