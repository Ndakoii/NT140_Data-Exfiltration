# External Server (Ubuntu) — bên nhận

Mô phỏng hạ tầng do bên nhận (kẻ tấn công) kiểm soát: HTTP receiver, Authoritative
NS cho zone `tunnel.lab`, FTP server. Tái dựng dữ liệu và so khớp SHA-256 với bản gốc.

## Cài đặt
```bash
sudo bash lab/external/install.sh packages    # giai đoạn A (cần Internet)
sudo bash lab/external/install.sh configure    # giai đoạn B (offline)
# sau mỗi git pull:
sudo bash lab/external/apply.sh
```

## Dịch vụ
| Kênh | Dịch vụ | Nơi nhận / tái dựng |
|---|---|---|
| HTTP POST | `http-receiver.service` (cổng `HTTP_RECEIVER_PORT`) | `/var/lib/exfil-lab/http/<session>.bin` + `.sha256` (tự so hash) |
| DNS Tunneling | `bind9` authoritative `tunnel.lab`, ghi `query.log` | `reconstruct_dns.py /var/log/named/query.log` |
| FTP Upload | `vsftpd`, user `labftp`, Passive `40000-40100` | `/home/labftp/upload/` → `sha256sum` |

## Tái dựng & kiểm tra toàn vẹn
```bash
# HTTP: receiver tự rap file và ghi .sha256 khi nhận chunk cuối.
cat /var/lib/exfil-lab/http/*.sha256

# DNS: tái dựng từ query log của bind.
python3 lab/external/dns/reconstruct_dns.py /var/log/named/query.log --zone tunnel.lab

# FTP: hash file đã nhận.
sha256sum /home/labftp/upload/*
```
So các hash này với `manifest.sha256` do Victim sinh (xem `exfil/common/datagen.py`)
để tính **dữ liệu lọt qua** (byte/bản ghi khôi phục đúng).

## Ghi chú
- `named.conf.lab` **không** khai báo lại `options{}` (đã có trong
  `named.conf.options`); chỉ thêm zone + logging.
- Mật khẩu FTP trong `lab.env` cố ý yếu, chỉ dùng cho lab cô lập.
