# Kênh 3 — FTP Upload

| Mục | Nội dung |
|---|---|
| Trường khai thác | Nội dung file truyền qua lệnh STOR · kênh dữ liệu Passive |
| Nguyên nhân chủ đạo | Thiếu giám sát log dù kênh dễ quan sát |
| Ngăn chặn | **iptables egress** — default-deny cổng 21 + dải Passive, whitelist IP đích |
| Phát hiện | **Zeek/Suricata** — khối lượng STOR tích luỹ theo nguồn |
| MITRE | T1048 — truyền qua giao thức thay thế (lạm dụng đúng chức năng) |

## Cơ chế
FTP dùng hai kênh TCP: điều khiển cổng 21 (lệnh cleartext) và dữ liệu Passive.
Mẫu lệnh–phản hồi rất đặc trưng: `USER/PASS → PASV → STOR file → 226 OK`.
- **baseline:** một phiên Passive, nguyên file bằng STOR.
- **evasion:** chia file nhiều phần, mỗi phần một phiên, xen `LIST`/`NOOP` vô hại.

## Chạy
```bash
# Gateway
sudo bash lab/gateway/set-mode.sh block
sudo bash lab/gateway/capture.sh timed ftp baseline block 01 60

# Victim
bash exfil/run_scenario.sh ftp baseline
```

## Kiểm chứng
- **Dữ liệu lọt qua:** trên External `sha256sum /home/<FTP_LAB_USER>/upload/<session>*`,
  so với `exfil/data/manifest.sha256`.
- **block:** External ngoài `WHITELIST_FTP_IPS` → iptables chặn ngay ở **bắt tay TCP**,
  không đến được bước STOR → kỳ vọng **0 byte** lọt ở cả hai biến thể.
- **ctrl:** Zeek `ftp.log` ghi từng STOR; cộng dồn khối lượng theo nguồn bắt được cả
  một phiên lớn lẫn nhiều phiên nhỏ. Suricata SID `1000020` (STOR), `1000021` (nhiều phiên).

## Hạn chế
Chặn tuyệt đối chỉ khả thi khi liệt kê đủ IP đích FTP hợp lệ, nếu không sẽ chặn nhầm.
FTP ở cổng 2121 né luật theo cổng nhưng whitelist đích vẫn chặn. Nếu buộc mở FTP rộng,
quay về giám sát khối lượng tích luỹ (ngưỡng theo từng phiên riêng lẻ sẽ bị evasion né).
