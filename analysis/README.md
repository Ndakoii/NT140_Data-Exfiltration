# analysis/ — Tính chỉ số từ pcap và log

Xử lý **offline** sau mỗi lần chạy: đọc pcap (và log phía nhận) rồi tính bộ chỉ số
so sánh của Đề tài 06. Chạy trên **Gateway** (Kali) — nơi lưu pcap.

| Đường dẫn | Vai trò |
|---|---|
| `scripts/compute_metrics.py` | Đọc pcap → CSV: khối lượng, throughput, flow, độ dài/entropy DNS, số POST/STOR |
| `metrics/` | CSV kết quả (đầu ra) |
| `charts/` | Biểu đồ so sánh (đầu ra) |

## Cách dùng
```bash
# một hoặc nhiều pcap theo quy ước <kênh>_<biến thể>_<cấu hình>_<lần>.pcap
python3 analysis/scripts/compute_metrics.py \
    /var/log/exfil-lab/pcap/dns_evasion_block_03.pcap

# cả bộ, xuất CSV để dựng bảng/biểu đồ
python3 analysis/scripts/compute_metrics.py \
    /var/log/exfil-lab/pcap/*.pcap --csv analysis/metrics/all.csv
```

## Bộ chỉ số (khớp PHẦN 5 của báo cáo)

**Bốn tiêu chí so sánh**
- **Throughput** — `bytes / duration` (B/s); overhead so với kích thước gốc.
- **Đặc trưng gói/flow** — số gói, tổng byte, số flow, độ dài & entropy tên DNS.
- **Tần suất** — số POST/STOR/truy vấn mỗi phút (từ cột tương ứng).
- **Mức độ quan sát** — kết hợp với cảnh báo Suricata/Zeek (precision/recall).

**Ba chỉ số đánh giá ngăn chặn (block so với ctrl)**
- **Dữ liệu lọt qua** — byte/bản ghi tái dựng đúng ở External (so SHA-256 với
  `exfil/data/manifest.sha256`), tính mức giảm block so với ctrl.
- **False positive** — tỷ lệ yêu cầu/phiên hợp lệ bị chặn nhầm.
- **Khả năng né** — số trường hợp evasion vượt qua được biện pháp.

> Yêu cầu `tshark`. Shannon entropy tính trên nhãn con tên truy vấn DNS.
