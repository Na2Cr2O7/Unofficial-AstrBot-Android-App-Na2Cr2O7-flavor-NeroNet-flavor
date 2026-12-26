#!/bin/bash
# Stop OpenQQ itself only.
# QQ / Xvfb / x11vnc / websockify are kept alive on purpose: the noVNC
# "登录画面" must stay available so the user can see the QQ window and
# re-login after QQ/NeroNet drops offline.
set -u

pkill -f 'openqq-node-start.sh' 2>/dev/null || true
pkill -f 'openqq-display-start.sh' 2>/dev/null || true
pkill -f 'node src/main\.mjs' 2>/dev/null || true

echo "OpenQQ stopped（QQ / Xvfb / x11vnc / noVNC 保留）"
