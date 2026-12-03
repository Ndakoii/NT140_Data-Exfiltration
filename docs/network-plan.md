# Sơ đồ mạng và địa chỉ (network plan)

Giá trị cụ thể của testbed, dùng chung bởi `lab/lab.env` và mọi script trong `lab/`.
Nếu một máy có tên interface khác, **không** sửa `lab.env` mà tạo `lab/lab.local.env`
(không commit) để ghi đè từng biến. Kiểm tra tên interface bằng `ip -br a`.

## Phân đoạn mạng
| Segment | Dải | Nối |
|---|---|---|
| INT-NET | `10.10.10.0/24` | Victim ↔ Gateway |
| EXT-NET | `10.10.20.0/24` | Gateway ↔ External Server |

Hai segment là mạng nội bộ VirtualBox (**Internal Network**, không bridged). Windows
Host nằm ngoài lab, không có địa chỉ trong hai dải trên. Không có đường lớp 2/3 trực
tiếp giữa Victim và External — mọi gói buộc đi qua Gateway.

## Máy và địa chỉ
| Máy | OS | Interface | IP | Vai trò |
|---|---|---|---|---|
| Victim | Ubuntu | `enp0s3` | `10.10.10.10/24`, GW `10.10.10.1` | Máy nội bộ bị chiếm quyền; nguồn exfil |
| Gateway | Kali | `eth0` (INT) | `10.10.10.1/24` | Định tuyến, giám sát, ngăn chặn |
| | | `eth1` (EXT) | `10.10.20.1/24` | |
| External | Ubuntu | `enp0s3` | `10.10.20.10/24`, GW `10.10.20.1` | Bên nhận: HTTP receiver + NS + FTP |

DNS của Victim **chỉ** trỏ về resolver nội bộ `10.10.10.1` (Unbound trên Gateway).

## Cổng dịch vụ (trên External)
| Dịch vụ | Cổng | Ghi chú |
|---|---|---|
| HTTP receiver | `8080` | nhận POST exfil |
| FTP control | `21` | kênh điều khiển (cleartext) |
| FTP Passive | `40000–40100` | kênh dữ liệu |
| Authoritative NS | `53` | zone `tunnel.lab` |

## Luồng DNS hai chặng
```
Victim ──(a)──> Unbound @10.10.10.1 (resolver nội bộ) ──(b)──> NS @10.10.20.10 (tunnel.lab)
```
- Chặng (a): nguồn là Victim → luật phát hiện `by_src` đặt ở interface INT-NET.
- Chặng (b): nguồn luôn là resolver → không phân biệt được client.
- Mỗi truy vấn tunneling có nhãn con khác nhau nên không trả từ cache; resolver
  phải forward từng truy vấn tới NS.

## Áp cấu hình mạng
```bash
# Ubuntu (Victim / External): render netplan từ template + lab.env
sudo bash lab/render-netplan.sh victim      # hoặc: external
sudo netplan apply

# Kali (Gateway): hai interface tĩnh qua systemd-networkd
sudo bash lab/gateway/apply.sh
```
