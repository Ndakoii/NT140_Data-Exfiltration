#!/usr/bin/env bash
# ============================================================================
# common.sh - Ham dung chung cho cac script trong lab/.
# Cach dung o dau moi script:   source "$(dirname "$0")/../common.sh"
# (hoac ../../common.sh tuy do sau thu muc).
# ============================================================================
set -euo pipefail

# Thu muc goc cua repo (common.sh nam o lab/common.sh)
REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
LAB_ENV="${LAB_ENV:-$REPO_ROOT/lab/lab.env}"

log()  { echo "[$(date +%H:%M:%S)] $*"; }
warn() { echo "[$(date +%H:%M:%S)] CANH BAO: $*" >&2; }
die()  { echo "ERROR: $*" >&2; exit 1; }

require_root() { [[ ${EUID:-$(id -u)} -eq 0 ]] || die "Phai chay bang sudo/root."; }

# MODE: all | packages (giai doan A, can Internet) | configure (giai doan B, offline)
MODE="${MODE:-all}"
want() { [[ "$MODE" == all || "$MODE" == "$1" ]]; }

apt_install() { DEBIAN_FRONTEND=noninteractive apt-get install -y "$@"; }

# load_env - nap lab.env, cho phep lab.local.env ghi de (khong commit)
load_env() {
  [[ -f "$LAB_ENV" ]] || die "Thieu $LAB_ENV"
  # shellcheck disable=SC1090
  source "$LAB_ENV"
  # shellcheck disable=SC1091
  [[ -f "$REPO_ROOT/lab/lab.local.env" ]] && source "$REPO_ROOT/lab/lab.local.env"
  return 0
}

# render TMPL DEST [MODE] - thay bien moi truong trong template roi ghi ra DEST.
# Yeu cau lab.env da duoc export (goi: set -a; load_env; set +a).
render() {
  local tmpl="$1" dest="$2" mode="${3:-0644}"
  command -v envsubst >/dev/null || die "Thieu envsubst (apt install gettext-base)."
  [[ -f "$tmpl" ]] || die "Khong thay template $tmpl"
  local tmp; tmp="$(mktemp)"
  envsubst < "$tmpl" > "$tmp"
  install -D -m "$mode" "$tmp" "$dest"
  rm -f "$tmp"
  log "rendered $dest"
}

# install_file SRC DEST [MODE] - copy idempotent, tao thu muc neu can.
install_file() {
  local src="$1" dest="$2" mode="${3:-0644}"
  install -D -m "$mode" "$src" "$dest"
  log "installed $dest"
}

# enable_now SERVICE - enable + (re)start, bo qua loi enable tren he khong systemd.
enable_now() {
  local svc="$1"
  systemctl enable "$svc" >/dev/null 2>&1 || true
  systemctl restart "$svc"
  log "service $svc dang chay"
}
