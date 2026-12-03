# exfil/ — Client exfiltration (chạy trên Victim)

Ba kênh exfiltration của Đề tài 06, chạy trên **Victim** (máy nội bộ đã bị chiếm
quyền). Mỗi kênh có hai biến thể **baseline** và **evasion**. Chỉ dùng thư viện
chuẩn của Python — không cần cài thêm gói.

> Toàn bộ dữ liệu là **tổng hợp** (họ tên, email, số thẻ giả, mật khẩu đã băm),
> sinh tại chỗ, không phải dữ liệu thật. Lab cô lập trong VirtualBox.

## Cấu trúc
| Đường dẫn | Vai trò |
|---|---|
| `common/exfil_lib.py` | Thư viện chung: đọc `lab.env`, chia đoạn, base32 cho DNS, jitter |
| `common/datagen.py` | Sinh `data/payload.bin` (~1 MB) + `data/manifest.sha256` |
| `http/run_http_exfil.py` | Kênh 1 — HTTP POST (body/header/cookie), tự rẽ qua Squid khi bị chặn |
| `dns/run_dns_exfil.py` | Kênh 2 — DNS tunneling (nhãn truy vấn A/TXT) qua resolver nội bộ |
| `ftp/run_ftp_exfil.py` | Kênh 3 — FTP Upload (lệnh STOR, kênh Passive) |
| `run_scenario.sh` | Bộ chạy một kịch bản: `run_scenario.sh <kênh> <biến thể>` |
| `data/` | Payload sinh tại chỗ (đã `.gitignore`) |

## Cách chạy
```bash
# 1. (tuỳ chọn) sinh dữ liệu giả — run_scenario.sh tự làm nếu thiếu
python3 exfil/common/datagen.py

# 2. chạy một kịch bản (ctrl/block do Gateway quyết định)
bash exfil/run_scenario.sh http baseline
bash exfil/run_scenario.sh dns  evasion
bash exfil/run_scenario.sh ftp  baseline
```

Chế độ ngăn chặn đặt trên **Gateway** (Kali), không phải ở đây:
```bash
sudo bash lab/gateway/set-mode.sh ctrl    # không ngăn chặn (baseline đo lường)
sudo bash lab/gateway/set-mode.sh block   # bật iptables + RPZ + Squid
```

## Biến thể
| Kênh | baseline | evasion |
|---|---|---|
| HTTP | 1 POST nguyên file | nhiều POST nhỏ (<64 KB) giả analytics beacon + jitter |
| DNS | truy vấn A liên tiếp | bản ghi TXT + jitter + xen truy vấn hợp lệ |
| FTP | 1 phiên Passive, STOR nguyên file | nhiều phiên nhỏ, xen LIST/NOOP |

## Đối chiếu ở phía nhận (External)
- **HTTP:** receiver tự ráp theo phiên và in SHA-256 (`/var/lib/exfil-lab/http/`).
- **DNS:** `python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log`.
- **FTP:** `sha256sum /home/<FTP_LAB_USER>/upload/<session>*`.

So SHA-256 tái dựng với `exfil/data/manifest.sha256` để tính **dữ liệu lọt qua**.
