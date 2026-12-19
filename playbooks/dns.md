# Kênh 2 — DNS Tunneling

| Mục | Nội dung |
|---|---|
| Trường khai thác | Nhãn con (subdomain) của tên truy vấn · bản ghi A / TXT |
| Nguyên nhân chủ đạo | Ít bị giám sát nội dung, dễ giấu trong tên miền |
| Ngăn chặn | **Unbound + RPZ** (NXDOMAIN ngoài whitelist) · **iptables** chặn DNS gửi thẳng |
| Phát hiện | **Suricata/Zeek** — độ dài tên, Shannon entropy, tần suất `by_src` |
| MITRE | T1048 — truyền qua giao thức thay thế |

## Cơ chế
Dữ liệu → base32 → chia đoạn → ghép thành `<seq>.<chunk>.<session>.tunnel.lab`.
Truy vấn đi **hai chặng** qua resolver nội bộ rồi tới authoritative NS của bên nhận.
- **baseline:** truy vấn A liên tiếp, không ngắt.
- **evasion:** bản ghi TXT, jitter ngẫu nhiên, xen truy vấn hợp lệ (`lab.internal`).

## Chạy
```bash
# Gateway
sudo bash lab/gateway/set-mode.sh block
sudo bash lab/gateway/capture.sh timed dns baseline block 01 60

# Victim
bash exfil/run_scenario.sh dns baseline
```

## Kiểm chứng
- **Tái dựng:** trên External
  `python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log --zone tunnel.lab`
  → in SHA-256 mỗi phiên. **So với SHA-256 mà client DNS in ra** (dòng
  `[dns] sha256(du lieu da gui ...)`), **KHÔNG** so với `exfil/data/manifest.sha256`:
  DNS giới hạn payload bằng `DNS_MAX_BYTES` (mặc định 2KB, vì 1MB ≈ 33k truy vấn)
  nên chỉ gửi phần đầu → hash khác manifest của nguyên payload.
- **block:** RPZ trả NXDOMAIN cho `tunnel.lab` (ngoài whitelist) ngay tại resolver →
  cả hai biến thể gần như 0 byte lọt. iptables chặn DNS gửi thẳng (53/853).
- **ctrl:** entropy & độ dài tên lộ rõ → `compute_metrics.py` cột `dns_entropy_avg`,
  `dns_qlen_avg`; Suricata SID `1000001` (tần suất) và `1000002` (độ dài).

## Luật Suricata minh hoạ
```
alert dns any any -> any any (msg:"Lab - Possible DNS Tunneling"; dns.query;
  dsize:>50; threshold: type threshold, track by_src, count 20, seconds 60;
  sid:1000001; rev:1;)
```

## Hạn chế
RPZ chặn cả hai biến thể **nhưng** cần whitelist đầy đủ. Tắt RPZ: jitter né ngưỡng
tần suất, song độ dài và entropy vẫn bắt được. DoH qua cổng 443 vô hiệu lớp resolver.
Luật `by_src` phải đặt ở interface **INT-NET** để nguồn là Victim (chặng b nguồn là resolver).

**So sánh throughput giữa các kênh:** DNS chỉ gửi ~2KB còn HTTP/FTP ~1MB nên **không
so throughput trực tiếp** (khác mẫu số). Muốn so ngang hàng: chạy cả 3 kênh ở **cùng
một payload nhỏ** (vd 2KB — `python3 exfil/common/datagen.py --size-kb 2`), rồi mới
sweep các kích thước lớn RIÊNG cho HTTP/FTP. Luôn tách *application-payload throughput*
và *network throughput* (methodology mục 6).
