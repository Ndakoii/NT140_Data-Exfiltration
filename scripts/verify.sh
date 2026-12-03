#!/usr/bin/env bash
# ============================================================================
# verify.sh - Kiem thu testbed theo tung may: in PASS/FAIL va luu bang chung.
#   bash scripts/verify.sh victim|gateway|external
#
# Luu output vao results/evidence/<may>-<ngay gio>.txt.
# Quy uoc:
#   - Luong CHO PHEP phai thanh cong.
#   - Luong BI CHAN phai TIMEOUT (iptables drop). Neu ket noi duoc hoac bi RST
#     thi goi tin da toi dich => FAIL.
# Chay o che do BLOCK (sudo bash lab/gateway/set-mode.sh block) de kiem bien phap.
# ============================================================================
source "$(dirname "$0")/../lab/common.sh"
set +e
set -a; load_env; set +a

role="${1:-}"
case "$role" in victim|gateway|external) ;; *) die "Dung: verify.sh victim|gateway|external";; esac

out_dir="$REPO_ROOT/results/evidence"
mkdir -p "$out_dir"
out="$out_dir/${role}-$(date +%Y%m%d-%H%M).txt"
exec > >(tee "$out") 2>&1

pass=0; fail=0
ok()  { echo "PASS  $*"; pass=$((pass+1)); }
bad() { echo "FAIL  $*"; fail=$((fail+1)); }

# tcp_rc HOST PORT -> 0 mo | 124 timeout | khac: bi tu choi/khong toi duoc
tcp_rc() { timeout 3 bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null; echo $?; }
expect_open() {
  local rc; rc=$(tcp_rc "$1" "$2")
  [[ "$rc" == 0 ]] && ok "$3 ($1:$2 mo)" || bad "$3 ($1:$2 ky vong MO, rc=$rc)"
}
expect_blocked() {
  local rc; rc=$(tcp_rc "$1" "$2")
  if   [[ "$rc" == 124 ]]; then ok  "$3 ($1:$2 bi chan, timeout)"
  elif [[ "$rc" == 0   ]]; then bad "$3 ($1:$2 ky vong BI CHAN nhung ket noi duoc)"
  else bad "$3 ($1:$2 ky vong timeout nhung bi tu choi rc=$rc => goi tin da toi dich)"; fi
}
svc() { systemctl is-active --quiet "$1" && ok "dich vu $1 dang chay" || bad "dich vu $1 khong chay"; }

echo "== verify $role $(date -Is) =="
case "$role" in
  gateway)
    [[ "$(sysctl -n net.ipv4.ip_forward)" == 1 ]] && ok "ip_forward = 1" || bad "ip_forward != 1"
    for ifn in "$GW_IF_INT" "$GW_IF_EXT"; do
      ip -br a show "$ifn" 2>/dev/null | grep -q UP && ok "NIC $ifn UP" || bad "NIC $ifn khong UP"
    done
    svc unbound
    command -v squid >/dev/null && svc squid
    expect_open 127.0.0.1 "$SQUID_PORT" "Squid nghe tren ${SQUID_PORT}"
    expect_open 127.0.0.1 53            "Unbound nghe tren 53"
    iptables -S FORWARD 2>/dev/null | grep -q 'DROP' && ok "FORWARD co luat DROP (che do block)" \
      || bad "FORWARD chua co DROP - dang o ctrl? chay: sudo bash lab/gateway/set-mode.sh block" ;;
  victim)
    expect_open    "$RESOLVER_IP" 53            "Victim hoi resolver noi bo"
    expect_open    "$GW_INT_IP"   "$SQUID_PORT" "Victim toi Squid proxy"
    # O che do block: DNS/HTTP/FTP gui thang ra External phai bi chan.
    expect_blocked "$EXT_IP" 53            "DNS gui thang toi External (phai bi chan)"
    expect_blocked "$EXT_IP" 80            "HTTP gui thang toi External (phai di qua Squid)"
    expect_blocked "$EXT_IP" "$FTP_PORT"   "FTP toi External (phai bi chan neu ngoai whitelist)" ;;
  external)
    svc vsftpd
    systemctl is-active --quiet named 2>/dev/null && ok "dich vu named dang chay" || svc bind9
    expect_open 127.0.0.1 "$HTTP_RECEIVER_PORT" "HTTP receiver nghe"
    expect_open 127.0.0.1 "$FTP_PORT"           "FTP server nghe"
    expect_open 127.0.0.1 53                     "Authoritative NS nghe" ;;
esac

echo "== ket qua: PASS=$pass FAIL=$fail  (luu tai $out) =="
[[ $fail -eq 0 ]]
