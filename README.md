# DWEB Map

A force-directed network visualization of the decentralized web ecosystem, with a contribution form for community submissions.

- **Vis** — D3 force-directed graph, fetches live from PocketBase
- **Form** — multi-step submission form, posts to PocketBase as `status=pending`
- **Backend** — [PocketBase](https://pocketbase.io) (single binary, SQLite)
- **Hosting** — Docker + Caddy (TLS handled automatically)

---

## Option A — Docker (production / self-hosting)

```bash
git clone <this-repo>
cd dweb_vis

# Set your domain (or leave blank for localhost)
echo "DOMAIN=yourdomain.com" > .env

docker compose up -d
```

Then:

1. Open `https://yourdomain.com/_/` and create your admin account
2. Seed the database:
   ```bash
   docker compose exec pocketbase sh -c "cd /pb && python3 seed.py"
   ```
   > Or run `python3 seed.py` locally pointing at the remote — set `PB_URL=https://yourdomain.com` and pass credentials via env vars (see seed.py).

The vis is at `https://yourdomain.com/dweb-vis.html`, the form at `/dweb-form.html`.

---

## Option B — Local development

**Requirements:** `bash`, `curl`, `unzip`, `python3`

```bash
# First-time setup (downloads PocketBase, creates collections)
./setup.sh
```

`setup.sh` will:
- Download the PocketBase binary for your architecture
- Create symlinks in `pb_public/` so PocketBase serves the HTML files
- Start PocketBase and open the admin UI in your browser
- Ask you to create an admin account, then authenticate
- Create the `nodes` and `edges` collections with correct access rules

```bash
# Seed the database with the existing 181 nodes and 161 edges
python3 seed.py
```

```bash
# Daily use — starts PocketBase and opens both pages
./start.sh
```

Vis: `http://localhost:8090/dweb-vis.html`  
Form: `http://localhost:8090/dweb-form.html`  
Admin: `http://localhost:8090/_/`

---

## Reviewing submissions

New form submissions land in the `nodes` collection with `status=pending`. They won't appear in the vis until you set them to `status=approved` via the PocketBase admin UI at `/_/`.

---

## Files

| File | Purpose |
|---|---|
| `dweb-vis.html` | Visualization — fetches approved nodes/edges from PocketBase |
| `dweb-form.html` | Contribution form — posts pending submissions |
| `filled_vis.html` | Original dataset (seed source only, not served) |
| `seed.py` | Reads `filled_vis.html`, POSTs all nodes and edges to PocketBase |
| `setup.sh` | First-time local setup |
| `start.sh` | Daily local run |
| `Dockerfile` | PocketBase + static files |
| `docker-compose.yml` | PocketBase + Caddy |
| `Caddyfile` | Reverse proxy config, TLS via Let's Encrypt |
| `pb_migrations/` | Schema migrations (auto-applied by PocketBase on first start) |
