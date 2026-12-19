# Báo cáo công việc — Kênh DNS (NT140, Đề tài 06)

**Người thực hiện:** Trần Minh Khôi (24520871) — phụ trách kênh DNS Tunneling.
**Phạm vi báo cáo:** các thay đổi đã thực hiện cho phần phát hiện/thực nghiệm kênh DNS
và một số hạ tầng chung liên quan. Mọi số liệu minh hoạ trong tài liệu này là để
giải thích cơ chế; **số liệu chính thức phải lấy từ lab thật** (chưa chạy).

> Nhánh Git: `dns/entropy-offline` (phát hiện entropy + sửa rule) và
> `dns/fp-and-sizing` (header/cookie, sizing payload, traffic nền, wire matrix).

---

## 1. Tổng quan các thay đổi

| # | Thay đổi | File | Lý do ngắn gọn |
|---|---|---|---|
| 1 | Script phát hiện entropy từ Zeek log | `analysis/entropy_dns.py` (mới) | Thêm **nguồn bằng chứng thứ hai** (log) độc lập với pcap |
| 2 | Sửa ngưỡng + thêm rule Suricata DNS | `lab/gateway/suricata/dns.rules` | Rule độ dài cũ **không bao giờ kích hoạt** trên traffic của lab |
| 3 | Thêm vị trí giấu header/cookie cho HTTP | `exfil/http/run_http_exfil.py` | Kích hoạt rule 1000011 vốn đang "chết" |
| 4 | Giới hạn & tuỳ biến kích thước payload | `datagen.py`, `run_dns_exfil.py`, `lab.env` | DNS 1MB bất khả thi; cần sweep nhiều kích thước |
| 5 | Sinh traffic nền hợp lệ | `exfil/common/benign_traffic.py` (mới) | Không có nguồn để đo **false positive** |
| 6 | Wire benign vào ma trận thực nghiệm | `scripts/run-matrix.sh` | Để mỗi lượt tự có traffic nền, đo FP tự động |

> **Lưu ý sở hữu:** #3 là file của bạn A (kênh HTTP/FTP); #4 (`datagen.py`, `lab.env`),
> #5, #6 (`run-matrix.sh`, `exfil/common/`) là hạ tầng chung. Các thay đổi này cần A
> review trước khi merge (quy ước trong `docs/phan-cong.md`).

---

## 2. Chi tiết và lý do

### 2.1 `analysis/entropy_dns.py` — phát hiện entropy từ Zeek dns.log
**Làm gì:** đọc `dns.log` (JSON hoặc TSV), tính Shannon entropy và độ dài tên truy vấn,
gom theo địa chỉ nguồn (`track by_src`), gắn cờ nghi vấn khi vượt ngưỡng; xuất CSV.

**Lý do:**
- Suricata **không tính được entropy** trong đường dữ liệu, nên tín hiệu phát hiện
  mạnh nhất của DNS tunneling buộc phải xử lý **offline**.
- `compute_metrics.py` đã tính entropy nhưng **từ pcap**. File này tính **từ log** →
  hai nguồn độc lập cho cùng kết luận, đúng yêu cầu `methodology.md` mục 7
  ("không kết luận chỉ dựa vào một công cụ hay một interface").
- Dùng **chung công thức `shannon()`** với `compute_metrics.py` nên hai nguồn so khớp trực tiếp.

**Minh hoạ cơ chế (dữ liệu giả, không phải kết quả lab):** tên tunneling entropy ~4,5 /
dài ~76; tên hợp lệ entropy ~3,0 / dài ~15 → tách bạch rõ, ngưỡng ~3,8.

### 2.2 `dns.rules` — sửa ngưỡng độ dài + thêm tầng tần suất
**Làm gì:** SID 1000002 đổi `isdataat:100` → `dsize:>60` (rev:2); thêm SID 1000003
(ngưỡng tần suất cao, count 60/60s) để phân tầng độ tin cậy.

**Lý do:** tên truy vấn của lab có dạng `<seq>.<chunk≤50>.<session>.tunnel.lab` chỉ
~76 byte (tối đa ~88B kể cả `label_len=63`), nên ngưỡng cũ **≥100 byte không bao giờ
kích hoạt** — phần phát hiện theo độ dài coi như trống mà không ai biết. Thêm tầng
"nghi vấn cao" để có dữ liệu bàn về true/false positive.

**Cần verify:** `suricata -T -S lab/gateway/suricata/dns.rules` + chạy pcap thật để
xác nhận rule fire đúng.

### 2.3 `run_http_exfil.py` — thêm `--via {body,header,cookie}`
**Làm gì:** cho phép giấu dữ liệu trong header `X-Exfil-Data` hoặc cookie `exfil=`
(base64, đoạn 2KB), không chỉ trong body.

**Lý do:** README/methodology tuyên bố 3 vị trí giấu và `receiver.py` đã parse cả 3,
nhưng client **chỉ từng gửi qua body** → 2/3 tuyên bố không có testcase. Ngoài ra rule
Suricata **1000011 "cookie quá lớn"** đang là **rule chết** vì không traffic nào gửi
cookie. Biến thể này làm đúng tuyên bố và kích hoạt rule đó. (Header/cookie dung lượng
nhỏ → chỉ minh hoạ vị trí giấu, không phải kênh throughput.)

### 2.4 Sizing payload
**Làm gì:**
- `datagen.py`: thêm `--size-kb` / `--records` (ghi đè env) để sinh nhiều kích thước.
- `run_dns_exfil.py`: thêm `--max-bytes` (env `DNS_MAX_BYTES`, mặc định 2048); in
  SHA-256 của **phần thực gửi** (không phải `manifest.sha256` của nguyên payload).
- `lab.env`: thêm `DNS_MAX_BYTES=2048`, `BENIGN_RATE=5`.

**Lý do:** 1MB qua DNS ≈ 33.000 truy vấn; biến thể evasion có jitter → ~5–7 giờ cho
một lần chạy, không thể lặp 5 lần. Giới hạn ~2KB (~54 truy vấn) cho DNS khả thi, trong
khi HTTP/FTP vẫn giữ nguyên payload lớn. Tuỳ biến `--size-kb` còn cho phép **sweep
nhiều kích thước** để thấy throughput/độ phát hiện thay đổi theo quy mô (methodology
mục 6). Khi cap payload, hash đối chiếu phải là hash của phần đã cap nên DNS client in
riêng giá trị này.

### 2.5 `exfil/common/benign_traffic.py` — traffic nền hợp lệ
**Làm gì:** sinh traffic hợp lệ nền (DNS A tới domain whitelist, HTTP GET `/health`,
FTP LIST — **không STOR**), có `--channel`, `--duration`, `--rate`, `--dry-run`.

**Lý do:** đề tài yêu cầu đánh giá luôn **đi kèm hai chỉ số: dữ liệu lọt qua VÀ tỷ lệ
false positive**. Trước đây không script nào sinh traffic hợp lệ → **vế false positive
không có dữ liệu** để tính. Chạy script này nền trong lúc capture rồi đếm alert: alert
nào nổ với traffic hợp lệ = false positive.

### 2.6 `run-matrix.sh` — wire benign (cờ `--benign`)
**Làm gì:** thêm cờ `--benign` (mặc định tắt). Khi bật, mỗi lượt trong 12 cấu hình tự
chạy `benign_traffic.py` nền trên Victim (qua SSH nếu có `VICTIM_SSH`, nếu không thì in
lệnh để chạy tay).

**Lý do:** để false positive được đo **tự động trong từng lượt** thay vì phải nhớ mở
tay song song. Mặc định tắt nên không đổi hành vi cũ của script chung.

---

## 3. Còn phải làm (cần lab Linux 3 VM)

- Chạy `suricata -T` xác nhận 3 rule DNS compile sạch; kiểm rule fire đúng trên pcap thật.
- Chạy ma trận có `--benign`, tính chỉ số bằng `compute_metrics.py` + `entropy_dns.py`,
  đối chiếu hai nguồn entropy (pcap vs log).
- Quyết định bộ kích thước payload cho sweep (vd 2KB cho DNS; 64KB/256KB/1MB cho HTTP/FTP).
- Gỡ mâu thuẫn thuật ngữ "evasion" giữa `methodology.md` mục 1 và ma trận thực nghiệm.
- Thống nhất với A về các thay đổi chạm file chung / file HTTP.
