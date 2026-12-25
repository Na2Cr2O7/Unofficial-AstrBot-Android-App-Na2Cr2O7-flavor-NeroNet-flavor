#!/usr/bin/env bash
# Immutable bootstrap for the signed AstrBot Android shared installer.
# It intentionally contains only update, verification, and migration logic.

set -euo pipefail

INSTALLER_OWNER="MuFengDR"
INSTALLER_REPO="AstrBot-Android-Scripts"
INSTALLER_FORMAT="astrbot-android-installer-v1"
BOOTSTRAP_VERSION="0.1.0"
STATE_DIR="/root/.astrbot-android/installer"
CURRENT_DIR="$STATE_DIR/current"
CURRENT_SCRIPT="$CURRENT_DIR/astrbot-startup.sh"
PUBLIC_KEY_FILE="$STATE_DIR/installer-public.pem"
RESOLVED_GITHUB_PROXY=""
# uv 0.14+ 默认用内容寻址缓存（.l2s 符号链接），在 Android/PRoot 下 linkat 会 EPERM/ENOENT，
# 导致 aiocqhttp 构建时 "failed to copy file ... .l2s.xxx No such file or directory"。
# 固定用 0.13.x（未被该改动影响的最后一个系列）。
UV_PIN_VERSION="${ASTRBOT_UV_VERSION:-0.13.5}"

log() { printf '[AstrBot Installer] %s\n' "$*"; }
fail() { printf '[AstrBot Installer] ERROR: %s\n' "$*" >&2; exit 1; }

github_url() {
  local asset="$1"
  local url="https://github.com/$INSTALLER_OWNER/$INSTALLER_REPO/releases/latest/download/$asset"
  local proxy="${RESOLVED_GITHUB_PROXY:-}"
  case "$proxy" in
    '') printf '%s\n' "$url" ;;
    https://*|http://*) printf '%s/%s\n' "${proxy%/}" "$url" ;;
    *) fail "Invalid GitHub proxy value: $proxy" ;;
  esac
}

resolve_github_proxy() {
  local configured="${ASTRBOT_GITHUB_PROXY:-direct}" candidate status
  case "$configured" in
    ''|direct)
      RESOLVED_GITHUB_PROXY=""
      return 0
      ;;
    https://*|http://*)
      RESOLVED_GITHUB_PROXY="${configured%/}"
      log "Using configured GitHub proxy: $RESOLVED_GITHUB_PROXY"
      return 0
      ;;
    auto) ;;
    *) fail "Invalid GitHub proxy value: $configured" ;;
  esac

  for candidate in \
    https://ghfast.top \
    https://gh-proxy.com \
    https://ghproxy.net \
    https://ghproxy.cc \
    https://gh.dpik.top \
    https://gh.monlor.com \
    https://gh.chjina.com \
    https://github.boki.moe \
    https://gh.jasonzeng.dev \
    https://gh.geekertao.top \
    https://gh.nxnow.top \
    https://down.npee.cn; do
    status="$(curl -fL --connect-timeout 10 --max-time 20 -o /dev/null -s -w '%{http_code}' "$candidate/https://raw.githubusercontent.com/astral-sh/uv/main/README.md" || true)"
    if [ "$status" = "200" ]; then
      RESOLVED_GITHUB_PROXY="$candidate"
      log "Using GitHub proxy: $RESOLVED_GITHUB_PROXY"
      return 0
    fi
  done
  log 'No GitHub proxy responded; trying a direct connection.'
}

ensure_tools() {
  local command package
  local missing_packages=()
  for command in curl openssl tar sha256sum base64; do
    command -v "$command" >/dev/null 2>&1 && continue
    case "$command" in
      sha256sum|base64) package="coreutils" ;;
      *) package="$command" ;;
    esac
    [[ " ${missing_packages[*]} " == *" $package "* ]] || \
      missing_packages+=("$package")
  done
  # The certificate bundle is what curl actually needs.  dpkg can briefly
  # report an interrupted state even when the usable bundle already exists.
  [ -s /etc/ssl/certs/ca-certificates.crt ] || \
    missing_packages+=(ca-certificates)
  [ "${#missing_packages[@]}" -eq 0 ] && return 0

  log "Installing bootstrap requirements: ${missing_packages[*]}"
  export DEBIAN_FRONTEND=noninteractive
  apt-get -o Acquire::ForceIPv4=true update || true
  apt-get -o Acquire::ForceIPv4=true install -y "${missing_packages[@]}"
}

write_public_key() {
  mkdir -p "$STATE_DIR"
  cat > "$PUBLIC_KEY_FILE" <<'EOF'
-----BEGIN PUBLIC KEY-----
MCowBQYDK2VwAyEAHDetO46oTvQSJ7mPKwdhLazNgXqDRVpU3nWrv1nmMU8=
-----END PUBLIC KEY-----
EOF
  if grep -q '__ASTRBOT_INSTALLER_ED25519_PUBLIC_KEY__' "$PUBLIC_KEY_FILE"; then
    fail 'The installer signing public key has not been configured in this APK.'
  fi
  chmod 600 "$PUBLIC_KEY_FILE"
}

manifest_value() {
  local key="$1"
  local file="$2"
  sed -nE "s/.*\"${key}\"[[:space:]]*:[[:space:]]*\"([^\"]*)\".*/\1/p" "$file" | head -n 1
}

validate_manifest() {
  local manifest="$1"
  local signature="$2"
  local artifact="$3"
  local format declared sha version
  format="$(manifest_value format "$manifest")"
  declared="$(manifest_value artifact "$manifest")"
  sha="$(manifest_value sha256 "$manifest")"
  version="$(manifest_value version "$manifest")"

  [ "$format" = "$INSTALLER_FORMAT" ] || fail 'Unsupported installer manifest format.'
  [ "$declared" = "$artifact" ] || fail 'Manifest artifact name does not match the requested payload.'
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || \
    fail 'Installer manifest version must be semantic version major.minor.patch.'
  case "$artifact" in
    astrbot-installer-v*.tar.gz) ;;
    *) fail 'Invalid installer artifact name.' ;;
  esac
  case "$sha" in
    *[!0-9a-fA-F]*|'') fail 'Manifest SHA-256 is invalid.' ;;
  esac
  [ "${#sha}" -eq 64 ] || fail 'Manifest SHA-256 must contain 64 hexadecimal characters.'

  openssl pkeyutl -verify -rawin -pubin -inkey "$PUBLIC_KEY_FILE" \
    -in "$manifest" -sigfile "$signature" >/dev/null 2>&1 || \
    fail 'Installer manifest signature verification failed.'
}

archive_paths_are_safe() {
  tar -tzf "$1" | awk '
    $0 == "" || $0 ~ /^\// || $0 ~ /(^|\/)\.\.?(\/|$)/ { exit 1 }
  '
}

reject_installer_downgrade() {
  local manifest="$1"
  local current incoming
  local -a current_parts incoming_parts
  local index
  [ -f "$STATE_DIR/version" ] || return 0
  current="$(cat "$STATE_DIR/version" 2>/dev/null || true)"
  incoming="$(manifest_value version "$manifest")"
  [ -n "$current" ] || return 0
  [[ "$current" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || return 0
  [ "$current" = "$incoming" ] && return 0

  IFS='.' read -r -a current_parts <<< "$current"
  IFS='.' read -r -a incoming_parts <<< "$incoming"
  for index in 0 1 2; do
    if (( 10#${incoming_parts[index]} < 10#${current_parts[index]} )); then
      fail "Refusing signed installer downgrade from $current to $incoming."
    fi
    if (( 10#${incoming_parts[index]} > 10#${current_parts[index]} )); then
      return 0
    fi
  done
  return 0
}

verify_payload() {
  local payload="$1"
  local manifest="$2"
  local expected actual
  expected="$(manifest_value sha256 "$manifest")"
  actual="$(sha256sum "$payload" | awk '{print $1}')"
  [ "$actual" = "$expected" ] || fail 'Installer payload SHA-256 verification failed.'
}

install_payload() (
  local payload="$1"
  local manifest="$2"
  local signature="$3"
  local stage previous
  stage="$(mktemp -d "$STATE_DIR/.stage.XXXXXX")"
  trap 'rm -rf "$stage"' EXIT

  archive_paths_are_safe "$payload" || fail 'Installer archive contains an unsafe path.'
  tar -tzf "$payload" | grep -qx 'astrbot-installer/astrbot-startup.sh' || \
    fail 'Installer archive has an unexpected layout.'
  reject_installer_downgrade "$manifest"
  tar -xzf "$payload" -C "$stage" --no-same-owner --no-same-permissions
  [ -f "$stage/astrbot-installer/astrbot-startup.sh" ] || fail 'Installer archive is missing the runtime script.'
  chmod 700 "$stage/astrbot-installer/astrbot-startup.sh"

  rm -rf "$STATE_DIR/current.new"
  mv "$stage/astrbot-installer" "$STATE_DIR/current.new"
  previous="$STATE_DIR/previous-$(date +%Y%m%d-%H%M%S)"
  [ -d "$CURRENT_DIR" ] && mv "$CURRENT_DIR" "$previous"
  mv "$STATE_DIR/current.new" "$CURRENT_DIR"
  cp "$manifest" "$STATE_DIR/installed-manifest.json"
  cp "$signature" "$STATE_DIR/installed-manifest.sig"
  manifest_value version "$manifest" > "$STATE_DIR/version"
  log "Installed shared installer $(cat "$STATE_DIR/version" 2>/dev/null || echo unknown)."
)

download_manifest() {
  local destination="$1"
  local manifest="$destination/manifest.json"
  local signature="$destination/manifest.sig"
  local artifact
  mkdir -p "$destination"
  curl -fL --connect-timeout 20 --max-time 120 "$(github_url manifest.json)" -o "$manifest" || \
    fail 'Could not download the installer manifest.'
  curl -fL --connect-timeout 20 --max-time 120 "$(github_url manifest.sig)" -o "$signature" || \
    fail 'Could not download the installer manifest signature.'
  artifact="$(manifest_value artifact "$manifest")"
  validate_manifest "$manifest" "$signature" "$artifact"
  printf '%s\n' "$artifact"
}

download_release() {
  local destination="$1"
  local artifact
  artifact="$(download_manifest "$destination")"
  curl -fL --connect-timeout 20 --max-time 600 "$(github_url "$artifact")" -o "$destination/$artifact" || \
    fail 'Could not download the installer payload.'
  verify_payload "$destination/$artifact" "$destination/manifest.json"
  printf '%s\n' "$artifact"
}

migrate_legacy_settings() {
  local config_dir="/root/.config/astrbot-android"
  local config_file="$config_dir/installer.env"
  local flags_dir="$config_dir/flags"
  local legacy="/root/astrbot-startup.sh"
  local custom encoded
  [ -f "$legacy" ] || return 0
  mkdir -p "$flags_dir"
  if [ ! -f "$config_file" ]; then
    custom="$(sed -n 's/^CUSTOM_GIT_CLONE="\(.*\)"$/\1/p' "$legacy" | head -n 1)"
    encoded="$(printf '%s' "$custom" | base64 | tr -d '\n')"
    printf 'CUSTOM_GIT_CLONE_B64=%s\n' "$encoded" > "$config_file"
    log 'Migrated the legacy custom Git clone setting.'
  fi
  if grep -qx 'REINSTALL_PLUGINS_FLAG=1' "$legacy" 2>/dev/null; then
    : > "$flags_dir/reinstall-plugins"
    log 'Migrated the legacy plugin dependency reinstall flag.'
  fi
}

fetch_and_install() (
  local temporary artifact
  temporary="$(mktemp -d "$STATE_DIR/.download.XXXXXX")"
  trap 'rm -rf "$temporary"' EXIT
  artifact="$(download_release "$temporary")"
  install_payload "$temporary/$artifact" "$temporary/manifest.json" "$temporary/manifest.sig"
)

import_and_install() (
  local package="$1"
  local temporary artifact
  [ -f "$package" ] || fail "Offline installer package does not exist: $package"
  temporary="$(mktemp -d "$STATE_DIR/.import.XXXXXX")"
  trap 'rm -rf "$temporary"' EXIT
  archive_paths_are_safe "$package" || fail 'Offline installer package contains an unsafe path.'
  tar -xzf "$package" -C "$temporary" || fail 'Could not unpack the offline installer package.'
  [ -f "$temporary/manifest.json" ] && [ -f "$temporary/manifest.sig" ] || \
    fail 'Offline installer package is missing its signed manifest.'
  artifact="$(manifest_value artifact "$temporary/manifest.json")"
  [ -f "$temporary/$artifact" ] || fail 'Offline installer package is missing its payload.'
  validate_manifest "$temporary/manifest.json" "$temporary/manifest.sig" "$artifact"
  verify_payload "$temporary/$artifact" "$temporary/manifest.json"
  install_payload "$temporary/$artifact" "$temporary/manifest.json" "$temporary/manifest.sig"
)

ensure_installer() {
  local version
  version="$(cat "$STATE_DIR/version" 2>/dev/null || true)"
  if [ -x "$CURRENT_SCRIPT" ] && [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
    log "Using installed shared installer $version."
    return 0
  fi
  log 'No shared installer is installed; downloading the first verified version.'
  fetch_and_install
}

require_installer() {
  local version
  [ -x "$CURRENT_SCRIPT" ] || \
    fail 'No verified installer is installed. Download, update, or import the installer first.'
  version="$(cat "$STATE_DIR/version" 2>/dev/null || true)"
  [[ "$version" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || \
    fail 'The installed installer version is invalid. Update or import the installer again.'
}

check_update() (
  local temporary artifact latest current
  temporary="$(mktemp -d "$STATE_DIR/.check.XXXXXX")"
  trap 'rm -rf "$temporary"' EXIT
  artifact="$(download_manifest "$temporary")"
  latest="$(manifest_value version "$temporary/manifest.json")"
  current="$(cat "$STATE_DIR/version" 2>/dev/null || echo not-installed)"
  log "Current version: $current"
  log "Verified remote version: ${latest:-unknown}"
  log 'No local installer files were changed.'
)

usage() {
  cat <<'EOF'
Usage:
  astrbot-installer-bootstrap.sh --prepare
  astrbot-installer-bootstrap.sh --ensure
  astrbot-installer-bootstrap.sh --check
  astrbot-installer-bootstrap.sh --update
  astrbot-installer-bootstrap.sh --import /path/to/offline-package.tar.gz
  astrbot-installer-bootstrap.sh --run --step <base|uv|napcat|astrbot|opencode|all>
EOF
}

# ---------------------------------------------------------------------------
# 官方安装脚本快速通道（在调用签名安装器之前先做一次更快的准备）
#   uv      : https://astral.sh/uv/install.sh 装到 ~/.local/bin，布局与安装器一致
#   AstrBot : 先用 codeload tarball + 国内 PyPI 镜像铺好 ~/AstrBot 与 .venv，
#             签名安装器随后会跳过慢速的 git clone 与依赖解析
# 设置 ASTRBOT_SKIP_FAST_INSTALLERS=1 可关闭。
# ---------------------------------------------------------------------------
# ---------------------------------------------------------------------------
# uv 版本固定：0.14.0 起缓存改为内容寻址（文件以 .l2s.* 符号链接保存），
# 在 PRoot 下复制/硬链接这些条目会失败（No such file or directory / EPERM），
# 典型报错：Failed to download and build aiocqhttp==1.4.4 -> failed to copy file
#   from .../archive-v0/.../.l2s._imp.py0001: No such file or directory。
# 这里负责在安装前把过新的 uv 换回 UV_PIN_VERSION，并使用独立的缓存目录。
# ---------------------------------------------------------------------------
uv_version_of() {
  "$HOME/.local/bin/uv" --version 2>/dev/null | awk '{print $2}' || true
}

uv_needs_downgrade() {
  local v="$1" major minor
  [ -n "$v" ] || return 1
  major="${v%%.*}"
  minor="${v#*.}"
  minor="${minor%%.*}"
  case "$major" in ''|*[!0-9]*) return 1 ;; esac
  case "$minor" in ''|*[!0-9]*) return 1 ;; esac
  if [ "$major" -gt 0 ]; then return 0; fi
  if [ "$minor" -ge 14 ]; then return 0; fi
  return 1
}

install_pinned_uv() {
  local arch asset url tmp
  case "$(uname -m)" in
    aarch64|arm64) arch="aarch64" ;;
    x86_64|amd64) arch="x86_64" ;;
    *) log "uv pin: unsupported architecture $(uname -m)"; return 1 ;;
  esac
  case "${ASTRBOT_GITHUB_PROXY:-auto}" in
    auto|'') resolve_github_proxy ;;
    https://*|http://*) RESOLVED_GITHUB_PROXY="${ASTRBOT_GITHUB_PROXY%/}" ;;
    direct) RESOLVED_GITHUB_PROXY="" ;;
  esac
  asset="uv-${arch}-unknown-linux-gnu.tar.gz"
  url="https://github.com/astral-sh/uv/releases/download/${UV_PIN_VERSION}/${asset}"
  if [ -n "${RESOLVED_GITHUB_PROXY:-}" ]; then
    url="${RESOLVED_GITHUB_PROXY%/}/$url"
  fi
  tmp="$(mktemp -d)"
  log "Downloading pinned uv ${UV_PIN_VERSION}: ${url}"
  if curl -fL --retry 2 --connect-timeout 20 --max-time 600 "$url" -o "$tmp/uv.tgz" &&
     tar -xzf "$tmp/uv.tgz" -C "$tmp" --strip-components 1 &&
     [ -s "$tmp/uv" ]; then
    mkdir -p "$HOME/.local/bin"
    cp -f "$tmp/uv" "$HOME/.local/bin/uv"
    [ -s "$tmp/uvx" ] && cp -f "$tmp/uvx" "$HOME/.local/bin/uvx"
    chmod +x "$HOME/.local/bin/uv" "$HOME/.local/bin/uvx" 2>/dev/null || true
    rm -rf "$tmp"
    log "Pinned uv: $("$HOME/.local/bin/uv" --version 2>/dev/null || echo unknown)"
    return 0
  fi
  rm -rf "$tmp"
  log 'uv pin: download or extract failed'
  return 1
}

ensure_uv_compatible() {
  local v
  v="$(uv_version_of)"
  if [ -n "$v" ] && uv_needs_downgrade "$v"; then
    log "uv ${v} uses the new .l2s cache layout which breaks under PRoot; pinning uv ${UV_PIN_VERSION}"
    if install_pinned_uv; then
      export UV_CACHE_DIR="$HOME/.cache/uv-${UV_PIN_VERSION}"
    fi
  fi
  # 统一的缓存目录：避免误读 0.14 留下的内容寻址缓存
  if [ -z "${UV_CACHE_DIR:-}" ]; then
    export UV_CACHE_DIR="$HOME/.cache/uv-${UV_PIN_VERSION}"
  fi
  return 0
}

fast_uv() {
  [ "${ASTRBOT_SKIP_FAST_INSTALLERS:-0}" = "1" ] && return 0
  [ -x "$HOME/.local/bin/uv" ] && return 0
  command -v curl >/dev/null 2>&1 || return 0
  # 先装固定版本（官方 install.sh 现在装的是 0.14+，在 PRoot 下无法 uv sync）
  if install_pinned_uv; then
    grep -q '\.local/bin' "$HOME/.bashrc" 2>/dev/null || echo 'export PATH=$HOME/.local/bin:$PATH' >> "$HOME/.bashrc"
    log 'Fast path: pinned uv installed.'
    return 0
  fi
  log 'Fast path: installing uv via https://astral.sh/uv/install.sh'
  if timeout 600 sh -c 'curl -LsSf https://astral.sh/uv/install.sh | sh' >>"$HOME/uv-official-install.log" 2>&1 &&
     [ -x "$HOME/.local/bin/uv" ]; then
    log 'Fast path: uv installed by the official script.'
    grep -q '\.local/bin' "$HOME/.bashrc" 2>/dev/null || echo 'export PATH=$HOME/.local/bin:$PATH' >> "$HOME/.bashrc"
  else
    log 'Fast path: official uv install failed; the signed installer will handle it.'
  fi
  return 0
}

fast_astrbot() {
  [ "${ASTRBOT_SKIP_FAST_INSTALLERS:-0}" = "1" ] && return 0
  local dir="$HOME/AstrBot" tarball tag
  if [ -d "$dir" ] && [ -f "$dir/main.py" ] && [ -f "$dir/pyproject.toml" ]; then
    return 0
  fi
  [ -x "$HOME/.local/bin/uv" ] || fast_uv
  command -v curl >/dev/null 2>&1 || return 0
  tag="$(timeout 30 git ls-remote --tags --sort='-v:refname' 'https://github.com/AstrBotDevs/AstrBot.git' 2>/dev/null \
        | awk -F/ '{print $3}' | sed 's/\^{}//g' | grep -E '^v?[0-9]+(\.[0-9]+){1,2}$' | head -n 1 || true)"
  tag="${tag:-master}"
  tarball="$HOME/.cache/astrbot-src-${tag}.tar.gz"
  mkdir -p "$HOME/.cache"
  log "Fast path: downloading AstrBot source tarball for $tag"
  if curl -fL --retry 2 --connect-timeout 20 --max-time 900 \
        "https://codeload.github.com/AstrBotDevs/AstrBot/tar.gz/${tag}" -o "$tarball" &&
     mkdir -p "${dir}.fast" &&
     tar -xzf "$tarball" -C "${dir}.fast" --strip-components=1; then
    rm -rf "$dir"
    mv "${dir}.fast" "$dir"
    rm -f "$tarball"
    log 'Fast path: AstrBot source ready.'
    if [ ! -d "$dir/.venv" ] && [ -x "$HOME/.local/bin/uv" ]; then
      log 'Fast path: syncing AstrBot dependencies from the China PyPI mirror'
      ( cd "$dir" && UV_DEFAULT_INDEX="${ASTRBOT_PYPI_INDEX:-https://pypi.tuna.tsinghua.edu.cn/simple}" \
          "$HOME/.local/bin/uv" sync ) >>"$HOME/astrbot-fast-sync.log" 2>&1 ||
        log 'Fast path: uv sync failed; the signed installer will retry.'
    fi
  else
    rm -rf "${dir}.fast" "$tarball"
    log 'Fast path: tarball download failed; the signed installer will clone instead.'
  fi
  return 0
}

fast_prepare() {
  # 快速通道是尽力而为：任何失败都必须静默回落，不能触发 set -e 中止主流程
  set +e
  set +o pipefail
  case "${1:-}" in
    uv) fast_uv ;;
    astrbot) fast_uv; fast_astrbot ;;
  esac
  set -o pipefail
  set -e
  return 0
}
main() {
  local command="${1:---help}"
  case "$command" in
    --prepare)
      ensure_tools
      log 'Bootstrap requirements are ready.'
      ;;
    --ensure|--check|--update)
      ensure_tools
      resolve_github_proxy
      write_public_key
      migrate_legacy_settings
      case "$command" in
        --ensure) ensure_installer ;;
        --check) check_update ;;
        --update) fetch_and_install ;;
      esac
      ;;
    --import)
      [ "$#" -eq 2 ] || fail '--import requires an offline package path.'
      ensure_tools
      write_public_key
      migrate_legacy_settings
      import_and_install "$2"
      ;;
    --run)
      shift
      require_installer
      fast_step=""
      if [ "${1:-}" = "--step" ]; then fast_step="${2:-}"; fi
      ensure_uv_compatible
      fast_prepare "$fast_step"
      ensure_uv_compatible
      exec "$CURRENT_SCRIPT" "$@"
      ;;
    --help|-h|help) usage ;;
    *) usage; exit 2 ;;
  esac
}

main "$@"
