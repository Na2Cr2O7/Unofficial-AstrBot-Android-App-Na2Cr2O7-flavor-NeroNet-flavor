#!/bin/bash
# Start x11vnc + noVNC for NeroNet's Xvfb :90 (VNC 5901, noVNC 6081).
# Mirrors OpenQQ's login-screen (openqq-vnc-start.sh) so the app can show the
# QQ login window as a WebUI tab.
set -u

NERONET_VERSION="${NERONET_VERSION:-2.3.3}"
NERONET_DIR="${NERONET_DIR:-/root/NeroNet-${NERONET_VERSION}-linux-arm64-with-node}"
NERONET_DISPLAY="${NERONET_DISPLAY:-90}"
NERONET_VNC_PORT="${NERONET_VNC_PORT:-5901}"
NERONET_NOVNC_PORT="${NERONET_NOVNC_PORT:-6081}"
XAUTH="$NERONET_DIR/data/xvfb.auth"

log() { printf '[neronet-vnc] %s\n' "$*"; }

# PRoot 下 /tmp/.X11-unix 的 socket 文件在另外的 proot 会话里不可见（X 走 abstract socket），
# 所以用进程判断 Xvfb；刚点完「启动 NeroNet」时 Xvfb 可能还没起来，等它最多 40 秒。
for _ in $(seq 1 40); do
  pgrep -f "Xvfb :${NERONET_DISPLAY}" >/dev/null 2>&1 && break
  sleep 1
done
if ! pgrep -f "Xvfb :${NERONET_DISPLAY}" >/dev/null 2>&1; then
  echo "NeroNet 的虚拟显示 :${NERONET_DISPLAY} 未运行，请先启动 NeroNet" >&2
  exit 1
fi

# NeroNet 2.3.3 生成的 xvfb.auth 里可能只有 :0 / :91 的条目，缺少 :90；
# 缺 :90 时 x11vnc 会报 "Authorization required"。用已有 cookie 补一条 :90。
if [ -f "$XAUTH" ]; then
  if ! xauth -f "$XAUTH" list 2>/dev/null | grep -q "unix:${NERONET_DISPLAY}\$"; then
    COOKIE="$(xauth -f "$XAUTH" list 2>/dev/null | head -n 1 | awk '{print $3}')"
    if [ -n "$COOKIE" ]; then
      xauth -f "$XAUTH" add "localhost/unix:${NERONET_DISPLAY}" MIT-MAGIC-COOKIE-1 "$COOKIE" 2>/dev/null || true
    fi
  fi
fi

export XAUTHORITY="$XAUTH"
export DISPLAY=":${NERONET_DISPLAY}"

if ! pgrep -f "x11vnc -display :${NERONET_DISPLAY}" >/dev/null 2>&1; then
  nohup x11vnc -display ":${NERONET_DISPLAY}" -auth "$XAUTH" -forever -shared \
    -rfbport "$NERONET_VNC_PORT" -localhost -nopw -noxdamage -noshm \
    >/tmp/neronet-x11vnc.log 2>&1 &
fi

if ! pgrep -f "websockify.*:${NERONET_NOVNC_PORT}" >/dev/null 2>&1; then
  nohup websockify --web=/usr/share/novnc/ \
    "127.0.0.1:${NERONET_NOVNC_PORT}" "127.0.0.1:${NERONET_VNC_PORT}" \
    >/tmp/neronet-websockify.log 2>&1 &
fi

for _ in $(seq 1 20); do
  (echo > "/dev/tcp/127.0.0.1/${NERONET_NOVNC_PORT}") 2>/dev/null && break
  sleep 0.5
done

log "noVNC 已启动: http://127.0.0.1:${NERONET_NOVNC_PORT}/vnc.html?autoconnect=true"
echo "noVNC: http://127.0.0.1:${NERONET_NOVNC_PORT}/vnc.html?autoconnect=true"
