#!/bin/bash
# NeroNet (ARM64, with bundled Node) installer for the AstrBot Android Ubuntu environment.
# Shipped inside the APK. Downloads the official release tarball through the
# configured GitHub mirror first, falls back to direct GitHub.
set -euo pipefail
umask 077

NERONET_VERSION="${NERONET_VERSION:-2.3.3}"
NERONET_PKG="NeroNet-${NERONET_VERSION}-linux-arm64-with-node"
NERONET_DIR="${NERONET_DIR:-/root/${NERONET_PKG}}"
NERONET_STATE_DIR="${NERONET_STATE_DIR:-/root/.neronet-android}"
NERONET_MARKER="${NERONET_STATE_DIR}/installed.json"
NERONET_URL="${NERONET_URL:-https://github.com/RinkaSK/NeroNet/releases/download/v${NERONET_VERSION}/${NERONET_PKG}.tar.gz}"
NERONET_FORCE_REINSTALL="${NERONET_FORCE_REINSTALL:-0}"
TMPDIR="${TMPDIR:-/tmp}"
export TMPDIR
mkdir -p "$TMPDIR" "$NERONET_STATE_DIR"

log()  { printf '[neronet-install] %s\n' "$*"; }
fail() { printf '[neronet-install] ERROR: %s\n' "$*" >&2; exit 1; }

proxy_url() {
  local url="$1" proxy="${ASTRBOT_GITHUB_PROXY:-auto}"
  case "$proxy" in
    ''|direct) printf '%s\n' "$url" ;;
    https://*|http://*) printf '%s\n' "${proxy%/}/$url" ;;
    *) printf '%s\n' "https://gh-proxy.com/$url" ;;
  esac
}

curl_file() {
  local url="$1" out="$2"
  curl -fL --retry 2 --connect-timeout 20 --max-time 1800 \
    -A 'neronet-android-installer' "$url" -o "$out"
}

# aria2c 多连接下载（比单连接 curl/wget 快）；不可用时退回 curl。
aria2_file() {
  local url="$1" out="$2" dir base
  dir="$(dirname "$out")"
  base="$(basename "$out")"
  aria2c --allow-overwrite=true --auto-file-renaming=false \
    --dir="$dir" --out="$base" \
    -x 8 -s 8 -k 1M --max-tries=1 --connect-timeout=15 --timeout=20 \
    --lowest-speed-limit=80K --summary-interval=0 --console-log-level=warn \
    --user-agent='neronet-android-installer' "$url"
}

# 统一的文件下载入口：优先 aria2c，其次 curl。
download_file() {
  local url="$1" out="$2"
  if command -v aria2c >/dev/null 2>&1; then
    aria2_file "$url" "$out"
  else
    curl_file "$url" "$out"
  fi
}

apt_install() {
  export DEBIAN_FRONTEND=noninteractive
  apt-get -o Acquire::ForceIPv4=true update || true
  apt-get -o Acquire::ForceIPv4=true install -y --no-install-recommends "$@"
}

is_installed() {
  [ -s "${NERONET_DIR}/scripts/start-neronet.sh" ] || return 1
  [ -s "$NERONET_MARKER" ] || return 1
  grep -q "\"neronet\": \"${NERONET_VERSION}\"" "$NERONET_MARKER" 2>/dev/null
}

# NeroNet needs a virtual display, xdotool, ImageMagick (import), zbarimg, qrencode,
# the ALSA runtime for QQ, and CJK fonts. Install whatever is missing.
ensure_deps() {
  local missing=()
  command -v Xvfb >/dev/null 2>&1 || missing+=(xvfb)
  command -v xdotool >/dev/null 2>&1 || missing+=(xdotool)
  command -v convert >/dev/null 2>&1 || missing+=(imagemagick)
  command -v zbarimg >/dev/null 2>&1 || missing+=(zbar-tools)
  command -v qrencode >/dev/null 2>&1 || missing+=(qrencode)
  command -v aria2c >/dev/null 2>&1 || missing+=(aria2)
  if [ ! -e /usr/lib/aarch64-linux-gnu/libasound.so.2 ]; then
    missing+=(libasound2t64)
  fi
  if [ ! -d /usr/share/fonts/truetype/wqy ] && [ ! -d /usr/share/fonts/wqy-microhei ]; then
    missing+=(fonts-wqy-microhei)
  fi
  if [ ${#missing[@]} -gt 0 ]; then
    log "安装缺失依赖: ${missing[*]}"
    apt_install "${missing[@]}" || fail "apt 安装依赖失败: ${missing[*]}"
  fi
}

install_neronet() {
  # Stop an existing NeroNet before replacing its directory (QQ keeps running).
  if [ -x "${NERONET_DIR}/stop.sh" ]; then
    (cd "$NERONET_DIR" && ./stop.sh >/dev/null 2>&1) || true
  fi

  local direct tarball
  direct="$NERONET_URL"
  tarball="$TMPDIR/neronet-${NERONET_VERSION}.tar.gz"
  rm -f "$tarball"

  # 依次尝试：当前配置的镜像 → 实测较快的公共镜像 → GitHub 直连。
  # --speed-limit/--speed-time 让慢镜像尽快让位，不至于卡到超时。
  local candidates=()
  local configured="${ASTRBOT_GITHUB_PROXY:-auto}"
  if [ "$configured" != "auto" ] && [ "$configured" != "direct" ] && [ -n "$configured" ]; then
    candidates+=("$configured")
  fi
  candidates+=(https://gh.monlor.com https://gh.dpik.top https://gh.geekertao.top https://ghproxy.net https://gh.chjina.com https://gh-proxy.com)
  local got=0 base url
  for base in "${candidates[@]}"; do
    url="${base%/}/$direct"
    log "下载 NeroNet ${NERONET_VERSION}（镜像: ${base}）"
    rm -f "$tarball"
    if command -v aria2c >/dev/null 2>&1; then
      aria2_file "$url" "$tarball" 2>/dev/null || true
      if tar -tzf "$tarball" >/dev/null 2>&1; then
        got=1
        break
      fi
    elif curl -fL --retry 1 --connect-timeout 15 --max-time 1200 \
         --speed-time 15 --speed-limit 80000 \
         -A 'neronet-android-installer' "$url" -o "$tarball" 2>/dev/null &&
       tar -tzf "$tarball" >/dev/null 2>&1; then
      got=1
      break
    fi
  done
  if [ "$got" != 1 ]; then
    log "镜像都失败，尝试 GitHub 直连"
    rm -f "$tarball"
    download_file "$direct" "$tarball" && tar -tzf "$tarball" >/dev/null 2>&1 || fail "NeroNet 安装包下载失败"
  fi
  log "NeroNet 安装包下载完成: $(du -h "$tarball" | cut -f1)"

  local staging="$TMPDIR/neronet-stage-$$"
  rm -rf "$staging"
  mkdir -p "$staging"
  tar -xzf "$tarball" -C "$staging" || fail "解压 NeroNet 失败"
  [ -s "$staging/${NERONET_PKG}/scripts/start-neronet.sh" ] ||
    fail "解压结果缺少 ${NERONET_PKG}/scripts/start-neronet.sh"
  chmod 700 "$staging/${NERONET_PKG}"/*.sh "$staging/${NERONET_PKG}/scripts"/*.sh 2>/dev/null || true

  # 保留旧 data（登录态/配置/OneBot 令牌）
  local backup=""
  if [ -d "$NERONET_DIR/data" ]; then
    backup="$TMPDIR/neronet-data-backup-$$"
    rm -rf "$backup"
    cp -a "$NERONET_DIR/data" "$backup" 2>/dev/null || backup=""
  fi

  rm -rf "$NERONET_DIR" 2>/dev/null || true
  if [ -d "$NERONET_DIR" ]; then
    mv "$NERONET_DIR" "${NERONET_DIR}.old-$(date +%s)" 2>/dev/null ||
      fail "无法清理 $NERONET_DIR"
  fi
  mv "$staging/${NERONET_PKG}" "$NERONET_DIR"
  rm -rf "$staging" "$tarball"
  if [ -n "$backup" ] && [ -d "$backup" ]; then
    rm -rf "$NERONET_DIR/data"
    mv "$backup" "$NERONET_DIR/data"
  fi

  python3 - "$NERONET_MARKER" "$NERONET_VERSION" <<'PY'
import json, sys, time
json.dump({
    "neronet": sys.argv[2],
    "installedAt": int(time.time()),
}, open(sys.argv[1], "w", encoding="utf-8"), ensure_ascii=False, indent=2)
PY
  chmod 600 "$NERONET_MARKER"
  log "NeroNet ${NERONET_VERSION} 安装完成: ${NERONET_DIR}"
}

main() {
  log "NeroNet ${NERONET_VERSION}（ARM64 + 内置 Node）"
  if [ "$NERONET_FORCE_REINSTALL" != 1 ] && is_installed; then
    log "NeroNet ${NERONET_VERSION} 已安装"
    ensure_deps
    printf '__NERONET_ALREADY_INSTALLED__\n'
    printf '__NERONET_INSTALL_DONE__\n'
    return 0
  fi
  ensure_deps
  install_neronet
  printf '__NERONET_INSTALL_DONE__\n'
}

main "$@"
