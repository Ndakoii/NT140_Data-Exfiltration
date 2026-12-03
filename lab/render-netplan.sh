#!/usr/bin/env bash
# ============================================================================
# render-netplan.sh - Sinh /etc/netplan/60-lab.yaml cho may Ubuntu (victim|external)
# tu template va lab.env. Kali (gateway) dung cach khac: xem lab/gateway/apply.sh.
#
#   sudo bash lab/render-netplan.sh victim
#   sudo bash lab/render-netplan.sh external
# Sau do:  sudo netplan apply
# ============================================================================
source "$(dirname "$0")/common.sh"
require_root
set -a; load_env; set +a

vm="${1:-}"
case "$vm" in
  victim|external) ;;
  *) die "Dung: render-netplan.sh victim|external  (Kali gateway: dung lab/gateway/apply.sh)";;
esac

tmpl="$REPO_ROOT/lab/$vm/netplan/60-lab.yaml.tmpl"
[[ -f "$tmpl" ]] || die "Khong thay $tmpl"

out=/etc/netplan/60-lab.yaml
render "$tmpl" "$out" 0600
log "Da ghi $out - kiem tra noi dung roi chay: sudo netplan apply"
