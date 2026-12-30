#!/bin/sh
# Serves the built game on this machine only and opens it. Another port: ./run.sh 9000
cd "$(dirname "$0")" || exit 1
port="${1:-8014}"
[ -f dist/index.html ] || ./build.sh || exit 1
url="http://localhost:$port/"
echo "Vitriol is at $url  (Ctrl+C stops it)"
( sleep 1; if command -v open >/dev/null; then open "$url"; elif command -v xdg-open >/dev/null; then xdg-open "$url"; fi ) >/dev/null 2>&1 &
exec python3 -m http.server "$port" --bind 127.0.0.1 --directory dist
