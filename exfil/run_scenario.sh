#!/usr/bin/env bash
# ============================================================================
# run_scenario.sh - Chay MOT kich ban exfil tren Victim.
#   bash exfil/run_scenario.sh <kenh> <bien_the>
#     kenh     : http | dns | ftp
#     bien_the : baseline | evasion
#
# Vi du:
#   bash exfil/run_scenario.sh http baseline
#   bash exfil/run_scenario.sh dns evasion
#
# Script tu sinh du lieu gia (exfil/data/payload.bin) neu chua co.
# Che do ngan chan (ctrl/block) do GATEWAY quyet dinh:
#   sudo bash lab/gateway/set-mode.sh ctrl|block   (chay tren Kali)
# Bat/tat capture tren Gateway bang lab/gateway/capture.sh (dat ten pcap theo quy uoc).
# ============================================================================
set -euo pipefail
HERE="$(cd "$(dirname "$0")" && pwd)"

channel="${1:-}"
variant="${2:-}"
case "$channel" in http|dns|ftp) ;; *) echo "Dung: run_scenario.sh http|dns|ftp baseline|evasion"; exit 1;; esac
case "$variant" in baseline|evasion) ;; *) echo "Dung: run_scenario.sh http|dns|ftp baseline|evasion"; exit 1;; esac

# Sinh du lieu gia neu chua co.
if [[ ! -f "$HERE/data/payload.bin" ]]; then
  echo "[scenario] chua co payload - sinh du lieu gia..."
  ( cd "$HERE/common" && python3 datagen.py )
fi

echo "[scenario] kenh=$channel bien_the=$variant"
case "$channel" in
  http) python3 "$HERE/http/run_http_exfil.py" "$variant" ;;
  dns)  python3 "$HERE/dns/run_dns_exfil.py"   "$variant" ;;
  ftp)  python3 "$HERE/ftp/run_ftp_exfil.py"   "$variant" ;;
esac
echo "[scenario] xong."
