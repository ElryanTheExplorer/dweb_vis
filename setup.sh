#!/usr/bin/env bash
set -euo pipefail
DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
cd "$DIR"

# ── 1. Download PocketBase ──────────────────────────────────────────────────
if [ ! -f "./pocketbase" ]; then
  echo "Detecting latest PocketBase release..."
  PB_VER=$(curl -sf "https://api.github.com/repos/pocketbase/pocketbase/releases/latest" \
    | python3 -c "import sys,json; print(json.load(sys.stdin)['tag_name'][1:])" 2>/dev/null \
    || echo "0.23.4")
  ARCH=$(uname -m)
  case "$ARCH" in
    x86_64)  ARCH_TAG="amd64" ;;
    aarch64) ARCH_TAG="arm64" ;;
    *)       echo "ERROR: Unsupported architecture: $ARCH"; exit 1 ;;
  esac
  URL="https://github.com/pocketbase/pocketbase/releases/download/v${PB_VER}/pocketbase_${PB_VER}_linux_${ARCH_TAG}.zip"
  echo "Downloading PocketBase v${PB_VER} (${ARCH_TAG})..."
  curl -L "$URL" -o /tmp/pocketbase.zip
  unzip -o /tmp/pocketbase.zip pocketbase -d "$DIR"
  rm /tmp/pocketbase.zip
  chmod +x "$DIR/pocketbase"
  echo "Downloaded pocketbase v${PB_VER}"
else
  echo "pocketbase binary already present."
fi

# ── 2. Create pb_public/ symlinks ──────────────────────────────────────────
mkdir -p pb_public
for f in dweb-vis.html dweb-form.html; do
  if [ ! -e "pb_public/$f" ]; then
    ln -s "../$f" "pb_public/$f"
    echo "Linked pb_public/$f"
  fi
done

# ── 3. Start PocketBase ────────────────────────────────────────────────────
echo ""
echo "Starting PocketBase..."
./pocketbase serve --http=localhost:8090 &
PB_PID=$!

for i in $(seq 1 20); do
  curl -sf http://localhost:8090/api/health > /dev/null 2>&1 && break
  sleep 0.5
done
curl -sf http://localhost:8090/api/health > /dev/null 2>&1 \
  || { echo "ERROR: PocketBase failed to start."; kill "$PB_PID" 2>/dev/null; exit 1; }

# ── 4. Open admin UI for first-time setup ─────────────────────────────────
echo ""
echo "Opening admin UI at http://localhost:8090/_/"
xdg-open "http://localhost:8090/_/" 2>/dev/null \
  || sensible-browser "http://localhost:8090/_/" 2>/dev/null \
  || echo "  → Open http://localhost:8090/_/ in your browser."
echo ""
read -rp "Create your admin account in the browser, then press Enter… "
echo ""

# ── 5 & 6. Prompt for credentials and authenticate (retry loop) ───────────
TOKEN=""
while [ -z "$TOKEN" ]; do
  read -rp "Admin email: " ADMIN_EMAIL
  read -rsp "Admin password: " ADMIN_PASSWORD
  echo ""

  AUTH_RESP=$(curl -s -X POST "http://localhost:8090/api/collections/_superusers/auth-with-password" \
    -H "Content-Type: application/json" \
    -d "{\"identity\":\"${ADMIN_EMAIL}\",\"password\":\"${ADMIN_PASSWORD}\"}")

  TOKEN=$(echo "$AUTH_RESP" | python3 -c "import sys,json; d=json.load(sys.stdin); print(d.get('token',''))" 2>/dev/null || true)

  if [ -z "$TOKEN" ]; then
    echo "Auth failed. Response: $AUTH_RESP"
    echo "Try again (or Ctrl-C to quit)."
    echo ""
  fi
done
echo "Authenticated."

# ── helper: create collection if it doesn't exist ─────────────────────────
create_collection(){
  local resp code name
  resp=$(curl -s -X POST "http://localhost:8090/api/collections" \
    -H "Content-Type: application/json" \
    -H "Authorization: ${TOKEN}" \
    -d "$1")
  name=$(echo "$resp" | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('name',''))" 2>/dev/null || true)
  code=$(echo "$resp" | python3 -c "import sys,json;d=json.load(sys.stdin);print(d.get('code',''))" 2>/dev/null || true)
  if [ -n "$name" ]; then
    echo "  Created '$name'."
  elif [ "$code" = "400" ]; then
    echo "  Already exists (migrations applied) — skipping."
  else
    echo "  ERROR creating collection: $resp"; kill "$PB_PID" 2>/dev/null; exit 1
  fi
}

# ── 7 & 8. Create collections ─────────────────────────────────────────────
echo "Creating collections..."
create_collection '{
  "name":"nodes","type":"base","fields":[
    {"name":"node_id","type":"text","required":true},
    {"name":"label","type":"text","required":true},
    {"name":"type","type":"text","required":false},
    {"name":"common_name","type":"text","required":false},
    {"name":"tag_line","type":"text","required":false},
    {"name":"description","type":"text","required":false},
    {"name":"community","type":"text","required":false},
    {"name":"url","type":"text","required":false},
    {"name":"twitter","type":"text","required":false},
    {"name":"github_repo","type":"text","required":false},
    {"name":"github_profile","type":"text","required":false},
    {"name":"organisation","type":"text","required":false},
    {"name":"areas_of_work","type":"json","required":false},
    {"name":"stack","type":"json","required":false},
    {"name":"project_type","type":"json","required":false},
    {"name":"relies_on","type":"json","required":false},
    {"name":"tags","type":"json","required":false},
    {"name":"license","type":"text","required":false},
    {"name":"maturity","type":"text","required":false},
    {"name":"topology","type":"text","required":false},
    {"name":"encryption","type":"text","required":false},
    {"name":"closeness","type":"number","required":false},
    {"name":"betweenness","type":"number","required":false},
    {"name":"degree","type":"number","required":false},
    {"name":"status","type":"text","required":false},
    {"name":"submitted_at","type":"text","required":false},
    {"name":"submitter_email","type":"email","required":false},
    {"name":"submitter_notes","type":"text","required":false}
  ]}'
create_collection '{"name":"edges","type":"base","fields":[
  {"name":"source","type":"text","required":false},
  {"name":"target","type":"text","required":false},
  {"name":"type","type":"text","required":false}
]}'

# ── 9. Set access rules ───────────────────────────────────────────────────
NODES_ID=$(curl -s "http://localhost:8090/api/collections/nodes" \
  -H "Authorization: ${TOKEN}" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
curl -s -X PATCH "http://localhost:8090/api/collections/${NODES_ID}" \
  -H "Content-Type: application/json" \
  -H "Authorization: ${TOKEN}" \
  -d '{"listRule":"status = \"approved\"","viewRule":"","createRule":"","updateRule":null,"deleteRule":null}' > /dev/null

EDGES_ID=$(curl -s "http://localhost:8090/api/collections/edges" \
  -H "Authorization: ${TOKEN}" \
  | python3 -c "import sys,json; print(json.load(sys.stdin)['id'])")
curl -s -X PATCH "http://localhost:8090/api/collections/${EDGES_ID}" \
  -H "Content-Type: application/json" \
  -H "Authorization: ${TOKEN}" \
  -d '{"listRule":"","viewRule":"","createRule":"","updateRule":null,"deleteRule":null}' > /dev/null

echo "  Access rules set."

kill "$PB_PID" 2>/dev/null || true
echo ""
echo "Setup complete. Next:"
echo "  python3 seed.py    ← seed the database (run before ./start.sh)"
echo "  ./start.sh         ← daily use"
