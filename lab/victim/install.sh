#!/usr/bin/env bash
# ============================================================================
# VM1 Victim (Ubuntu) - chay MOT LAN.
#   sudo bash lab/victim/install.sh packages    # giai doan A (can Internet)
#   sudo bash lab/victim/install.sh configure    # giai doan B (offline)
#
# Dong vai may noi bo da bi chiem quyen: sinh du lieu tong hop va chu dong
# khoi tao phien HTTP/DNS/FTP ra ngoai (script trong exfil/).
# ============================================================================
MODE="${1:-all}"
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a

if want packages; then
  log "[packages]"
  apt-get update
  apt_install python3 python3-pip curl ftp dnsutils tcpdump openssh-server gettext-base
fi

if want configure; then
  log "[net] ap IP tinh + default route ${VICTIM_GW} + DNS ${RESOLVER_IP}"
  bash "$REPO_ROOT/lab/render-netplan.sh" victim
  netplan apply || warn "netplan apply canh bao - kiem tra interface ${VICTIM_IF}"

  log "Victim san sang. Chay kich ban exfil:"
  log "  bash exfil/run_scenario.sh http baseline   (ctrl/block do Gateway quyet dinh)"
  log "  sinh du lieu gia:  python3 exfil/common/datagen.py"
fi

log "Victim install xong (MODE=$MODE)."
