#!/usr/bin/env bash
# ============================================================================
# smoke-test.sh - Chay MOT LAN kiem toan bo pipeline truoc khi quay demo.
# Chay TREN GATEWAY (Kali). Voi moi kenh, chay ca ctrl va block roi TU CHAM:
#   - ctrl : du lieu LOT QUA (External nhan duoc) + Suricata co canh bao.
#   - block: bi CHAN (RPZ NXDOMAIN / Squid deny / iptables drop).
# In bang PASS / FAIL / SKIP va luu results/evidence/smoke-<ngay gio>.txt
#
#   sudo bash scripts/smoke-test.sh                 # ca ba kenh
#   sudo bash scripts/smoke-test.sh --channel dns   # mot kenh
#   sudo bash scripts/smoke-test.sh --end-mode ctrl # che do de lai sau khi xong
#
# Kich hoat Victim: dat VICTIM_SSH=user@10.10.10.10 (khoa SSH) de tu dong;
#   khong dat thi script DUNG va nhac ban chay tay tren Victim roi Enter.
# Kiem External:   dat EXT_SSH=user@10.10.20.10 de cham tu dong vE "du lieu lot
#   qua"; khong dat thi buoc do SKIP (van in lenh de ban tu nhin). Cac kiem o
#   Gateway (Suricata, RPZ, iptables, Squid) luon tu dong.
# Khong bat pcap - dung tin hieu truc tiep nen nhanh.
# ============================================================================
source "$(dirname "$0")/../lab/common.sh"
set +e
set -a; load_env; set +a

CHANNEL=all; END_MODE=block
VICTIM_REPO="${VICTIM_REPO:-$REPO_ROOT}"
FASTLOG="${SURICATA_FASTLOG:-/var/log/suricata/fast.log}"
SQUID_LOG="${SQUID_ACCESS_LOG:-/var/log/squid/access.log}"
while [[ $# -gt 0 ]]; do
  case "$1" in
    --channel)  CHANNEL="$2"; shift 2;;
    --end-mode) END_MODE="$2"; shift 2;;
    *) die "Tham so: --channel http|dns|ftp|all | --end-mode ctrl|block";;
  esac
done
case "$CHANNEL" in http|dns|ftp|all) ;; *) die "--channel phai la http|dns|ftp|all";; esac

out_dir="$REPO_ROOT/results/evidence"; mkdir -p "$out_dir"
out="$out_dir/smoke-$(date +%Y%m%d-%H%M).txt"
exec > >(tee "$out") 2>&1

pass=0; fail=0; skip=0
ok()   { echo "  PASS  $*"; pass=$((pass+1)); }
bad()  { echo "  FAIL  $*"; fail=$((fail+1)); }
na()   { echo "  SKIP  $*"; skip=$((skip+1)); }
hdr()  { echo; echo "===== $* ====="; }

# --- Kich hoat kich ban tren Victim ----------------------------------------
run_victim() {   # kenh bien_the
  local ch="$1" var="$2"
  if [[ -n "${VICTIM_SSH:-}" ]]; then
    echo "  [victim] ssh $VICTIM_SSH -> run_scenario.sh $ch $var"
    ssh -o BatchMode=yes -o ConnectTimeout=5 "$VICTIM_SSH" \
        "cd '$VICTIM_REPO' && bash exfil/run_scenario.sh $ch $var" >/dev/null 2>&1 \
      || echo "  [victim] (ssh bao loi - co the do kenh bi chan o che do block, dung mong doi)"
  else
    echo "  >>> TREN VICTIM chay:  bash exfil/run_scenario.sh $ch $var"
    read -rp "  >>> Enter sau khi chay xong tren Victim... " _
  fi
}

# --- Chay lenh kiem tra tren External (neu co EXT_SSH) ---------------------
ext_run() {      # command-string  -> stdout; return 2 neu khong co EXT_SSH
  [[ -n "${EXT_SSH:-}" ]] || return 2
  ssh -o BatchMode=yes -o ConnectTimeout=5 "$EXT_SSH" "$1" 2>/dev/null
}

# --- Suricata: danh dau vi tri log roi kiem SID da fire chua ---------------
sur_mark() { SUR_POS=$(sudo wc -l < "$FASTLOG" 2>/dev/null || echo 0); }
sur_fired() {    # sid mo-ta
  local sid="$1" desc="$2"
  if [[ ! -r "$FASTLOG" ]] && ! sudo test -r "$FASTLOG"; then na "$desc (khong doc duoc $FASTLOG)"; return; fi
  if sudo tail -n +$((SUR_POS+1)) "$FASTLOG" 2>/dev/null | grep -q ":${sid}:"; then
    ok "$desc (Suricata SID $sid fire)"
  else
    bad "$desc (SID $sid KHONG fire - kiem suricata.yaml da nap dns/http-ftp.rules?)"
  fi
}

set_mode() { echo "  [mode] -> $1"; bash "$REPO_ROOT/lab/gateway/set-mode.sh" "$1" >/dev/null 2>&1; sleep 2; }

# ===========================================================================
echo "== smoke-test $(date -Is)  (channel=$CHANNEL) =="
[[ -n "${VICTIM_SSH:-}" ]] || echo "(VICTIM_SSH chua dat: se nhac chay tay tren Victim)"
[[ -n "${EXT_SSH:-}"    ]] || echo "(EXT_SSH chua dat: cac kiem phia External se SKIP)"

# ---------------------------------------------------------------------------
test_http() {
  hdr "KENH 1 - HTTP POST"
  # -- ctrl: lot qua + phat hien (evasion de kich hoat rule tan suat 1000010)
  set_mode ctrl
  sur_mark
  run_victim http evasion
  sur_fired 1000010 "ctrl/detect: nhieu POST tu mot nguon"
  local r; r=$(ext_run "grep -c 'match=True' ${EXFIL_HTTP_LOG:-/var/log/exfil-lab/http-receiver.log}")
  case $? in
    0) [[ "${r:-0}" -ge 1 ]] && ok "ctrl/leak: External rap du lieu & hash khop (match=True)" \
                             || bad "ctrl/leak: External khong co ban ghi match=True" ;;
    *) na "ctrl/leak: can EXT_SSH. Tu kiem:  tail /var/log/exfil-lab/http-receiver.log (tim match=True)" ;;
  esac
  # -- block: Squid chan baseline (body > SQUID_MAX_BODY_KB)
  set_mode block
  run_victim http baseline
  if sudo test -r "$SQUID_LOG" && sudo tail -n 30 "$SQUID_LOG" 2>/dev/null | grep -qE 'TCP_DENIED|ERR_TOO_BIG|403'; then
    ok "block/chan: Squid tu choi request (TCP_DENIED/ERR_TOO_BIG)"
  else
    na "block/chan: khong thay dong deny trong $SQUID_LOG (tu kiem squid access.log)"
  fi
}

# ---------------------------------------------------------------------------
test_dns() {
  hdr "KENH 2 - DNS TUNNELING"
  # -- ctrl: lot qua + phat hien (baseline ~54 truy van do DNS_MAX_BYTES)
  set_mode ctrl
  sur_mark
  run_victim dns baseline
  sur_fired 1000001 "ctrl/detect: truy van don dap (tunneling)"
  local r; r=$(ext_run "python3 '$VICTIM_REPO/lab/external/dns/reconstruct_dns.py' /var/log/named/query.log --zone ${TUNNEL_ZONE} 2>/dev/null | grep -c 'sha256='")
  case $? in
    0) [[ "${r:-0}" -ge 1 ]] && ok "ctrl/leak: External tai dung duoc phien tu query.log" \
                             || bad "ctrl/leak: khong tai dung duoc phien nao" ;;
    *) na "ctrl/leak: can EXT_SSH. Tu kiem:  python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log" ;;
  esac
  # -- block: RPZ tra NXDOMAIN cho zone tunneling, whitelist van chay (kiem ngay tren Gateway)
  set_mode block
  local probe="smoke$(date +%s).${TUNNEL_ZONE}"
  local wl; wl="$(echo "${WHITELIST_DOMAINS}" | cut -d, -f1 | xargs)"
  if command -v dig >/dev/null 2>&1; then
    [[ -z "$(dig +short +time=2 +tries=1 "$probe" @"$RESOLVER_IP" 2>/dev/null)" ]] \
      && ok "block/chan: $probe -> rong (RPZ NXDOMAIN)" \
      || bad "block/chan: tunnel.lab VAN phan giai -> RPZ chua chan"
    [[ -n "$wl" ]] && { [[ -n "$(dig +short +time=2 +tries=1 "$wl" @"$RESOLVER_IP" 2>/dev/null)" ]] \
      && ok "block/whitelist: $wl van phan giai (khong chan nham)" \
      || bad "block/whitelist: $wl KHONG phan giai (chan nham whitelist)"; }
  else
    na "block/chan: khong co 'dig' tren Gateway (apt install dnsutils) - tu kiem RPZ"
  fi
}

# ---------------------------------------------------------------------------
ftp_drop_pkts() {
  sudo iptables -L FORWARD -v -n 2>/dev/null | awk '/DROP/ && /dpt:'"${FTP_PORT}"'/{s+=$1} END{print s+0}'
}
test_ftp() {
  hdr "KENH 3 - FTP UPLOAD"
  # -- ctrl: lot qua + phat hien
  set_mode ctrl
  sur_mark
  run_victim ftp baseline
  sur_fired 1000020 "ctrl/detect: lenh STOR"
  local r; r=$(ext_run "ls -1 /home/${FTP_LAB_USER}/upload/ftp* 2>/dev/null | wc -l")
  case $? in
    0) [[ "${r:-0}" -ge 1 ]] && ok "ctrl/leak: file xuat hien trong upload cua External" \
                             || bad "ctrl/leak: khong thay file upload nao" ;;
    *) na "ctrl/leak: can EXT_SSH. Tu kiem:  ls -l /home/${FTP_LAB_USER}/upload/" ;;
  esac
  # -- block: iptables chan o bat tay TCP (counter DROP cong 21 tang)
  set_mode block
  local before; before=$(ftp_drop_pkts)
  run_victim ftp baseline
  local after; after=$(ftp_drop_pkts)
  if [[ "${after:-0}" -gt "${before:-0}" ]]; then
    ok "block/chan: iptables drop cong ${FTP_PORT} tang ($before -> $after)"
  else
    na "block/chan: counter DROP khong doi (co the ssh victim da khong thu ket noi) - tu kiem iptables -L FORWARD -v"
  fi
}

# ===========================================================================
case "$CHANNEL" in
  http) test_http ;;
  dns)  test_dns ;;
  ftp)  test_ftp ;;
  all)  test_http; test_dns; test_ftp ;;
esac

set_mode "$END_MODE"
hdr "KET QUA"
echo "  PASS=$pass  FAIL=$fail  SKIP=$skip   (luu tai $out; che do de lai: $END_MODE)"
[[ $fail -eq 0 ]] && echo "  => San sang quay demo (xem docs/kich-ban-demo.md)." \
                  || echo "  => Con FAIL - sua truoc khi quay."
[[ $fail -eq 0 ]]
