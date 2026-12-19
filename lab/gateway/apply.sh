#!/usr/bin/env bash
# ============================================================================
# VM2 Gateway - ap dung cau hinh tu repo (chay lai duoc nhieu lan, idempotent).
# Dung sau moi lan `git pull`.   sudo bash lab/gateway/apply.sh
#
# Thu tu: mang (systemd-networkd) -> Unbound -> Squid -> Suricata/Zeek -> che do.
# Che do mac dinh sau apply = block (bat ngan chan). Doi che do: lab/gateway/set-mode.sh
# ============================================================================
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a
HERE="$(cd "$(dirname "$0")" && pwd)"

# --- 1. Mang: hai interface tinh qua systemd-networkd ----------------------
log "[net] cau hinh hai interface qua systemd-networkd"
render "$HERE/net/10-int.network.tmpl" /etc/systemd/network/10-int.network
render "$HERE/net/20-ext.network.tmpl" /etc/systemd/network/20-ext.network
# Tren Kali, NetworkManager co the gianh interface -> danh dau unmanaged.
if command -v nmcli >/dev/null 2>&1; then
  install -D -m 0644 /dev/stdin /etc/NetworkManager/conf.d/90-exfil-lab.conf <<EOF
[keyfile]
unmanaged-devices=interface-name:${GW_IF_INT};interface-name:${GW_IF_EXT}
EOF
  systemctl reload NetworkManager 2>/dev/null || true
fi
systemctl enable systemd-networkd >/dev/null 2>&1 || true
systemctl restart systemd-networkd
log "[net] INT ${GW_INT_IP} tren ${GW_IF_INT}, EXT ${GW_EXT_IP} tren ${GW_IF_EXT}"

# --- 2. Unbound: resolver noi bo bat buoc ----------------------------------
log "[unbound] resolver noi bo (rate-limit + RPZ)"
render "$HERE/unbound/unbound-lab.conf.tmpl" /etc/unbound/unbound.conf.d/exfil-lab.conf
install -D -m 0644 "$HERE/unbound/rpz.conf" /etc/unbound/unbound.conf.d/rpz.conf
# Zone RPZ ban dau = che do block (set-mode.sh se ghi de khi doi che do)
install -D -m 0644 "$HERE/unbound/rpz.tunnel.zone" /etc/unbound/rpz.tunnel.zone
unbound-checkconf >/dev/null && enable_now unbound || warn "unbound-checkconf that bai"

# --- 3. Squid: HTTP forward proxy ------------------------------------------
log "[squid] forward proxy (gioi han body ${SQUID_MAX_BODY_KB}KB + whitelist domain)"
# Sinh file whitelist domain cho Squid (moi dong mot domain)
printf '%s\n' "${WHITELIST_DOMAINS//,/$'\n'}" > /etc/squid/whitelist-domains.acl
render "$HERE/squid/squid-lab.conf.tmpl" /etc/squid/conf.d/exfil-lab.conf
( squid -k parse >/dev/null 2>&1 && enable_now squid ) || warn "squid -k parse that bai"

# --- 4. Zeek: log conn/dns/http/ftp ----------------------------------------
log "[zeek] log co cau truc"
ZEEK_SITE="$ZEEK_HOME/share/zeek/site"
if [[ -d "$ZEEK_SITE" ]]; then
  install -D -m 0644 "$HERE/zeek/local.zeek" "$ZEEK_SITE/local.zeek"
  if [[ -x "$ZEEK_HOME/bin/zeekctl" ]]; then
    "$ZEEK_HOME/bin/zeekctl" deploy || warn "zeekctl deploy that bai - kiem tra node.cfg"
  fi
else
  warn "khong thay $ZEEK_SITE - bo qua Zeek (cai thu cong neu can)."
fi

# --- 5. Suricata: NIDS theo luat -------------------------------------------
# Luat tach theo kenh de hai nguoi lam doc lap: dns.rules (Minh Khoi), http-ftp.rules (Anh Khoi).
log "[suricata] luat phat hien cho lab (dns.rules + http-ftp.rules)"
install -D -m 0644 "$HERE/suricata/dns.rules"      /etc/suricata/rules/dns.rules
install -D -m 0644 "$HERE/suricata/http-ftp.rules" /etc/suricata/rules/http-ftp.rules

# Tu dong them luat vao muc rule-files cua suricata.yaml (idempotent). Truoc day
# chi canh bao -> de quen sua tay la Suricata KHONG nap luat, nhanh phat hien im lang.
SURI_YAML=/etc/suricata/suricata.yaml
if [[ -f "$SURI_YAML" ]]; then
  # Sao luu mot lan truoc khi sua (khoi phuc duoc neu can).
  [[ -f "${SURI_YAML}.exfil-lab.bak" ]] || cp -a "$SURI_YAML" "${SURI_YAML}.exfil-lab.bak"
  # Dam bao co muc 'rule-files:' (mac dinh suricata.yaml da co; tao neu thieu).
  grep -qE "^rule-files:" "$SURI_YAML" || printf '\nrule-files:\n' >> "$SURI_YAML"
  for rf in dns.rules http-ftp.rules; do
    if grep -qE "^[[:space:]]*-[[:space:]]+$rf[[:space:]]*$" "$SURI_YAML"; then
      log "[suricata] '$rf' da co trong rule-files"
    else
      sed -i "/^rule-files:/a\\  - $rf" "$SURI_YAML"   # chen ngay sau dong rule-files:
      log "[suricata] da them '$rf' vao rule-files cua suricata.yaml"
    fi
  done
else
  warn "khong thay $SURI_YAML - bo qua cau hinh Suricata (cai thu cong neu can)."
fi
suricata -T -c "$SURI_YAML" >/dev/null 2>&1 || warn "suricata -T canh bao - kiem tra cau hinh"
systemctl enable suricata >/dev/null 2>&1 || true

# --- 6. Che do ngan chan mac dinh: block -----------------------------------
bash "$HERE/set-mode.sh" "${ENFORCE_MODE:-block}"

log "apply xong. Doi che do thi nghiem: sudo bash lab/gateway/set-mode.sh ctrl|block"
