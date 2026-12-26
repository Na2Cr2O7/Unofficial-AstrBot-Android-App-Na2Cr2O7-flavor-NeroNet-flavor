#!/bin/bash
# Install and start OpenSSH server inside the Ubuntu container.
# 不设置 root 密码：请先在终端里运行  passwd root  设置/修改密码，然后才能用密码 SSH 登录。
set -u

SSHD_PORT="${SSHD_PORT:-10022}"

log() { printf '[sshd-install] %s\n' "$*"; }

export DEBIAN_FRONTEND=noninteractive

if ! command -v sshd >/dev/null 2>&1; then
  log '安装 openssh-server...'
  apt-get -o Acquire::ForceIPv4=true update || true
  apt-get -o Acquire::ForceIPv4=true install -y --no-install-recommends openssh-server || {
    log 'ERROR: openssh-server 安装失败'
    exit 1
  }
fi

# 幂等补配置（沿用 sshd_config：用户之前手工加的就是这种写法）
CFG=/etc/ssh/sshd_config
touch "$CFG"
grep -qE "^[[:space:]]*Port[[:space:]]+${SSHD_PORT}[[:space:]]*$" "$CFG" ||
  printf '\nPort %s\n' "$SSHD_PORT" >> "$CFG"
grep -qE '^[[:space:]]*PermitRootLogin[[:space:]]+yes[[:space:]]*$' "$CFG" ||
  printf 'PermitRootLogin yes\n' >> "$CFG"
grep -qE '^[[:space:]]*PasswordAuthentication[[:space:]]+yes[[:space:]]*$' "$CFG" ||
  printf 'PasswordAuthentication yes\n' >> "$CFG"

mkdir -p /run/sshd
chmod 755 /run/sshd 2>/dev/null || true
ssh-keygen -A >/dev/null 2>&1 || true

# 重启 sshd 让配置生效
if pgrep -f '(^|/)sshd($| )' >/dev/null 2>&1; then
  log '重启 sshd...'
  pkill -f '/usr/sbin/sshd' 2>/dev/null || pkill -x sshd 2>/dev/null || true
  sleep 1
fi
/usr/sbin/sshd -p "$SSHD_PORT" || { log 'ERROR: sshd 启动失败'; exit 1; }

ok=0
for _ in $(seq 1 20); do
  if (echo > "/dev/tcp/127.0.0.1/${SSHD_PORT}") 2>/dev/null; then ok=1; break; fi
  sleep 0.5
done
if [ "$ok" != 1 ]; then
  log 'ERROR: sshd 启动了但端口未打开'
  exit 1
fi

IP="$(hostname -I 2>/dev/null | awk '{print $1}')"
log "sshd 已启动，监听端口 ${SSHD_PORT}"
log "连接: ssh root@${IP:-<本机IP>} -p ${SSHD_PORT}"

# root 密码状态：不自动改密，只提示
STATE="$(passwd -S root 2>/dev/null | awk '{print $2}')"
case "$STATE" in
  P) log 'root 已设置密码；如需修改/忘记密码：在终端运行  passwd root' ;;
  L|NP|'')
    log '⚠ root 还没有设置密码！请先在终端运行： passwd root'
    log '  设置密码后才能用密码 SSH 登录（本脚本不会替你设置密码）'
    ;;
  *) log "root 密码状态: ${STATE}（如需修改：终端运行 passwd root）" ;;
esac

printf '__SSHD_INSTALL_DONE__\n'
