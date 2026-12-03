#!/usr/bin/env bash
# ============================================================================
# VM2 Gateway (Kali Linux) - chay MOT LAN de cai dat.
#   sudo bash lab/gateway/install.sh packages    # giai doan A (can Internet)
#   sudo bash lab/gateway/install.sh configure   # giai doan B (offline)
#   sudo bash lab/gateway/install.sh             # ca hai
#
# Vai tro: dinh tuyen hai phan doan, diem giam sat tap trung va thuc thi
# bien phap ngan chan (iptables egress, Unbound+RPZ, Squid). Xem docs/architecture.md.
# ============================================================================
MODE="${1:-all}"
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a
HERE="$(cd "$(dirname "$0")" && pwd)"

if want packages; then
  log "[packages] cai goi can thiet"
  apt-get update
  apt_install \
    iptables iptables-persistent gettext-base \
    unbound squid \
    suricata zeek \
    tcpdump tshark python3 \
    isc-dhcp-client openssh-server || \
    warn "Mot so goi co the khong co san tren Kali (vd zeek) - cai thu cong neu thieu."
fi

if want configure; then
  log "[sysctl] bat IPv4 forwarding, tat IPv6"
  cat > /etc/sysctl.d/90-exfil-lab.conf <<EOF
net.ipv4.ip_forward=1
net.ipv6.conf.all.disable_ipv6=1
net.ipv6.conf.default.disable_ipv6=1
EOF
  sysctl --system >/dev/null

  mkdir -p "$CAPTURE_DIR"

  # Ap dung toan bo cau hinh tu repo (idempotent)
  bash "$HERE/apply.sh"
fi

log "Gateway install xong (MODE=$MODE)."
