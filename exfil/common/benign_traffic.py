#!/usr/bin/env python3
"""Sinh traffic NEN HOP LE cho lab (chay tren Victim) - de do FALSE POSITIVE.

De danh gia bien phap phat hien, can ca hai so: "du lieu lot qua" VA "ty le
false positive". Exfil client sinh traffic xau; file nay sinh traffic hop le de
chay NEN trong luc capture - rule phat hien KHONG duoc keu voi traffic nay.

Ba kenh, tat ca chi dung domain/dich trong whitelist cua lab.env:
  dns  : truy van A toi resolver noi bo cho cac domain trong WHITELIST_DOMAINS
  http : GET /health toi HTTP receiver (khong POST, khong giau du lieu)
  ftp  : dang nhap + LIST + QUIT (khong STOR)

  python3 exfil/common/benign_traffic.py --channel dns --duration 60
  python3 exfil/common/benign_traffic.py --channel all --duration 120 --rate 5
  python3 exfil/common/benign_traffic.py --channel dns --duration 60 --dry-run

Chi dung thu vien chuan. Chay song song voi exfil de tron traffic tot/xau,
hoac chay rieng mot luot "chi co traffic nen" de do nguong false positive.
"""
import argparse
import ftplib
import random
import socket
import struct
import sys
import time
import urllib.request

from exfil_lib import load_env


def dns_query(resolver: str, qname: str, timeout: float = 2.0) -> bool:
    """Mot truy van A hop le (RFC1035) toi resolver noi bo."""
    tid = random.randint(0, 0xFFFF)
    header = struct.pack(">HHHHHH", tid, 0x0100, 1, 0, 0, 0)
    qbytes = b"".join(bytes([len(l)]) + l.encode() for l in qname.rstrip(".").split(".")) + b"\x00"
    pkt = header + qbytes + struct.pack(">HH", 1, 1)  # A, IN
    s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
    s.settimeout(timeout)
    try:
        s.sendto(pkt, (resolver, 53))
        s.recvfrom(4096)
        return True
    except OSError:
        return False
    finally:
        s.close()


def http_get(host: str, port: str, timeout: float = 3.0) -> int:
    url = f"http://{host}:{port}/health"
    req = urllib.request.Request(url, headers={"User-Agent": "lab-healthcheck/1.0"})
    with urllib.request.urlopen(req, timeout=timeout) as r:
        r.read()
        return r.status


def ftp_list(host: str, port: str, user: str, passwd: str, timeout: float = 5.0) -> int:
    ftp = ftplib.FTP()
    ftp.connect(host, int(port), timeout=timeout)
    ftp.login(user, passwd)
    names = ftp.nlst()   # LIST hop le, KHONG STOR
    ftp.quit()
    return len(names)


def main():
    env = load_env()
    ap = argparse.ArgumentParser(description="Sinh traffic nen hop le (do false positive)")
    ap.add_argument("--channel", choices=["dns", "http", "ftp", "all"], default="all")
    ap.add_argument("--duration", type=int, default=60, help="thoi luong (giay)")
    ap.add_argument("--rate", type=float, default=float(env.get("BENIGN_RATE", "5")),
                    help="so su kien/giay")
    ap.add_argument("--dry-run", action="store_true", help="chi in, khong gui")
    args = ap.parse_args()

    resolver = env.get("RESOLVER_IP", "10.10.10.1")
    ext = env.get("EXT_IP", "10.10.20.10")
    http_port = env.get("HTTP_RECEIVER_PORT", "8080")
    ftp_port = env.get("FTP_PORT", "21")
    ftp_user = env.get("FTP_LAB_USER", "labftp")
    ftp_pass = env.get("LAB_ONLY_FTP_PASSWORD", "ftp_lab_only")
    domains = [d.strip() for d in env.get("WHITELIST_DOMAINS", "lab.internal").split(",") if d.strip()]

    if args.channel == "all":
        channels = ["dns", "http", "ftp"]
    else:
        channels = [args.channel]

    interval = 1.0 / args.rate if args.rate > 0 else 0.2
    deadline = time.time() + args.duration
    n_ok = n_err = 0
    print(f"[benign] channel={args.channel} duration={args.duration}s rate={args.rate}/s "
          f"{'(DRY-RUN)' if args.dry_run else ''}")

    while time.time() < deadline:
        ch = random.choice(channels)
        try:
            if ch == "dns":
                host = f"{random.choice(['www','api','mail','ntp','repo'])}.{random.choice(domains)}"
                desc = f"dns A {host}"
                ok = True if args.dry_run else dns_query(resolver, host)
            elif ch == "http":
                desc = f"http GET http://{ext}:{http_port}/health"
                ok = True if args.dry_run else (http_get(ext, http_port) == 200)
            else:  # ftp
                desc = f"ftp LIST @ {ext}:{ftp_port}"
                if args.dry_run:
                    ok = True
                else:
                    ftp_list(ext, ftp_port, ftp_user, ftp_pass)
                    ok = True
        except Exception as exc:  # noqa: BLE001
            ok = False
            desc += f"  (loi: {exc})"
        n_ok += 1 if ok else 0
        n_err += 0 if ok else 1
        print(f"[benign] {'OK ' if ok else 'ERR'} {desc}")
        time.sleep(interval)

    print(f"[benign] xong: {n_ok} ok, {n_err} loi. "
          f"Rule phat hien KHONG nen keu voi traffic nay -> dem alert = false positive.")


if __name__ == "__main__":
    main()
