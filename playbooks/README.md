# playbooks/ — Quy trình chạy từng kênh

Mỗi playbook là các bước chạy một kênh exfiltration: kịch bản, điểm bắt gói,
biện pháp ngăn chặn/phát hiện và cách kiểm chứng. Dùng chung khung 6 bước của
báo cáo (PHẦN 4) và quy trình 5 bước (PHẦN 5).

| Playbook | Kênh | Biện pháp chính |
|---|---|---|
| [http.md](http.md) | HTTP POST | Squid (giới hạn body + whitelist) · Suricata/Zeek |
| [dns.md](dns.md) | DNS Tunneling | Unbound + RPZ · iptables · Suricata/Zeek |
| [ftp.md](ftp.md) | FTP Upload | iptables egress (whitelist IP) · Zeek/Suricata |

## Ma trận 12 cấu hình
3 kênh × 2 biến thể (**baseline / evasion**) × 2 cấu hình (**ctrl / block**) = 12,
mỗi cấu hình lặp ~5 lần. Chuyển cấu hình trên Gateway:
```bash
sudo bash lab/gateway/set-mode.sh ctrl     # chưa chặn (đo đường cơ sở)
sudo bash lab/gateway/set-mode.sh block    # bật biện pháp ngăn chặn
```
Chạy tự động cả ma trận: `sudo bash scripts/run-matrix.sh --runs 5` (xem `scripts/`).

## Quy trình 5 bước mỗi lần chạy
1. **Trước:** bật tcpdump trên Gateway (`lab/gateway/capture.sh`), bật dịch vụ External.
2. **Trong:** chạy `exfil/run_scenario.sh <kênh> <biến thể>` trên Victim (+ lưu lượng hợp lệ).
3. **Sau:** dừng bắt gói, đối chiếu hash/số byte/số bản ghi nhận ở External.
4. **Offline:** `analysis/scripts/compute_metrics.py` trên từng pcap; Zeek/Suricata.
5. **block:** bật proxy/resolver/iptables, chạy lại, đo dữ liệu lọt qua và false positive.
