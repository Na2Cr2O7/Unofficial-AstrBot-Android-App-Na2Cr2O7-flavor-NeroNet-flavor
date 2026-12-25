#!/bin/bash
# Start NeroNet (PRoot) in the background and wait until its WebUI port answers.
# The app writes this script's path into an in-container shell so the background
# supervisor stays alive together with the terminal session.
set -u

NERONET_VERSION="${NERONET_VERSION:-2.3.3}"
NERONET_DIR="${NERONET_DIR:-/root/NeroNet-${NERONET_VERSION}-linux-arm64-with-node}"
NERONET_WEB_PORT="${NERONET_WEB_PORT:-5099}"

log() { printf '[neronet-start] %s\n' "$*"; }

[ -s "$NERONET_DIR/scripts/start-neronet.sh" ] || { echo "NeroNet 未安装（缺少 $NERONET_DIR）"; exit 1; }
cd "$NERONET_DIR" || exit 1
mkdir -p .runtime

port_open() {
  (echo > "/dev/tcp/127.0.0.1/${NERONET_WEB_PORT}") 2>/dev/null
}

if pgrep -f 'NeroNet-.*/app/index.mjs supervisor' >/dev/null 2>&1; then
  log 'NeroNet 已在运行'
else
  log "启动 NeroNet（日志: $NERONET_DIR/.runtime/start.log）"
  nohup ./start.sh > .runtime/start.log 2>&1 &
  disown 2>/dev/null || true
fi

for _ in $(seq 1 60); do
  if port_open; then
    log "NeroNet WebUI 已就绪: http://127.0.0.1:${NERONET_WEB_PORT}"
    printf '__NERONET_START_DONE__\n'
    exit 0
  fi
  sleep 2
done

log 'NeroNet WebUI 未在 120 秒内就绪，日志尾部：'
tail -n 15 .runtime/start.log 2>/dev/null || true
exit 1
