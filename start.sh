#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

if [ ! -f "./pocketbase" ]; then
  echo "ERROR: pocketbase binary not found. Run ./setup.sh first."
  exit 1
fi

./pocketbase serve --http=localhost:8090 &
PB_PID=$!

echo ""
echo "  PocketBase → http://localhost:8090"
echo "  Vis        → http://localhost:8090/dweb-vis.html"
echo "  Form       → http://localhost:8090/dweb-form.html"
echo "  Admin      → http://localhost:8090/_/"
echo ""

sleep 1
xdg-open "http://localhost:8090/dweb-vis.html" 2>/dev/null || true
xdg-open "http://localhost:8090/dweb-form.html" 2>/dev/null || true

trap "kill $PB_PID 2>/dev/null; echo 'PocketBase stopped.'" EXIT INT TERM
wait "$PB_PID"
