#!/bin/bash
# Stop NeroNet (the supervisor). Per NeroNet docs, QQ and the virtual display
# keep running; the next start.sh re-attaches to them directly.
set -u

NERONET_VERSION="${NERONET_VERSION:-2.3.3}"
NERONET_DIR="${NERONET_DIR:-/root/NeroNet-${NERONET_VERSION}-linux-arm64-with-node}"

log() { printf '[neronet-stop] %s\n' "$*"; }

if [ -x "$NERONET_DIR/stop.sh" ]; then
  (cd "$NERONET_DIR" && ./stop.sh) 2>&1 | tail -n 5
else
  pkill -f 'NeroNet-.*/app/index.mjs supervisor' 2>/dev/null || true
fi

# 官方 stop.sh 可能仍在收尾；确认 supervisor 已经退出
for _ in $(seq 1 20); do
  pgrep -f 'NeroNet-.*/app/index.mjs supervisor' >/dev/null 2>&1 || break
  sleep 0.5
done
if pgrep -f 'NeroNet-.*/app/index.mjs supervisor' >/dev/null 2>&1; then
  pkill -f 'NeroNet-.*/app/index.mjs supervisor' 2>/dev/null || true
fi

# 完整停止：同时结束 QQ 与虚拟显示，避免残留旧 QQ 进程导致下次 start
# 认领到另一个 QQ 实例。下次 start.sh 会自动重新拉起 QQ（登录态沿用 ~/.config/QQ）。
pkill -f '/opt/QQ/qq' 2>/dev/null || true
pkill -f 'Xvfb :90' 2>/dev/null || true
sleep 1
log 'NeroNet 已停止（QQ 与虚拟显示也已关闭）'
printf '__NERONET_STOP_DONE__\n'
