# Victim (Ubuntu) — máy nội bộ bị chiếm quyền

Giữ dữ liệu mục tiêu (tổng hợp) và chủ động khởi tạo các phiên exfil HTTP/DNS/FTP
ra ngoài. DNS chỉ trỏ về resolver nội bộ trên Gateway (`RESOLVER_IP`).

## Cài đặt
```bash
sudo bash lab/victim/install.sh packages     # giai đoạn A (cần Internet)
sudo bash lab/victim/install.sh configure     # giai đoạn B: IP tĩnh + route + DNS
```

## Chạy exfil
Sinh dữ liệu giả (~1 MB, kèm `manifest.sha256`) rồi chạy một kênh:
```bash
python3 exfil/common/datagen.py
bash exfil/run_scenario.sh http baseline
bash exfil/run_scenario.sh dns  evasion
bash exfil/run_scenario.sh ftp  baseline
```
Chế độ `ctrl` / `block` do **Gateway** quyết định (`lab/gateway/set-mode.sh`), còn
Victim chỉ chạy đúng kênh + biến thể. Bắt gói chạy trên Gateway
(`lab/gateway/capture.sh`). Xem `exfil/README.md`.
