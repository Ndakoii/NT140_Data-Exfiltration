# Gateway (Kali Linux) — enforcement + capture

Điểm giám sát tập trung và thực thi ngăn chặn giữa INT-NET (`10.10.10.0/24`) và
EXT-NET (`10.10.20.0/24`). Mọi gói giữa Victim và External đều đi qua máy này.

## Thành phần
| Thành phần | Vai trò | Kênh áp dụng |
|---|---|---|
| systemd-networkd | Hai interface tĩnh, bật IPv4 forwarding | tất cả |
| iptables | Egress filtering, chặn DNS/HTTP gửi thẳng | FTP, DNS, HTTP |
| Unbound + RPZ | Resolver nội bộ bắt buộc, rate-limit, NXDOMAIN ngoài whitelist | DNS Tunneling |
| Squid | HTTP forward proxy: giới hạn body + whitelist domain | HTTP POST |
| Suricata | NIDS theo luật (`suricata/dns.rules` + `http-ftp.rules`) | cả ba |
| Zeek | Log conn/dns/http/ftp (`zeek/local.zeek`) | cả ba |
| tcpdump | Bắt gói ra pcap (`capture.sh`) | cả ba |

## Cài đặt
```bash
sudo bash lab/gateway/install.sh packages    # giai đoạn A (cần Internet)
sudo bash lab/gateway/install.sh configure    # giai đoạn B (offline)
# sau mỗi git pull:
sudo bash lab/gateway/apply.sh
```

Luật tách theo kênh để hai người làm độc lập: `dns.rules` (phụ trách kênh DNS) và
`http-ftp.rules` (phụ trách kênh HTTP + FTP). Để Suricata nhận, thêm vào
`/etc/suricata/suricata.yaml` (mục `rule-files:`):
```yaml
rule-files:
  - dns.rules
  - http-ftp.rules
```

## Chuyển chế độ thí nghiệm
```bash
sudo bash lab/gateway/set-mode.sh ctrl     # KHÔNG ngăn chặn (đo đường cơ sở)
sudo bash lab/gateway/set-mode.sh block    # BẬT ngăn chặn (iptables + RPZ + Squid)
```

## Bắt gói cho một kịch bản
```bash
sudo bash lab/gateway/capture.sh start dns evasion block 03
#   ...chạy kịch bản exfil trên Victim...
sudo bash lab/gateway/capture.sh stop
```
File pcap đặt tại `CAPTURE_DIR` (mặc định `/var/log/exfil-lab/pcap`) theo quy ước
`<kênh>_<biến_thể>_<cấu_hình>_<lần>.pcap`.

## Ghi chú
- Kali không cài `netplan` mặc định nên gateway dùng **systemd-networkd**
  (`net/*.network.tmpl`); `apply.sh` đánh dấu hai interface là *unmanaged* với
  NetworkManager để tránh tranh chấp.
- Không commit token, chứng chỉ hay file pcap (xem `.gitignore`).
