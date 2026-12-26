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
# LinuxQQ：NeroNet 运行必需的 QQ 客户端（与 OpenQQ 安装脚本同一固定版本）。
# 只装 NeroNet（不装 OpenQQ）时也必须把 QQ 装上，否则 NeroNet 等不到 QQ 登录。
QQ_VERSION="${QQ_VERSION:-3.2.35-54395}"
QQ_DEB_NAME="${QQ_DEB_NAME:-QQ_3.2.35_261103_arm64_01.deb}"
QQ_DEB_URL="${QQ_DEB_URL:-https://qqdl.gtimg.cn/qqfile/QQNTV2/9.9.37/release/816b3c79/${QQ_DEB_NAME}}"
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
  # 登录画面（noVNC）所需：x11vnc + websockify + novnc + xauth
  command -v x11vnc >/dev/null 2>&1 || missing+=(x11vnc)
  command -v websockify >/dev/null 2>&1 || missing+=(websockify)
  [ -d /usr/share/novnc ] || missing+=(novnc)
  command -v xauth >/dev/null 2>&1 || missing+=(xauth)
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

linuxqq_ready() {
  local version
  version="$(dpkg-query -W -f='${Version}' linuxqq 2>/dev/null || true)"
  [ "$version" = "$QQ_VERSION" ]
}

validate_linuxqq_deb() {
  local file="$1" arch package
  [ -s "$file" ] || return 1
  dpkg-deb --info "$file" >/dev/null 2>&1 || return 1
  arch="$(dpkg-deb -f "$file" Architecture 2>/dev/null)"
  package="$(dpkg-deb -f "$file" Package 2>/dev/null)"
  version="$(dpkg-deb -f "$file" Version 2>/dev/null)"
  case "$arch" in arm64|aarch64) ;; *) return 1 ;; esac
  [ "$package" = "linuxqq" ] || return 1
  [ "$version" = "$QQ_VERSION" ]
}

get_linuxqq_signed_url() {
  local bare_url="$1"
  local api_url="https://im.qq.com/http2rpc/gotrpc/noauth/trpc.qqntv2.urlsign.UrlSign/GetSign"
  local response_file="$TMPDIR/linuxqq-sign.json"
  local normalized_file="$TMPDIR/linuxqq-sign-normalized.json"
  local payload
  LINUXQQ_SIGNED_URL=""
  payload="$(printf '{"url":"%s"}' "$bare_url")"
  log "Requesting a signed LinuxQQ download URL"
  curl -fL --connect-timeout 15 --max-time 30 \
    -A 'Mozilla/5.0 (X11; Linux aarch64) AppleWebKit/537.36 Chrome/124 Safari/537.36' \
    -e 'https://im.qq.com/' \
    -H 'Accept: application/json, text/plain, */*' \
    -H 'Content-Type: application/json' \
    -H 'x-oidb: {"uint32_command":"0x9b8e","uint32_service_type":1}' \
    --data "$payload" "$api_url" -o "$response_file" || return 1
  sed 's#\\/#/#g; s#\\u0026#\&#g; s#\\u003d#=#g' "$response_file" > "$normalized_file"
  LINUXQQ_SIGNED_URL="$(grep -Eo '"url"[[:space:]]*:[[:space:]]*"[^"]+"' "$normalized_file" |
    head -n 1 | sed -E 's/^"url"[[:space:]]*:[[:space:]]*"//; s/"$//')"
  case "$LINUXQQ_SIGNED_URL" in
    https://*.deb|https://*.deb\?*) return 0 ;;
    *) LINUXQQ_SIGNED_URL=""; return 1 ;;
  esac
}

download_linuxqq() {
  local dest="$1"
  local part="${dest}.part"
  local candidate
  for candidate in \
    "${ASTRBOT_LINUXQQ_FILE:-}" \
    "/root/${QQ_DEB_NAME}" \
    "/sdcard/Download/${QQ_DEB_NAME}" \
    "/storage/emulated/0/Download/${QQ_DEB_NAME}"; do
    [ -n "$candidate" ] && [ -f "$candidate" ] || continue
    if validate_linuxqq_deb "$candidate"; then
      log "Using local LinuxQQ package: $candidate"
      cp -f "$candidate" "$dest"
      return 0
    fi
  done

  rm -f "$part"
  if ! curl_file "$QQ_DEB_URL" "$part"; then
    log "Direct LinuxQQ URL failed; trying signed URL"
    get_linuxqq_signed_url "$QQ_DEB_URL" || return 1
    curl_file "$LINUXQQ_SIGNED_URL" "$part" || return 1
  fi
  validate_linuxqq_deb "$part" || { rm -f "$part"; return 1; }
  mv -f "$part" "$dest"
}

ensure_linuxqq() {
  if linuxqq_ready; then
    log "LinuxQQ ${QQ_VERSION} already installed"
    return 0
  fi
  local deb="/root/${QQ_DEB_NAME}"
  if ! validate_linuxqq_deb "$deb"; then
    rm -f "$deb"
    download_linuxqq "$deb" || fail 'could not download the pinned LinuxQQ package'
  fi
  validate_linuxqq_deb "$deb" || fail 'LinuxQQ package validation failed'
  log "Installing LinuxQQ ${QQ_VERSION}"
  local sound_package
  if apt-cache show libasound2t64 >/dev/null 2>&1; then
    sound_package=libasound2t64
  else
    sound_package=libasound2
  fi
  apt_install libnss3 libgbm1 libnspr4 "$sound_package"
  apt-get install -y --allow-downgrades "$deb" || {
    apt-get -f install -y
    apt-get install -y --allow-downgrades "$deb"
  }
  linuxqq_ready || fail 'LinuxQQ installation did not reach the pinned version'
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
  ensure_deps
  # QQ 是 NeroNet 的运行必需依赖：装 NeroNet 时一起确保 LinuxQQ 已安装。
  # （已在 is_installed 分支之前调用，所以重装 NeroNet 也会补装缺失的 QQ。）
  ensure_linuxqq
  if [ "$NERONET_FORCE_REINSTALL" != 1 ] && is_installed; then
    log "NeroNet ${NERONET_VERSION} 已安装"
    printf '__NERONET_ALREADY_INSTALLED__\n'
    printf '__NERONET_INSTALL_DONE__\n'
    return 0
  fi
  install_neronet
  printf '__NERONET_INSTALL_DONE__\n'
}

main "$@"
