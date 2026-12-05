# Hướng dẫn làm bài & thu thập minh chứng

Quy trình chạy thực nghiệm và **lưu bằng chứng** cho báo cáo NT140 — Đề tài 06.
Mục tiêu: mỗi kết luận trong báo cáo đều có pcap / log / ảnh chụp kèm theo, và
người khác chạy lại được ra kết quả tương tự.

Phân công theo kênh: xem [phan-cong.md](phan-cong.md). Sơ đồ mạng: [network-plan.md](network-plan.md).

---

## 1. Chuẩn bị (một lần)

```bash
git clone <repo-url> && cd NT140_Data-Exfiltration
# chỉnh lab/lab.env nếu tên interface khác (ip -br a) -> ghi vào lab/lab.local.env
```

Cài từng máy (xem README mục 4). Sau khi cài, **nghiệm thu** ở chế độ block và
lưu ngay bằng chứng đầu tiên:

```bash
sudo bash lab/gateway/set-mode.sh block
bash scripts/verify.sh gateway     # trên Kali   -> results/evidence/gateway-<ngày giờ>.txt
bash scripts/verify.sh victim      # trên Victim
bash scripts/verify.sh external    # trên External
```
Mỗi lần verify tự lưu một file `.txt` PASS/FAIL vào `results/evidence/` — đây là
bằng chứng "lab dựng đúng" cho phần mô hình.

---

## 2. Nơi lưu minh chứng

| Thư mục | Loại minh chứng |
|---|---|
| `results/evidence/` | Output `verify.sh`, log dán ra text, kết quả so hash |
| `results/screenshots/` | Ảnh chụp cảnh báo Suricata, Zeek log, dig NXDOMAIN, iptables counter, Squid deny |
| `results/tables/` | CSV từ `compute_metrics.py`, bảng tổng hợp |
| `analysis/metrics/` | CSV thô mỗi lần chạy |
| `analysis/charts/` | Biểu đồ so sánh |
| `/var/log/exfil-lab/pcap/` | pcap gốc (KHÔNG commit — `.gitignore`); lưu riêng ổ ngoài nếu cần giữ |

**Quy ước tên:** ảnh và file text đặt theo kịch bản để dễ truy:
`<kênh>_<biến thể>_<cấu hình>_<lần>_<nội dung>.<ext>`, ví dụ
`dns_evasion_block_01_suricata-alert.png`, `ftp_baseline_block_01_iptables-drop.png`.

---

## 3. Quy trình một lần chạy (5 bước)

Áp dụng cho mỗi ô trong 12 cấu hình (3 kênh × baseline/evasion × ctrl/block).

**Bước 1 — Trước khi chạy (Gateway)**
```bash
sudo bash lab/gateway/set-mode.sh ctrl      # hoặc block
sudo bash lab/gateway/capture.sh timed dns evasion block 01 90   # bắt 90s, tự đặt tên pcap
```
Trên External: xác nhận dịch vụ đang chạy (`systemctl status …`). Ghi lại giờ bắt đầu.

**Bước 2 — Trong khi chạy (Victim)**
```bash
bash exfil/run_scenario.sh dns evasion
```
Có thể xen lưu lượng hợp lệ (duyệt web, DNS thường) để tính false positive.

**Bước 3 — Sau khi chạy: đối chiếu dữ liệu lọt qua (phía nhận)**
- **HTTP:** `cat /var/lib/exfil-lab/http/<session>.bin.sha256` và dòng `ASSEMBLED … match=` trong `/var/log/exfil-lab/http-receiver.log`.
- **DNS:** `python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log --zone tunnel.lab`.
- **FTP:** `sha256sum /home/<FTP_LAB_USER>/upload/<session>*`.
- So với `exfil/data/manifest.sha256` (hash dữ liệu gốc trên Victim). **Khớp = lọt
  qua; không khớp / không có file = bị chặn.**

**Bước 4 — Xử lý offline (Gateway)**
```bash
python3 analysis/scripts/compute_metrics.py /var/log/exfil-lab/pcap/dns_evasion_block_01.pcap \
    --csv analysis/metrics/dns_evasion_block_01.csv
```
Đọc thêm cảnh báo Suricata và log Zeek (mục 4) để tính độ quan sát.

**Bước 5 — Lưu minh chứng** (mục 4) rồi lặp lại cho ô kế tiếp.

> Chạy cả 12 ô tự động: `sudo bash scripts/run-matrix.sh --runs 5` (xem `scripts/`).

---

## 4. Chụp/sao lưu từng loại minh chứng

### a. Cảnh báo phát hiện (Suricata)
```bash
# cảnh báo lab (SID 1000001–1000029), xem thời gian tới cảnh báo đầu tiên
sudo tail -n 50 /var/log/suricata/fast.log | grep -E '100000|10000'
# hoặc bản JSON chi tiết
sudo jq 'select(.alert.signature_id>=1000000)' /var/log/suricata/eve.json | tail
```
→ chụp màn hình lưu `results/screenshots/<kịch bản>_suricata-alert.png`.

### b. Log hành vi (Zeek)
```bash
cat $ZEEK_HOME/logs/current/dns.log   # hoặc http.log / ftp.log / conn.log
```
→ lọc dòng liên quan phiên, lưu text vào `results/evidence/`.

### c. Ngăn chặn đã hoạt động (chế độ block)
- **DNS/RPZ:** trên Victim `dig <chunk>.tunnel.lab @10.10.10.1` → trả **NXDOMAIN**;
  `dig lab.internal @10.10.10.1` vẫn trả lời (whitelist còn chạy).
- **iptables (FTP/DNS thẳng):** `sudo iptables -L FORWARD -v -n` → chụp cột counter
  tăng ở luật DROP; hoặc `sudo grep 'ipt-egress-deny' /var/log/kern.log`.
- **Squid (HTTP):** request vượt 64 KB hoặc ngoài whitelist → `sudo tail /var/log/squid/access.log`
  thấy `TCP_DENIED/403` (hoặc `ERR_TOO_BIG`).
→ chụp mỗi cái một ảnh, đặt tên theo kịch bản.

### d. Số liệu so sánh
- Gộp CSV tất cả lần chạy: `… compute_metrics.py /var/log/exfil-lab/pcap/*.pcap --csv results/tables/all.csv`.
- Dựng biểu đồ (throughput, entropy, dữ liệu lọt qua ctrl vs block) lưu `analysis/charts/`.

---

## 5. Minh chứng tối thiểu cho mỗi kênh

Để báo cáo đủ sức thuyết phục, mỗi kênh cần có đủ các cặp **ctrl ↔ block** và
**baseline ↔ evasion**:

| Kênh | ctrl (chưa chặn) | block (đã chặn) |
|---|---|---|
| HTTP | pcap + receiver khớp hash + cảnh báo tần suất (evasion) | Squid deny baseline (body>64KB) + rò rỉ dần evasion + log |
| DNS | pcap + reconstruct khớp hash + entropy/độ dài cao | RPZ NXDOMAIN cả hai biến thể + whitelist vẫn chạy |
| FTP | pcap + file khớp hash + Zeek ftp.log STOR | iptables chặn ở bắt tay TCP, 0 byte lọt + counter DROP |

Mỗi ô ghi: **dữ liệu lọt qua** (byte/bản ghi khớp hash) và **false positive**
(lưu lượng hợp lệ có bị chặn nhầm không). Hai chỉ số luôn đi cùng nhau.

---

## 6. Tái lập & an toàn

- Ghi lại: ngày giờ, phiên bản OS/công cụ, giá trị `lab.env`, số lần lặp, lỗi gặp.
- Giữ nguyên cùng bộ dữ liệu (`exfil/data/manifest.sha256`) cho các lần so sánh.
- pcap là dữ liệu gốc của mỗi kịch bản — đặt tên đúng quy ước để phát lại được.
- Chỉ dữ liệu tổng hợp, lab cô lập, không ra Internet; không commit pcap thô,
  token, mật khẩu hay `lab.local.env`.
