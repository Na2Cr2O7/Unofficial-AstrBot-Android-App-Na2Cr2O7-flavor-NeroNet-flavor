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

# 只停 supervisor。QQ / Xvfb :90 / x11vnc（登录画面）保持运行，
# 这样 NeroNet 掉线或停止后仍能在 noVNC 里看到 QQ 窗口并重新登录。
log 'NeroNet 已停止（QQ / 显示 / 登录画面保留）'
printf '__NERONET_STOP_DONE__\n'
