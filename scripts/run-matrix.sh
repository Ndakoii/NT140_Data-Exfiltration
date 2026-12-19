#!/usr/bin/env bash
# ============================================================================
# run-matrix.sh - Chay 12 cau hinh thuc nghiem tu GATEWAY (Kali).
#   3 kenh (http|dns|ftp) x 2 bien the (baseline|evasion) x 2 cau hinh (ctrl|block)
#   Mac dinh lap moi cau hinh 1 lan (doi --runs de lap nhieu).
#
#   sudo bash scripts/run-matrix.sh                 # ca 12 cau hinh, 1 lan
#   sudo bash scripts/run-matrix.sh --runs 5        # moi cau hinh 5 lan
#   sudo bash scripts/run-matrix.sh --only dns      # chi kenh dns
#   sudo bash scripts/run-matrix.sh --duration 90   # thoi luong capture moi lan (giay)
#   sudo bash scripts/run-matrix.sh --benign        # chay them traffic nen hop le (do false positive)
#
# Voi moi cau hinh: dat che do (set-mode) -> bat capture timed -> (tuy chon) bat
# traffic nen hop le -> kich hoat kich ban tren Victim. Neu dat SSH khoa
# (VICTIM_SSH=user@10.10.10.10) thi tu chay tu xa; neu khong, script DUNG lai va
# in lenh de chay tay tren Victim.
# Pcap dat ten theo quy uoc: <kenh>_<bien_the>_<cau_hinh>_<lan>.pcap
# ============================================================================
source "$(dirname "$0")/../lab/common.sh"
require_root
set -a; load_env; set +a

RUNS=1; DURATION="${CAPTURE_DURATION:-60}"; ONLY=""; BENIGN=0
VICTIM_SSH="${VICTIM_SSH:-}"   # vd: labuser@10.10.10.10 (dung khoa, khong mat khau)
while [[ $# -gt 0 ]]; do
  case "$1" in
    --runs) RUNS="$2"; shift 2;;
    --duration) DURATION="$2"; shift 2;;
    --only) ONLY="$2"; shift 2;;
    --benign) BENIGN=1; shift;;
    *) die "Tham so la: --runs N | --duration GIAY | --only http|dns|ftp | --benign";;
  esac
done

channels=(http dns ftp); [[ -n "$ONLY" ]] && channels=("$ONLY")
variants=(baseline evasion)
configs=(ctrl block)

trigger_victim() {   # kenh bien_the
  local ch="$1" var="$2"
  if [[ -n "$VICTIM_SSH" ]]; then
    log "[victim] ssh $VICTIM_SSH -> run_scenario.sh $ch $var"
    ssh -o BatchMode=yes -o ConnectTimeout=5 "$VICTIM_SSH" \
      "cd '$REPO_ROOT' 2>/dev/null; bash exfil/run_scenario.sh $ch $var" || \
      warn "ssh that bai - chay tay tren Victim: bash exfil/run_scenario.sh $ch $var"
  else
    echo
    echo ">>> TREN VICTIM, chay ngay (trong $DURATION giay):"
    echo ">>>   bash exfil/run_scenario.sh $ch $var"
    read -rp ">>> Enter sau khi da chay xong tren Victim... " _
  fi
}

start_benign() {   # duration - bat traffic nen hop le chay NEN tren Victim (do false positive)
  [[ "$BENIGN" == 1 ]] || return 0
  local dur="$1"
  if [[ -n "$VICTIM_SSH" ]]; then
    log "[benign] ssh $VICTIM_SSH -> benign_traffic.py (nen, ${dur}s)"
    ssh -o BatchMode=yes -o ConnectTimeout=5 "$VICTIM_SSH" \
      "cd '$REPO_ROOT' 2>/dev/null; nohup python3 exfil/common/benign_traffic.py --channel all --duration $dur >/dev/null 2>&1 &" || \
      warn "khong bat duoc benign qua ssh"
  else
    echo ">>> (TUY CHON) Mo cua so KHAC tren Victim, chay NEN cung luc:"
    echo ">>>   python3 exfil/common/benign_traffic.py --channel all --duration $dur"
  fi
}

total=0
for ch in "${channels[@]}"; do
  for var in "${variants[@]}"; do
    for cfg in "${configs[@]}"; do
      for ((r=1; r<=RUNS; r++)); do
        run=$(printf "%02d" "$r")
        log "===== $ch / $var / $cfg / lan $run ====="
        bash "$REPO_ROOT/lab/gateway/set-mode.sh" "$cfg"
        # Bat capture timed trong nen roi kich hoat Victim.
        bash "$REPO_ROOT/lab/gateway/capture.sh" timed "$ch" "$var" "$cfg" "$run" "$DURATION" &
        cap_pid=$!
        sleep 2
        start_benign "$DURATION"
        trigger_victim "$ch" "$var"
        wait "$cap_pid" 2>/dev/null || true
        total=$((total+1))
      done
    done
  done
done

log "Xong $total luot. Pcap o $CAPTURE_DIR"
log "Tinh chi so:  python3 analysis/scripts/compute_metrics.py $CAPTURE_DIR/*.pcap --csv analysis/metrics/all.csv"
