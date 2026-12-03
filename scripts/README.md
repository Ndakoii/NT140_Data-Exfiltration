# scripts/ — Tiện ích chung

| Script | Chạy trên | Vai trò |
|---|---|---|
| `verify.sh` | từng máy | Kiểm thử PASS/FAIL cấu hình mạng + dịch vụ + ngăn chặn, lưu bằng chứng |
| `run-matrix.sh` | Gateway | Chạy tự động 12 cấu hình thực nghiệm (3 kênh × 2 biến thể × 2 cấu hình) |

## Kiểm thử sau khi cài đặt
```bash
sudo bash lab/gateway/set-mode.sh block     # bật ngăn chặn trước khi kiểm
bash scripts/verify.sh gateway              # trên Kali
bash scripts/verify.sh victim               # trên Ubuntu Victim
bash scripts/verify.sh external             # trên Ubuntu External
```
Kết quả PASS/FAIL in ra màn hình và lưu vào `results/evidence/<máy>-<ngày giờ>.txt`.

## Chạy toàn bộ thực nghiệm
```bash
# tuỳ chọn: cho phép Gateway kích hoạt kịch bản trên Victim qua SSH (dùng khoá)
export VICTIM_SSH=labuser@10.10.10.10

sudo bash scripts/run-matrix.sh --runs 5     # 12 cấu hình × 5 lần = 60 pcap
```
Không đặt `VICTIM_SSH` thì script dừng ở mỗi cấu hình và in lệnh để chạy tay
trên Victim. Pcap đặt tên `<kênh>_<biến thể>_<cấu hình>_<lần>.pcap`, sau đó:
```bash
python3 analysis/scripts/compute_metrics.py /var/log/exfil-lab/pcap/*.pcap \
    --csv analysis/metrics/all.csv
```
