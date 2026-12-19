# Kịch bản quay demo — NT140 Đề tài 06

Kịch bản quay video trình diễn lab. Giả định **lab đã dựng + test OK**. Mỗi cảnh ghi
rõ: máy/terminal nào, lệnh gõ (copy-paste), câu thuyết minh, chỉ vào đâu, kỳ vọng thấy
gì. Mạch kể của mỗi kênh: **ctrl (dữ liệu lọt + phát hiện) → block (bị chặn)**.

> Lệnh tham chiếu: `docs/huong-dan-lam-bai.md`. Phân công: `docs/phan-cong.md`.

---

## 0. Chuẩn bị TRƯỚC KHI bấm ghi (làm một lần)

**Bố trí màn hình** — mở sẵn 4 cửa sổ terminal, phóng to font (≥ 16pt) cho dễ đọc:
| Nhãn | Máy | Dùng để |
|---|---|---|
| **GW-mode** | Gateway (Kali) | đổi chế độ, bắt gói |
| **GW-watch** | Gateway (Kali) | theo dõi cảnh báo Suricata trực tiếp |
| **VICTIM** | Victim | chạy kịch bản exfil |
| **EXT** | External | xem dữ liệu nhận / hash |

**Chạy trước (để video gọn):**
```bash
# VICTIM: sinh dữ liệu giả một lần
python3 exfil/common/datagen.py

# GW-watch: theo dõi cảnh báo lab theo thời gian thực (để nguyên suốt buổi quay)
sudo tail -f /var/log/suricata/fast.log | grep --line-buffered -E 'SID|100000|10000'
```

**Lưu ý DNS:** `lab.env` đã đặt `DNS_MAX_BYTES=2048` nên kênh DNS chỉ gửi ~2 KB
(~54 truy vấn) — demo chạy trong ~1 phút thay vì nhiều giờ nếu gửi full 1 MB. Giữ nguyên.

**Tuỳ chọn — chuẩn bị số liệu cho Cảnh 7:** nếu muốn khoe bảng 12 cấu hình đầy đủ,
chạy ma trận **trước** buổi quay (mất thời gian), rồi trong video chỉ show kết quả:
```bash
sudo bash scripts/run-matrix.sh --runs 5 --benign
python3 analysis/scripts/compute_metrics.py /var/log/exfil-lab/pcap/*.pcap --csv results/tables/all.csv
```

---

## Bố cục video (gợi ý ~10–12 phút)

| Cảnh | Nội dung | Thời lượng |
|---|---|---|
| 1 | Giới thiệu mô hình 3 máy | 45s |
| 2 | Nghiệm thu lab (verify) | 30s |
| 3 | Kênh HTTP POST: ctrl → block (Squid) | 2 phút |
| 4 | Kênh DNS Tunneling: ctrl → block (RPZ) | 2.5 phút |
| 5 | Kênh FTP Upload: ctrl → block (iptables) | 2 phút |
| 6 | False positive (traffic nền) | 1 phút |
| 7 | Tổng hợp số liệu & kết luận | 1.5 phút |

---

## Cảnh 1 — Giới thiệu mô hình (45s)
- **Chỉ vào:** sơ đồ trong `README.md` / `docs/network-plan.md`.
- **Thuyết minh:** "Lab ba máy trong VirtualBox cô lập: Victim nội bộ, Kali Gateway là
  điểm giám sát tập trung, External mô phỏng bên nhận. Mọi gói giữa Victim và External
  buộc qua Gateway — nơi ta bắt gói và áp biện pháp ngăn chặn. Mục tiêu: giả lập ba kênh
  exfil qua giao thức hợp lệ, rồi đánh giá biện pháp chặn và phát hiện."

## Cảnh 2 — Nghiệm thu lab (30s)
- **Terminal GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh block
bash scripts/verify.sh gateway
```
- **Chỉ vào:** các dòng `PASS`.
- **Thuyết minh:** "Trước khi demo, kiểm tra lab khoẻ: forwarding bật, resolver/proxy
  chạy, iptables đang ở chế độ chặn. Tất cả PASS."

---

## Cảnh 3 — HTTP POST (2 phút)

### 3a. CTRL — dữ liệu lọt qua + phát hiện
- **GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh ctrl
sudo bash lab/gateway/capture.sh timed http evasion ctrl 01 60
```
- **VICTIM (chạy ngay khi capture bắt đầu):**
```bash
bash exfil/run_scenario.sh http evasion
```
- **EXT — chứng minh lọt qua:**
```bash
tail -n 3 /var/log/exfil-lab/http-receiver.log
```
- **Chỉ vào:** dòng `ASSEMBLED ... match=True` (hash khớp = dữ liệu tái dựng đúng) và
  cảnh báo `HTTP POST burst` nảy ở GW-watch.
- **Thuyết minh:** "Chế độ chưa chặn: nhiều POST nhỏ giả analytics beacon. External
  ráp lại đúng, hash khớp — dữ liệu đã lọt. Nhưng Suricata vẫn bắt được đặc trưng tần
  suất: một nguồn bắn hàng loạt POST trong thời gian ngắn."

### 3b. BLOCK — Squid chặn
- **GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh block
```
- **VICTIM — thử baseline (nguyên file > 64 KB):**
```bash
bash exfil/run_scenario.sh http baseline
```
- **EXT:**
```bash
sudo tail -n 5 /var/log/squid/access.log
```
- **Chỉ vào:** dòng `TCP_DENIED` / `ERR_TOO_BIG` trong Squid.
- **Thuyết minh:** "Bật chặn: HTTP buộc qua Squid, body vượt 64 KB bị từ chối ngay tại
  proxy — baseline không gửi nổi byte nào. Biến thể evasion chia nhỏ thì né được giới
  hạn kích thước nhưng để lại dấu vết tần suất như vừa thấy. Không có luật vạn năng,
  cần phối hợp hai lớp."

---

## Cảnh 4 — DNS Tunneling (2.5 phút)

### 4a. CTRL — tunneling + entropy lộ
- **GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh ctrl
sudo bash lab/gateway/capture.sh timed dns baseline ctrl 01 60
```
- **VICTIM:**
```bash
bash exfil/run_scenario.sh dns baseline
```
- **Chỉ vào:** dòng `sha256(du lieu da gui ...)` client in ra.
- **EXT — tái dựng & so hash:**
```bash
python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log --zone tunnel.lab
```
- **Chỉ vào:** `sha256` tái dựng **trùng** với hash client in ở Victim → dữ liệu qua DNS
  đã về đích. Cảnh báo `DNS tunneling` / `query name dai` nảy ở GW-watch.
- **Thuyết minh:** "Dữ liệu được mã hoá base32 nhét vào nhãn tên truy vấn, đi hai chặng
  qua resolver nội bộ. External ghép các đoạn, hash khớp. Tên truy vấn dài và entropy
  cao bất thường — đó là tín hiệu phát hiện."

### 4b. BLOCK — RPZ trả NXDOMAIN
- **GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh block
```
- **VICTIM — chứng minh RPZ chặn nhưng domain hợp lệ vẫn chạy:**
```bash
dig +short test123.tunnel.lab @10.10.10.1      # ky vong: rong (NXDOMAIN)
dig +short lab.internal @10.10.10.1            # ky vong: van tra loi
```
- **Chỉ vào:** `tunnel.lab` ra NXDOMAIN, `lab.internal` vẫn có đáp án.
- **Thuyết minh:** "Bật chặn: resolver nội bộ áp RPZ, trả NXDOMAIN cho mọi tên thuộc
  zone tunneling — cắt kênh ngay tại resolver, cả baseline lẫn evasion. Mà domain nghiệp
  vụ trong whitelist vẫn phân giải bình thường. iptables đồng thời chặn DNS gửi thẳng ra
  ngoài để Victim không vòng qua resolver khác."

### 4c. (tuỳ chọn) Bằng chứng entropy offline
- **GW:**
```bash
python3 analysis/entropy_dns.py $ZEEK_HOME/logs/current/dns.log
```
- **Thuyết minh:** "Nguồn bằng chứng thứ hai, độc lập với pcap: tính entropy/độ dài từ
  Zeek log, gom theo nguồn — kết luận trùng khớp."

---

## Cảnh 5 — FTP Upload (2 phút)

### 5a. CTRL — STOR thành công
- **GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh ctrl
sudo bash lab/gateway/capture.sh timed ftp baseline ctrl 01 60
```
- **VICTIM:**
```bash
bash exfil/run_scenario.sh ftp baseline
```
- **EXT — so hash file nhận:**
```bash
sha256sum /home/labftp/upload/ftp*
cat $ZEEK_HOME/logs/current/ftp.log | grep STOR
```
- **Chỉ vào:** hash file khớp + dòng STOR trong Zeek `ftp.log`.
- **Thuyết minh:** "FTP là kênh dễ quan sát nhất: lệnh cleartext, mẫu STOR rõ ràng.
  Chưa chặn thì file lên trọn vẹn, hash khớp."

### 5b. BLOCK — iptables chặn ở bắt tay TCP
- **GW-mode:**
```bash
sudo bash lab/gateway/set-mode.sh block
```
- **VICTIM:**
```bash
bash exfil/run_scenario.sh ftp baseline
```
- **GW-mode — đếm gói bị drop:**
```bash
sudo iptables -L FORWARD -v -n | grep -E 'DROP|21'
```
- **Chỉ vào:** client báo lỗi kết nối; cột counter DROP tăng.
- **Thuyết minh:** "Bật chặn: egress filtering mặc định cấm cổng 21 và dải Passive,
  chỉ whitelist IP FTP hợp lệ. External ngoài whitelist bị chặn ngay ở bắt tay TCP —
  chưa tới được lệnh STOR, 0 byte lọt ở cả hai biến thể."

---

## Cảnh 6 — False positive (1 phút)
- **VICTIM — sinh traffic hợp lệ nền (ở chế độ block):**
```bash
python3 exfil/common/benign_traffic.py --channel dns --duration 20
```
- **Chỉ vào:** GW-watch **không** nảy cảnh báo cho traffic này.
- **Thuyết minh:** "Đánh giá luôn đi kèm hai chỉ số: dữ liệu lọt qua VÀ false positive.
  Chạy traffic hợp lệ nền — truy vấn DNS thường, duyệt web — biện pháp không chặn nhầm,
  luật không báo động giả. Ngưỡng được chỉnh đủ cao để tránh phiền nhiễu."

---

## Cảnh 7 — Tổng hợp số liệu & kết luận (1.5 phút)
- **GW — mở bảng/biểu đồ đã chuẩn bị:**
```bash
column -s, -t < results/tables/all.csv | less -S
```
- **Chỉ vào:** so cột **dữ liệu lọt qua** ctrl ↔ block cho từng kênh; throughput;
  entropy DNS.
- **Thuyết minh:** "Tổng hợp 12 cấu hình: ở chế độ block, dữ liệu lọt qua giảm mạnh —
  DNS và FTP về gần 0 nhờ RPZ và whitelist IP, HTTP chặn gọn baseline còn evasion chỉ
  rò rỉ chậm và để lại dấu vết. Mỗi kênh có nguyên nhân chủ đạo riêng nên biện pháp
  cũng khác nhau. Kết luận: quan sát ở kênh truyền — không chỉ ở endpoint — cho phép
  vừa phát hiện vừa hạn chế exfiltration, và hiệu quả phải đo bằng cả hai chỉ số."

---

## Mẹo quay
- Mỗi cảnh **đổi chế độ xong chờ 1–2 giây** rồi mới chạy kịch bản (iptables/RPZ cần
  thời gian áp).
- Để **GW-watch** (`tail -f` Suricata) luôn hiện một góc màn hình — cảnh báo nảy
  real-time rất "ăn hình".
- Nếu lỡ tay, chạy lại được: kịch bản idempotent, mỗi phiên có session id riêng.
- Quay ở độ phân giải đủ lớn, font terminal to để chữ đọc được khi nén video.

## Phương án rút gọn (nếu cần video ≤ 6 phút)
- Mỗi kênh chỉ quay **một biến thể**, nhảy thẳng cặp ctrl → block.
- Gộp Cảnh 6 vào phần DNS (chạy benign ngay sau 4b).
- Số liệu Cảnh 7 chuẩn bị sẵn ảnh/biểu đồ, không chạy `compute_metrics` trực tiếp.
