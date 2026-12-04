# Phân công công việc — Nhóm 6 (NT140, Đề tài 06)

Chia theo **kênh (vertical slice)**: mỗi người phụ trách trọn một kênh từ client →
Gateway → External → luật phát hiện → playbook. Hai tập tin rời nhau nên hai người
chỉnh sửa song song, không chờ nhau.

| Thành viên | Kênh phụ trách |
|---|---|
| **A — Nguyễn Đình Anh Khôi** (24520862) | DNS Tunneling |
| **B — Trần Minh Khôi** (24520871) | HTTP POST + FTP Upload |

Cân khối lượng: kênh DNS phức tạp hơn (hai chặng resolver, RPZ, mã hoá nhãn, tái
dựng, entropy) nên một mình ≈ hai kênh HTTP + FTP cộng lại. Vai A ↔ B đổi được.

> Để thật sự song song: **mỗi người tự dựng cả 3 VM trên máy mình** (clone repo,
> bật đủ Victim + Gateway + External). Khi đó mỗi người tự chạy và kiểm thử kênh
> của mình mà không phụ thuộc người kia.

---

## Sở hữu tập tin (mỗi tập chỉ một người sửa chính)

### A — kênh DNS
- `exfil/dns/run_dns_exfil.py`
- `lab/gateway/unbound/` (Unbound resolver + RPZ)
- `lab/external/dns/` (BIND9 zone `tunnel.lab` + `reconstruct_dns.py`)
- `lab/gateway/suricata/dns.rules` (SID 1000001–1000009)
- `playbooks/dns.md`

### B — kênh HTTP + FTP
- `exfil/http/run_http_exfil.py`, `exfil/ftp/run_ftp_exfil.py`
- `lab/gateway/squid/` (Squid forward proxy)
- `lab/external/http-receiver/`, `lab/external/ftp/` (vsftpd + tài khoản FTP lab)
- `lab/gateway/suricata/http-ftp.rules` (SID 1000010–1000029)
- `playbooks/http.md`, `playbooks/ftp.md`

### Hạ tầng chung — ĐÓNG BĂNG sau Giai đoạn 1
Đã viết sẵn đủ cho cả 3 kênh, bình thường không cần sửa khi làm kênh của mình. Ai
cần đổi thì mở PR cho người kia review trước:
`lab/lab.env`, `lab/common.sh`, `lab/render-netplan.sh`,
`lab/gateway/{install,apply,set-mode,capture}.sh`, `lab/gateway/zeek/local.zeek`,
`lab/victim/`, `exfil/common/`, `exfil/run_scenario.sh`,
`analysis/scripts/compute_metrics.py`, `scripts/`.

---

## Các giai đoạn

### Giai đoạn 1 — Dựng lab (làm chung một lần, rồi mỗi người tự nhân bản)
- Thống nhất `lab/lab.env` theo tên interface thực tế (`ip -br a`).
- Dựng 3 VM + 2 Internal Network trong VirtualBox (không bridged).
- Cài từng máy: `install.sh packages` → `configure` cho gateway / external / victim.
- Nghiệm thu: `bash scripts/verify.sh gateway|victim|external` → PASS hết, lưu
  bằng chứng vào `results/evidence/`.

### Giai đoạn 2 — Hoàn thiện kênh (song song, độc lập)
- **A:** chạy được kênh DNS cả hai biến thể *baseline/evasion*; RPZ chặn đúng ở
  chế độ block; `reconstruct_dns.py` tái dựng khớp SHA-256; tinh chỉnh `dns.rules`.
- **B:** chạy được HTTP (body/header/cookie, tự rẽ qua Squid khi bị chặn) và FTP
  (STOR, Passive) cả hai biến thể; receiver/vsftpd nhận và khớp SHA-256; tinh chỉnh
  `http-ftp.rules`.
- Mỗi người bám `playbooks/<kênh>.md` của mình.

### Giai đoạn 3 — Thực nghiệm 12 cấu hình (điểm tích hợp duy nhất)
Cần cả ba kênh chạy được trên cùng một lab. Ngồi chung một buổi:
- `sudo bash scripts/run-matrix.sh --runs 5` (3 kênh × 2 biến thể × 2 cấu hình).
- `python3 analysis/scripts/compute_metrics.py /var/log/exfil-lab/pcap/*.pcap --csv analysis/metrics/all.csv`.
- A phân tích cột DNS (entropy, độ dài); B phân tích HTTP/FTP (tần suất, khối lượng).

### Giai đoạn 4 — Báo cáo & slide
- **A:** Phần lý thuyết DNS, cơ chế kênh DNS, biện pháp RPZ/entropy, bảng số liệu DNS.
- **B:** Cơ chế kênh HTTP & FTP, biện pháp Squid/iptables, bảng số liệu HTTP/FTP.
- **Cả hai:** tổng quan Data Exfiltration, mô hình lab, kết luận, hạn chế.

---

## Quy ước Git
- Nhánh riêng: A dùng `dns/...`, B dùng `http-ftp/...`; mỗi PR người kia review.
- Commit gắn tiền tố kênh, ví dụ `[DNS] ...`, `[HTTP] ...`, `[FTP] ...`.
- Không commit pcap thô, `exfil/data/`, hay `lab.local.env` (đã `.gitignore`).
- Sửa tập tin hạ tầng chung thì báo người kia trước khi merge.
