#!/usr/bin/env bash
# ============================================================================
# capture.sh - Bat goi tren Gateway (diem giam sat tap trung) cho mot kich ban.
# Chay TREN GATEWAY (Kali). Bat tren ca hai interface qua `-i any`.
#
# Quy uoc ten file (bao cao PHAN 5):  <kenh>_<bien_the>_<cau_hinh>_<lan>.pcap
#   vi du:  dns_evasion_block_03.pcap
#
# Dung:
#   sudo bash lab/gateway/capture.sh start dns evasion block 03
#   ...chay kich ban exfil tren Victim...
#   sudo bash lab/gateway/capture.sh stop
# Hoac bat theo thoi luong co dinh:
#   sudo bash lab/gateway/capture.sh timed ftp baseline ctrl 01 60
# ============================================================================
source "$(dirname "$0")/../common.sh"
require_root
set -a; load_env; set +a

PIDFILE=/run/exfil-lab-capture.pid
mkdir -p "$CAPTURE_DIR"

pcap_name() {   # kenh bien_the cau_hinh lan
  echo "${CAPTURE_DIR}/${1}_${2}_${3}_${4}.pcap"
}

cmd="${1:-}"
case "$cmd" in
  start)
    [[ $# -ge 5 ]] || die "Dung: capture.sh start <kenh> <bien_the> <cau_hinh> <lan>"
    out="$(pcap_name "$2" "$3" "$4" "$5")"
    [[ -f "$PIDFILE" ]] && die "Dang co phien capture (xoa $PIDFILE neu chac chan khong)."
    tcpdump -i any -s "$CAPTURE_SNAPLEN" -w "$out" -U \
      'host '"$VICTIM_IP"' or host '"$EXT_IP" >/dev/null 2>&1 &
    echo $! > "$PIDFILE"
    log "capture bat dau -> $out (pid $(cat "$PIDFILE"))"
    ;;
  stop)
    [[ -f "$PIDFILE" ]] || die "Khong co phien capture nao."
    kill "$(cat "$PIDFILE")" 2>/dev/null || true
    sleep 1; rm -f "$PIDFILE"
    log "capture da dung."
    ;;
  timed)
    [[ $# -ge 6 ]] || die "Dung: capture.sh timed <kenh> <bien_the> <cau_hinh> <lan> <giay>"
    out="$(pcap_name "$2" "$3" "$4" "$5")"
    log "capture $out trong $6 giay..."
    timeout "$6" tcpdump -i any -s "$CAPTURE_SNAPLEN" -w "$out" \
      'host '"$VICTIM_IP"' or host '"$EXT_IP" >/dev/null 2>&1 || true
    log "xong -> $out"
    ;;
  *)
    die "Dung: capture.sh start|stop|timed ..."
    ;;
esac
