 <p align="center">
  <img src="https://github.com/user-attachments/assets/f990b2cf-f099-48fc-9caa-c654ac47e21c" width="180" alt="UIT Logo">
</p>

<h1 align="center">NT140 - DATA EXFILTRATION OVER NETWORK</h1>

<p align="center">
  <strong>ĐỀ TÀI 06 – NGHIÊN CỨU VÀ GIẢ LẬP CÁC KỸ THUẬT DATA EXFILTRATION QUA NETWORK</strong>
</p>

<p align="center">
  <img src="https://img.shields.io/badge/Course-NT140-blue?style=flat-square">
  <img src="https://img.shields.io/badge/Environment-VirtualBox-orange?style=flat-square">
  <img src="https://img.shields.io/badge/Channels-HTTP%20%7C%20DNS%20%7C%20FTP-success?style=flat-square">
</p>

---

## 1. Giới thiệu

Dự án thuộc học phần **NT140**, giả lập ba kênh **Data Exfiltration** lợi dụng giao
thức hợp lệ trong một lab mạng cô lập, rồi đề xuất và đánh giá biện pháp **ngăn chặn**
lẫn **phát hiện** cho từng kênh:

- **HTTP POST** — giấu dữ liệu trong request body / header / cookie.
- **DNS Tunneling** — nhét dữ liệu vào nhãn tên truy vấn (bản ghi A / TXT).
- **FTP Upload** — tải nguyên file qua lệnh STOR (lạm dụng đúng chức năng).

Toàn bộ được điều phối qua **điểm giám sát tập trung** tại Kali Gateway: mọi gói giữa
Victim và External đều đi qua đây để bắt gói và áp biện pháp. Cấu hình ba máy được
**tự động hoá bằng script shell** (`lab/`), chạy một vài lệnh là dựng xong testbed.

> **Phạm vi an toàn:** chỉ dùng **dữ liệu tổng hợp** (họ tên, email, số thẻ giả, mật
> khẩu đã băm) trong VirtualBox cô lập. Không kết nối Internet hay bên thứ ba, không
> dùng dữ liệu/thông tin đăng nhập thật.

## 2. Thành viên thực hiện

| MSSV | Họ và tên |
|---|---|
| 24520862 | Nguyễn Đình Anh Khôi |
| 24520871 | Trần Minh Khôi |

GVHD: Đỗ Thị Phương Uyên.

## 3. Mô hình lab

```text
INT-NET 10.10.10.0/24                 GATEWAY (Kali)                 EXT-NET 10.10.20.0/24
┌─────────────────────┐        ┌──────────────────────────┐        ┌─────────────────────┐
│ Ubuntu · Victim     │        │ eth0 10.10.10.1          │        │ Ubuntu · External   │
│ 10.10.10.10         │──INT──▶│ eth1 10.10.20.1          │──EXT──▶│ 10.10.20.10         │
│ nguồn exfil         │        │ IPv4 forwarding          │        │ HTTP receiver       │
│ (đã bị chiếm quyền) │        │ iptables · Unbound+RPZ   │        │ Authoritative NS    │
│                     │        │ Squid · Suricata · Zeek  │        │ FTP server          │
└─────────────────────┘        └──────────────────────────┘        └─────────────────────┘
        DNS ─▶ resolver nội bộ 10.10.10.1 ─▶ (forward) ─▶ NS tunnel.lab @10.10.20.10
```

Chi tiết địa chỉ/interface: [docs/network-plan.md](docs/network-plan.md).

## 4. Bắt đầu nhanh (auto-config bằng shell)

Cấu hình chung nằm trong [`lab/lab.env`](lab/lab.env). Mỗi máy có hai pha: `packages`
(cần Internet) và `configure` (offline). Script đọc `lab.env`, render template và bật
dịch vụ — chạy lại được nhiều lần (idempotent).

```bash
git clone https://github.com/<owner>/NT140_Data-Exfiltration.git && cd NT140_Data-Exfiltration

# --- Kali Gateway ---
sudo bash lab/gateway/install.sh packages
sudo bash lab/gateway/install.sh configure     # mạng + Unbound + Squid + Suricata/Zeek + iptables

# --- Ubuntu External (bên nhận) ---
sudo bash lab/external/install.sh packages
sudo bash lab/external/install.sh configure     # NS tunnel.lab + vsftpd + HTTP receiver

# --- Ubuntu Victim ---
sudo bash lab/victim/install.sh packages
sudo bash lab/victim/install.sh configure        # IP tĩnh + DNS về resolver nội bộ
```

Kiểm thử sau cài đặt (lưu bằng chứng vào `results/evidence/`):

```bash
sudo bash lab/gateway/set-mode.sh block
bash scripts/verify.sh gateway      # và: victim | external  (trên từng máy)
```

Chạy một kịch bản exfil trên **Victim** (chế độ ctrl/block do Gateway quyết định):

```bash
bash exfil/run_scenario.sh http baseline
bash exfil/run_scenario.sh dns  evasion
bash exfil/run_scenario.sh ftp  baseline
```

Chạy tự động **cả 12 cấu hình** từ Gateway rồi tính chỉ số:

```bash
sudo bash scripts/run-matrix.sh --runs 5
python3 analysis/scripts/compute_metrics.py /var/log/exfil-lab/pcap/*.pcap --csv analysis/metrics/all.csv
```

## 5. Cấu trúc kho mã

| Thư mục | Nội dung |
|---|---|
| [`lab/`](lab/) | **Auto-config** ba máy: `lab.env`, `common.sh`, `render-netplan.sh`; `gateway/`, `external/`, `victim/` (install/apply + template cấu hình) |
| [`exfil/`](exfil/) | Client exfil chạy trên Victim: `common/` (lib + datagen), `http/`, `dns/`, `ftp/`, `run_scenario.sh` |
| [`analysis/`](analysis/) | `scripts/compute_metrics.py` (pcap → CSV), `metrics/`, `charts/` |
| [`scripts/`](scripts/) | `verify.sh` (kiểm thử PASS/FAIL), `run-matrix.sh` (chạy 12 cấu hình) |
| [`playbooks/`](playbooks/) | Quy trình từng kênh: `http.md`, `dns.md`, `ftp.md` |
| [`docs/`](docs/) | Đề cương, kiến trúc, phương pháp, sơ đồ mạng, báo cáo |
| [`results/`](results/) | Bằng chứng, bảng số liệu, ảnh chụp (pcap thô không commit) |

## 6. Biện pháp theo từng kênh

| Kênh | Nguyên nhân chủ đạo | Ngăn chặn (preventive) | Phát hiện (detective) |
|---|---|---|---|
| HTTP POST | Giao thức không thể chặn hoàn toàn | Squid: giới hạn body ≤ 64 KB + whitelist domain | Tần suất POST, kích thước header/cookie |
| DNS Tunneling | Ít bị giám sát nội dung | Unbound + RPZ (NXDOMAIN) + iptables chặn DNS thẳng | Shannon entropy, độ dài tên, tần suất `by_src` |
| FTP Upload | Thiếu giám sát log dù dễ quan sát | iptables egress: default-deny + whitelist IP đích | Khối lượng STOR tích luỹ theo nguồn |

Mỗi kênh đo **12 cấu hình** = 3 kênh × 2 biến thể (baseline/evasion) × 2 cấu hình
(ctrl/block), mỗi cấu hình lặp ~5 lần. Hiệu quả luôn đo bằng **hai chỉ số đi cùng
nhau**: dữ liệu lọt qua và tỷ lệ false positive.

## 7. Công cụ

VirtualBox · Ubuntu · Kali Linux · Python (stdlib) · Bash · iptables/netfilter ·
Unbound · Squid · vsftpd · BIND9 · tcpdump · Wireshark/tshark · Zeek · Suricata.

## 8. Tài liệu

- [Đề cương dự án](docs/proposal.md) · [Kiến trúc](docs/architecture.md) ·
  [Phương pháp](docs/methodology.md) · [Sơ đồ mạng](docs/network-plan.md)
- [Phân công nhóm](docs/phan-cong.md) · [Hướng dẫn làm bài & thu minh chứng](docs/huong-dan-lam-bai.md) · [Kịch bản quay demo](docs/kich-ban-demo.md)
- [Mẫu tổng hợp phát hiện](results/findings.md)

## 9. Nguyên tắc an toàn

1. Chỉ thử nghiệm trong VirtualBox cô lập; không dùng Bridged Networking.
2. Chỉ dùng dữ liệu tổng hợp — không dữ liệu cá nhân, bí mật hay credentials thật.
3. Chỉ giao tiếp với HTTP/DNS/FTP server do nhóm kiểm soát trong lab.
4. Không dùng hệ thống/mạng của bên thứ ba làm mục tiêu; định tuyến không ra Internet.
5. Không commit dữ liệu nhạy cảm, mật khẩu, token hay pcap thô vào repo.
6. Mọi kết luận dựa trên bằng chứng thực nghiệm và ghi rõ giới hạn đánh giá.

> Mật khẩu lab (vd FTP) **cố ý yếu** và chỉ dùng trong lab cô lập — không phải mật
> khẩu thật, đặt trong `lab/lab.env`, không tái sử dụng ở nơi khác.

---

<p align="center">
  <strong>NT140 – Data Exfiltration over Network</strong>
  <br>
  University of Information Technology – VNU-HCM
</p>
