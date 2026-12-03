#!/usr/bin/env bash
# ============================================================================
# VM3 External Server - ap dung cau hinh tu repo (idempotent).
#   sudo bash lab/external/apply.sh
# ============================================================================
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a
HERE="$(cd "$(dirname "$0")" && pwd)"

# --- 1. Authoritative DNS (bind9) cho zone tunnel.lab ----------------------
log "[bind9] authoritative NS cho ${TUNNEL_ZONE}"
render "$HERE/dns/db.tunnel.lab.tmpl"       /etc/bind/db.${TUNNEL_ZONE}
render "$HERE/dns/named.conf.lab.tmpl"      /etc/bind/named.conf.lab
if ! grep -q 'named.conf.lab' /etc/bind/named.conf; then
  echo 'include "/etc/bind/named.conf.lab";' >> /etc/bind/named.conf
fi
install -d -m 0755 -o bind -g bind /var/log/named
named-checkconf && named-checkzone "$TUNNEL_ZONE" /etc/bind/db.${TUNNEL_ZONE} >/dev/null \
  && enable_now named 2>/dev/null || enable_now bind9

# --- 2. FTP server (vsftpd) ------------------------------------------------
log "[vsftpd] FTP server, Passive ${FTP_PASV_MIN}-${FTP_PASV_MAX}"
render "$HERE/ftp/vsftpd-lab.conf.tmpl" /etc/vsftpd.conf
enable_now vsftpd

# --- 3. HTTP receiver (systemd) --------------------------------------------
log "[http-receiver] nhan POST exfil tren cong ${HTTP_RECEIVER_PORT}"
install -D -m 0755 "$HERE/http-receiver/receiver.py" /opt/exfil-lab/receiver.py
render "$HERE/http-receiver/http-receiver.service.tmpl" /etc/systemd/system/http-receiver.service
systemctl daemon-reload
enable_now http-receiver

log "apply xong. Tai dung & so SHA-256:"
log "  HTTP : da assembled trong /var/lib/exfil-lab/http/ (receiver tu so hash)"
log "  DNS  : python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log"
log "  FTP  : file trong /home/${FTP_LAB_USER}/upload/ (so hash bang sha256sum)"
