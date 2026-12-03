#!/usr/bin/env bash
# ============================================================================
# set-mode.sh - Chuyen che do thi nghiem tren Gateway giua ctrl va block.
#   sudo bash lab/gateway/set-mode.sh ctrl     # KHONG ngan chan (do duong co so)
#   sudo bash lab/gateway/set-mode.sh block    # BAT ngan chan (iptables + RPZ + Squid)
#
# Day la cong tac cho 12 cau hinh thuc nghiem (xem docs/methodology.md):
#   3 kenh x 2 bien the (baseline/evasion) x 2 cau hinh (ctrl/block).
#
# Tac dong:
#   iptables FORWARD : ctrl = cho qua het; block = egress filtering (default-deny).
#   Unbound RPZ      : ctrl = passthru;     block = NXDOMAIN cho domain ngoai whitelist.
#   Squid            : luon chay; chi "can" o block vi ctrl cho ket noi truc tiep.
# ============================================================================
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a

mode="${1:-}"
[[ "$mode" == ctrl || "$mode" == block ]] || die "Dung: set-mode.sh ctrl|block"

# --------------------------------------------------------------------------
# 1) iptables FORWARD
# --------------------------------------------------------------------------
iptables -F FORWARD
iptables -P FORWARD ACCEPT   # dat tam ACCEPT trong luc dung rule, cuoi cung se set dung policy

# luon cho luu luong da thiet lap va ICMP (de do RTT, sanity)
iptables -A FORWARD -m conntrack --ctstate ESTABLISHED,RELATED -j ACCEPT
iptables -A FORWARD -p icmp -j ACCEPT

if [[ "$mode" == block ]]; then
  log "[iptables] che do BLOCK - egress filtering, default-deny"

  # (a) Chan DNS gui thang: Victim CHI duoc hoi resolver noi bo (tren Gateway, chain INPUT),
  #     moi UDP/TCP 53 va 853 (DoT) di qua FORWARD ra ngoai deu bi chan.
  iptables -A FORWARD -i "$GW_IF_INT" -p udp --dport 53  -j DROP
  iptables -A FORWARD -i "$GW_IF_INT" -p tcp --dport 53  -j DROP
  iptables -A FORWARD -i "$GW_IF_INT" -p tcp --dport 853 -j DROP

  # (b) Chan HTTP/HTTPS truc tiep: Victim phai di qua Squid (INPUT:3128).
  iptables -A FORWARD -i "$GW_IF_INT" -p tcp --dport 80  -j DROP
  iptables -A FORWARD -i "$GW_IF_INT" -p tcp --dport 443 -j DROP

  # (c) FTP egress: default-deny cong 21 + dai Passive; chi whitelist IP dich moi qua.
  if [[ -n "${WHITELIST_FTP_IPS:-}" ]]; then
    IFS=',' read -ra ips <<< "$WHITELIST_FTP_IPS"
    for ip in "${ips[@]}"; do
      ip="$(echo "$ip" | xargs)"; [[ -z "$ip" ]] && continue
      iptables -A FORWARD -i "$GW_IF_INT" -o "$GW_IF_EXT" -d "$ip" -p tcp --dport "$FTP_PORT" -j ACCEPT
      iptables -A FORWARD -i "$GW_IF_INT" -o "$GW_IF_EXT" -d "$ip" -p tcp --dport "${FTP_PASV_MIN}:${FTP_PASV_MAX}" -j ACCEPT
      log "[iptables] whitelist FTP -> $ip"
    done
  fi
  iptables -A FORWARD -i "$GW_IF_INT" -p tcp --dport "$FTP_PORT" -j DROP
  iptables -A FORWARD -i "$GW_IF_INT" -p tcp --dport "${FTP_PASV_MIN}:${FTP_PASV_MAX}" -j DROP

  # (d) Con lai: log (gioi han toc do) roi drop theo policy
  iptables -A FORWARD -i "$GW_IF_INT" -o "$GW_IF_EXT" -m limit --limit 20/sec --limit-burst 50 \
    -j LOG --log-prefix "ipt-egress-deny "
  iptables -P FORWARD DROP
else
  log "[iptables] che do CTRL - cho qua het (khong ngan chan)"
  iptables -A FORWARD -i "$GW_IF_INT" -o "$GW_IF_EXT" -j ACCEPT
  iptables -A FORWARD -i "$GW_IF_EXT" -o "$GW_IF_INT" -j ACCEPT
  iptables -P FORWARD ACCEPT
fi

# Luu de khoi phuc sau reboot (neu co iptables-persistent)
if command -v netfilter-persistent >/dev/null 2>&1; then
  netfilter-persistent save >/dev/null 2>&1 || true
fi

# --------------------------------------------------------------------------
# 2) Unbound RPZ
# --------------------------------------------------------------------------
if [[ "$mode" == block ]]; then
  log "[unbound] RPZ BAT - NXDOMAIN cho ${TUNNEL_ZONE} va domain ngoai whitelist"
  cat > /etc/unbound/rpz.tunnel.zone <<EOF
; RPZ che do BLOCK - sinh boi set-mode.sh, KHONG sua tay.
\$TTL 60
@ IN SOA localhost. root.localhost. ( $(date +%Y%m%d%H) 3600 600 86400 60 )
@ IN NS localhost.
; Chan toan bo zone tunneling va moi nhan con -> NXDOMAIN
${TUNNEL_ZONE}      CNAME .
*.${TUNNEL_ZONE}    CNAME .
EOF
else
  log "[unbound] RPZ TAT - passthru (ctrl)"
  cat > /etc/unbound/rpz.tunnel.zone <<EOF
; RPZ che do CTRL - passthru (khong chan gi). Sinh boi set-mode.sh.
\$TTL 60
@ IN SOA localhost. root.localhost. ( $(date +%Y%m%d%H) 3600 600 86400 60 )
@ IN NS localhost.
EOF
fi
if command -v unbound-control >/dev/null 2>&1; then
  unbound-control reload >/dev/null 2>&1 || systemctl reload unbound 2>/dev/null || systemctl restart unbound || true
else
  systemctl restart unbound 2>/dev/null || true
fi

echo "$mode" > /run/exfil-lab-mode 2>/dev/null || true
log "Che do hien tai: $mode"
