#!/usr/bin/env python3
"""
Extracts the inline DATA from filled_vis.html and seeds PocketBase.

Usage:
  ./pocketbase serve --http=localhost:8090 &
  python3 seed.py

Or with env vars to skip the prompts:
  PB_ADMIN_EMAIL=you@example.com PB_ADMIN_PASSWORD=secret python3 seed.py
"""
import json, os, sys
from urllib.request import urlopen, Request
from urllib.error import HTTPError

PB_URL   = os.environ.get('PB_URL', 'http://localhost:8090')
VIS_FILE = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                        'filled_vis.html')


def pb(path, data=None, token=None):
    url  = f'{PB_URL}{path}'
    body = json.dumps(data).encode() if data is not None else None
    headers = {'Content-Type': 'application/json'}
    if token:
        headers['Authorization'] = token
    req = Request(url, data=body, headers=headers,
                  method='POST' if body else 'GET')
    try:
        with urlopen(req, timeout=10) as r:
            return json.loads(r.read())
    except HTTPError as e:
        return json.loads(e.read())


def get_token():
    email = os.environ.get('PB_ADMIN_EMAIL') or input('Admin email: ')
    pw    = os.environ.get('PB_ADMIN_PASSWORD') or input('Admin password: ')
    result = pb('/api/collections/_superusers/auth-with-password',
                {'identity': email, 'password': pw})
    token = result.get('token')
    if not token:
        print(f'Auth failed: {result}', file=sys.stderr)
        sys.exit(1)
    return token


def extract_data():
    with open(VIS_FILE) as f:
        lines = f.readlines()
    for line in lines:
        s = line.strip()
        if s.startswith('const DATA = {'):
            json_str = s[len('const DATA = '):]
            if json_str.endswith(';'):
                json_str = json_str[:-1]
            return json.loads(json_str)
    print(f'ERROR: cannot find "const DATA = {{" in {VIS_FILE}', file=sys.stderr)
    sys.exit(1)


def to_list(val):
    if val is None:
        return []
    return val if isinstance(val, list) else [val]


def seed_nodes(nodes, token):
    ok = skip = fail = 0
    for n in nodes:
        payload = dict(n)
        payload['node_id'] = n['id']
        payload.pop('id', None)
        payload['status']       = 'approved'
        payload['project_type'] = to_list(payload.get('project_type'))
        payload['areas_of_work']= to_list(payload.get('areas_of_work'))
        payload['stack']        = to_list(payload.get('stack'))
        payload['relies_on']    = to_list(payload.get('relies_on'))
        payload['tags']         = to_list(payload.get('tags'))
        payload['regional']     = to_list(payload.get('regional'))
        for f in ('closeness', 'betweenness', 'degree'):
            try:
                payload[f] = float(payload[f])
            except (TypeError, ValueError, KeyError):
                payload.pop(f, None)

        result = pb('/api/collections/nodes/records', payload, token)
        if 'id' in result:
            ok += 1
        elif result.get('code') == 400:
            skip += 1
            if skip == 1:
                print(f'  First 400 (likely duplicate): {n.get("label")} → {json.dumps(result)[:200]}')
        else:
            fail += 1
            if fail == 1:
                print(f'  First unexpected error: {n.get("label")} → {result}')

    print(f'Nodes: {ok} created, {skip} skipped (400), {fail} failed')
    return fail == 0


def seed_edges(edges, token):
    ok = skip = fail = 0
    for e in edges:
        result = pb('/api/collections/edges/records',
                    {'source': e['source'], 'target': e['target'], 'type': e.get('type', '')},
                    token)
        if 'id' in result:
            ok += 1
        elif result.get('code') == 400:
            skip += 1
        else:
            fail += 1
            if fail == 1:
                print(f'  First edge error: {e} → {result}')

    print(f'Edges: {ok} created, {skip} skipped (400), {fail} failed')
    return fail == 0


def main():
    print(f'Extracting DATA from {VIS_FILE} ...')
    data = extract_data()
    print(f'Found {len(data["nodes"])} nodes, {len(data["edges"])} edges')

    token = get_token()
    print('Authenticated. Seeding...')

    nodes_ok = seed_nodes(data['nodes'], token)
    edges_ok = seed_edges(data['edges'], token)

    if nodes_ok and edges_ok:
        print('\nDone.')
    else:
        print('\nCompleted with some failures (see above).', file=sys.stderr)
        sys.exit(1)


if __name__ == '__main__':
    main()
