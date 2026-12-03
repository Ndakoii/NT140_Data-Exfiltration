#!/usr/bin/env bash
# ============================================================================
# VM3 External Server (Ubuntu) - chay MOT LAN.
#   sudo bash lab/external/install.sh packages    # giai doan A (can Internet)
#   sudo bash lab/external/install.sh configure    # giai doan B (offline)
#
# Mo phong ha tang do ben nhan (ke tan cong) kiem soat:
#   HTTP receiver + Authoritative NS (zone tunnel.lab) + FTP server.
# Tai dung du lieu va so khop SHA-256 voi file goc (xem apply.sh).
# ============================================================================
MODE="${1:-all}"
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a
HERE="$(cd "$(dirname "$0")" && pwd)"

if want packages; then
  log "[packages]"
  apt-get update
  apt_install bind9 bind9utils vsftpd python3 gettext-base openssh-server
fi

if want configure; then
  log "[user] tao tai khoan FTP lab: ${FTP_LAB_USER}"
  if ! id "$FTP_LAB_USER" >/dev/null 2>&1; then
    useradd -m -s /usr/sbin/nologin "$FTP_LAB_USER"
  fi
  echo "${FTP_LAB_USER}:${LAB_ONLY_FTP_PASSWORD}" | chpasswd
  install -d -m 0755 -o "$FTP_LAB_USER" -g "$FTP_LAB_USER" "/home/${FTP_LAB_USER}/upload"

  install -d -m 0755 /var/lib/exfil-lab/http
  install -d -m 0755 /var/log/exfil-lab

  bash "$HERE/apply.sh"
fi

log "External install xong (MODE=$MODE)."
