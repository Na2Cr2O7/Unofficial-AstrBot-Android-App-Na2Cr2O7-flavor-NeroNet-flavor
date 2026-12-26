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
  # 切换框架时清理上一个框架的残留注入：OpenQQ 会给 QQ 注入 openqq-bootstrap.so，
  # NeroNet 需要自己的 neronet_live_binding.so —— 旧 QQ 不退出就会顶着旧注入。
  if pgrep -f 'node src/main\.mjs' >/dev/null 2>&1 || pgrep -f 'openqq-display-start\.sh' >/dev/null 2>&1; then
    log '检测到 OpenQQ 在运行，先停止 OpenQQ 及其 QQ 进程'
    pkill -f 'openqq-display-start\.sh' 2>/dev/null || true
    pkill -f 'openqq-node-start\.sh' 2>/dev/null || true
    pkill -f 'node src/main\.mjs' 2>/dev/null || true
    pkill -f 'x11vnc -display :1' 2>/dev/null || true
    pkill -f 'websockify.*:6080' 2>/dev/null || true
    pkill -f 'Xvfb :1' 2>/dev/null || true
  fi
  # supervisor 没在跑时，残留的 QQ / 虚拟显示都可能是旧注入的，统一清掉再启动
  pkill -f '/opt/QQ/qq' 2>/dev/null || true
  pkill -f 'Xvfb :90' 2>/dev/null || true
  sleep 1
  log "启动 NeroNet（日志: $NERONET_DIR/.runtime/start.log）"
  nohup ./start.sh > .runtime/start.log 2>&1 &
  disown 2>/dev/null || true
fi

for _ in $(seq 1 60); do
  if port_open; then
    log "NeroNet WebUI 已就绪: http://127.0.0.1:${NERONET_WEB_PORT}"
    # 自动起登录画面（x11vnc + noVNC）：掉线/重启后无需再手动点「登录画面」。
    if [ -f /root/neronet-vnc-start.sh ]; then
      bash /root/neronet-vnc-start.sh >/dev/null 2>&1 || true
    fi
    printf '__NERONET_START_DONE__\n'
    exit 0
  fi
  sleep 2
done

log 'NeroNet WebUI 未在 120 秒内就绪，日志尾部：'
tail -n 15 .runtime/start.log 2>/dev/null || true
exit 1
