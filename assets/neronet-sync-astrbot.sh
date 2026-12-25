#!/bin/bash
# Make NeroNet connect to AstrBot's aiocqhttp (reverse WebSocket).
# Reads AstrBot's ws_reverse_token from its cmd_config.json and adds/updates a
# wsClients entry named "astrbot" in NeroNet's OneBot config (onebot_<uin>.json).
set -u

NERONET_VERSION="${NERONET_VERSION:-2.3.3}"
NERONET_DIR="${NERONET_DIR:-/root/NeroNet-${NERONET_VERSION}-linux-arm64-with-node}"
ASTBOT_CONFIG="${ASTBOT_CONFIG:-/root/AstrBot/data/cmd_config.json}"
ASTBOT_SEED_CONFIG="${ASTBOT_SEED_CONFIG:-/root/cmd_config.json}"

log() { printf '[neronet-sync] %s\n' "$*"; }

if [ ! -s "$ASTBOT_CONFIG" ] && [ ! -s "$ASTBOT_SEED_CONFIG" ]; then
  log '未找到 AstrBot 配置，请先安装并启动一次 AstrBot'
  exit 1
fi

python3 - "$NERONET_DIR" "$ASTBOT_CONFIG" "$ASTBOT_SEED_CONFIG" <<'PY'
import glob, json, os, sys

neronet_dir, cfg_path, seed_path = sys.argv[1:4]

def load(path):
    with open(path, encoding='utf-8-sig') as f:
        return json.load(f)

astr = None
for p in (cfg_path, seed_path):
    if p and os.path.exists(p):
        try:
            astr = load(p)
            break
        except Exception as e:
            print('[neronet-sync] 读取 AstrBot 配置失败:', e)
if not astr:
    print('__NERONET_SYNC_NOASTRBOT__')
    sys.exit(0)

token, port = '', 0
for item in astr.get('platform', []) or []:
    if isinstance(item, dict) and item.get('type') == 'aiocqhttp':
        token = str(item.get('ws_reverse_token') or '').strip()
        port = int(item.get('ws_reverse_port') or 0)
        break
if not token or not port:
    print('__NERONET_SYNC_NOASTRBOT__')
    print('[neronet-sync] AstrBot 没有可用的 aiocqhttp 反向 WS 配置')
    sys.exit(0)

files = sorted(glob.glob(os.path.join(neronet_dir, 'data', 'config', 'onebot_*.json')))
if not files:
    print('__NERONET_SYNC_NOONEBOT__')
    print('[neronet-sync] 尚未生成 NeroNet OneBot 配置（请先在 NeroNet 登录 QQ）')
    sys.exit(0)

changed = False
for path in files:
    try:
        cfg = load(path)
    except Exception as e:
        print('[neronet-sync] 读取失败', path, e)
        continue
    networks = cfg.setdefault('networks', {})
    clients = networks.setdefault('wsClients', [])
    url = f'ws://127.0.0.1:{port}/ws'
    entry = {
        'name': 'astrbot',
        'url': url,
        'role': 'Universal',
        'enabled': True,
        'accessToken': token,
        'messageFormat': 'array',
        'reportSelfMessage': False,
        'reconnectIntervalMs': 5000,
    }
    found = None
    for i, c in enumerate(clients):
        if isinstance(c, dict) and c.get('name') == 'astrbot':
            found = i
            break
    file_changed = False
    if found is None:
        clients.append(entry)
        file_changed = True
    else:
        old = clients[found]
        merged = dict(old)
        merged.update(entry)
        if merged != old:
            clients[found] = merged
            file_changed = True
    if file_changed:
        changed = True
        tmp = path + '.tmp'
        with open(tmp, 'w', encoding='utf-8') as f:
            json.dump(cfg, f, ensure_ascii=False, indent=2)
        os.replace(tmp, path)
        print(f'[neronet-sync] 已更新 {os.path.basename(path)} → {url}')

print('__NERONET_SYNC_CHANGED__' if changed else '__NERONET_SYNC_UNCHANGED__')
PY
