# Kênh 1 — HTTP POST

| Mục | Nội dung |
|---|---|
| Trường khai thác | HTTP request body (POST) · header & cookie tuỳ biến |
| Nguyên nhân chủ đạo | Giao thức không thể chặn hoàn toàn (web gần như luôn được phép) |
| Ngăn chặn | **Squid** — ép qua proxy, giới hạn body ≤ 64 KB, whitelist domain |
| Phát hiện | **Suricata/Zeek** — tần suất POST/endpoint, kích thước header/cookie |
| MITRE | T1071 — giấu trong giao thức ứng dụng phổ biến |

## Cơ chế
- **baseline:** gửi nguyên file trong một POST tới `http://EXT:8080/upload`.
- **evasion:** chia nhỏ (<64 KB), nhiều POST giả `analytics beacon`, kèm jitter.

Client tự thử kết nối trực tiếp trước; ở chế độ **block** iptables chặn cổng 80
trực tiếp nên client rẽ qua **Squid** (`GW_INT_IP:3128`) — nơi body quá ngưỡng bị
từ chối ngay.

## Chạy
```bash
# Gateway: chọn chế độ + bắt gói
sudo bash lab/gateway/set-mode.sh block
sudo bash lab/gateway/capture.sh timed http evasion block 01 60

# Victim (trong lúc capture):
bash exfil/run_scenario.sh http evasion
```

## Kiểm chứng
- **Dữ liệu lọt qua:** receiver ráp theo phiên và in SHA-256 →
  `cat /var/lib/exfil-lab/http/<session>.bin.sha256`, so với `exfil/data/manifest.sha256`.
- **baseline + block:** POST đầu đã vượt 64 KB → Squid chặn ngay (gần như 0 byte lọt).
- **evasion + block:** né giới hạn kích thước, rò rỉ dần nhưng để lại dấu vết **tần suất**
  → Suricata SID `1000010` cảnh báo.
- **Log:** `zeek http.log`, `/var/log/exfil-lab/http-receiver.log`.

## Hạn chế
HTTPS không giải mã: Squid chỉ áp whitelist domain, không đọc được body. Ngưỡng
tần suất phải đủ cao để tránh chặn nhầm → chỉ tăng chi phí tấn công, cần phối hợp hai lớp.
