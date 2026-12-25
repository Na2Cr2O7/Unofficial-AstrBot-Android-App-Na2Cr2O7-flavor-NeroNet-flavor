#!/bin/bash
# Stop the noVNC/x11vnc we started for NeroNet's display (keeps Xvfb + QQ running).
set -u

NERONET_VNC_PORT="${NERONET_VNC_PORT:-5901}"
NERONET_NOVNC_PORT="${NERONET_NOVNC_PORT:-6081}"

pkill -f 'x11vnc -display :90' 2>/dev/null || true
pkill -f "websockify.*:${NERONET_NOVNC_PORT}" 2>/dev/null || true
echo "NeroNet noVNC 已停止"
