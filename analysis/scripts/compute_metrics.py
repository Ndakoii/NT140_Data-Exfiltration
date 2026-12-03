#!/usr/bin/env python3
"""Tinh chi so tu pcap cho testbed Data Exfiltration (chay tren Gateway/Kali).

Doc mot (hoac nhieu) file pcap theo quy uoc ten:
    <kenh>_<bien_the>_<cau_hinh>_<lan>.pcap    vi du dns_evasion_block_03.pcap
va sinh mot dong CSV cho moi file, gom cac chi so trong bao cao (PHAN 5):

  - packets, bytes            : so goi & tong byte bat duoc (dac trung khoi luong)
  - duration_s, throughput_Bps: thoi luong & thong luong trung binh
  - flows                     : so luong (conn) uoc luong tu tshark
  - dns_q, dns_qlen_avg       : so truy van DNS & do dai ten trung binh
  - dns_entropy_avg           : Shannon entropy trung binh cua nhan con DNS
  - http_post, ftp_stor       : so POST / so lenh STOR (dac trung tan suat)

Yeu cau: tshark (Wireshark CLI). Chi dung thu vien chuan cua Python.
    python3 analysis/scripts/compute_metrics.py <a.pcap> [b.pcap ...] [--csv out.csv]
    python3 analysis/scripts/compute_metrics.py /var/log/exfil-lab/pcap/*.pcap
"""
import argparse
import csv
import math
import os
import re
import subprocess
import sys

NAME_RE = re.compile(r"(?P<kenh>http|dns|ftp)_(?P<bien>baseline|evasion)_"
                     r"(?P<cfg>ctrl|block)_(?P<lan>\d+)", re.IGNORECASE)


def tshark(pcap, args):
    cmd = ["tshark", "-r", pcap] + args
    out = subprocess.run(cmd, capture_output=True, text=True)
    if out.returncode != 0 and not out.stdout:
        raise RuntimeError(out.stderr.strip() or f"tshark loi tren {pcap}")
    return out.stdout


def shannon(s: str) -> float:
    s = s.replace(".", "")
    if not s:
        return 0.0
    freq = {c: s.count(c) for c in set(s)}
    n = len(s)
    return -sum((c / n) * math.log2(c / n) for c in freq.values())


def field_values(pcap, display_filter, field):
    args = ["-T", "fields", "-e", field]
    if display_filter:
        args = ["-Y", display_filter] + args
    out = tshark(pcap, args)
    return [v for v in out.splitlines() if v.strip()]


def metrics_for(pcap):
    m = NAME_RE.search(os.path.basename(pcap))
    meta = m.groupdict() if m else {"kenh": "?", "bien": "?", "cfg": "?", "lan": "?"}

    # Tong goi & byte, thoi luong, so flow (tshark statistics)
    io = tshark(pcap, ["-q", "-z", "io,stat,0"])
    packets = bytes_ = 0
    dur = 0.0
    for line in io.splitlines():
        parts = [p for p in line.replace("|", " ").split() if p]
        # dong du lieu dang: <start> <end> <frames> <bytes>
        if len(parts) >= 4 and parts[0].replace(".", "", 1).isdigit():
            try:
                dur = max(dur, float(parts[1]))
                packets = int(parts[2]); bytes_ = int(parts[3])
            except ValueError:
                pass
    conv = tshark(pcap, ["-q", "-z", "conv,tcp"])
    flows = sum(1 for ln in conv.splitlines() if "<->" in ln)

    # DNS: do dai ten truy van + entropy nhan con
    qnames = field_values(pcap, "dns.flags.response==0", "dns.qry.name")
    dns_q = len(qnames)
    qlen_avg = round(sum(len(q) for q in qnames) / dns_q, 1) if dns_q else 0
    ent_avg = round(sum(shannon(q) for q in qnames) / dns_q, 2) if dns_q else 0

    # HTTP POST & FTP STOR
    http_post = len(field_values(pcap, 'http.request.method=="POST"', "http.request.method"))
    ftp_stor = len(field_values(pcap, 'ftp.request.command=="STOR"', "ftp.request.command"))

    thr = round(bytes_ / dur, 1) if dur > 0 else 0
    return {
        "file": os.path.basename(pcap),
        "kenh": meta["kenh"], "bien_the": meta["bien"],
        "cau_hinh": meta["cfg"], "lan": meta["lan"],
        "packets": packets, "bytes": bytes_,
        "duration_s": round(dur, 2), "throughput_Bps": thr, "flows": flows,
        "dns_q": dns_q, "dns_qlen_avg": qlen_avg, "dns_entropy_avg": ent_avg,
        "http_post": http_post, "ftp_stor": ftp_stor,
    }


COLS = ["file", "kenh", "bien_the", "cau_hinh", "lan", "packets", "bytes",
        "duration_s", "throughput_Bps", "flows", "dns_q", "dns_qlen_avg",
        "dns_entropy_avg", "http_post", "ftp_stor"]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("pcaps", nargs="+")
    ap.add_argument("--csv", help="ghi ket qua ra file CSV (mac dinh: chi in bang)")
    args = ap.parse_args()

    if not subprocess.run(["which", "tshark"], capture_output=True).stdout.strip():
        print("Thieu tshark. Cai: sudo apt install tshark", file=sys.stderr)
        return 2

    rows = []
    for pcap in args.pcaps:
        if not os.path.isfile(pcap):
            print(f"Bo qua (khong thay): {pcap}", file=sys.stderr)
            continue
        try:
            rows.append(metrics_for(pcap))
        except Exception as exc:  # noqa: BLE001
            print(f"Loi tren {pcap}: {exc}", file=sys.stderr)

    if not rows:
        return 1

    # In bang gon
    print(f"{'file':32} {'pkts':>6} {'bytes':>9} {'thr_Bps':>9} "
          f"{'dnsQ':>5} {'qlen':>5} {'ent':>5} {'POST':>5} {'STOR':>5}")
    for r in rows:
        print(f"{r['file']:32} {r['packets']:>6} {r['bytes']:>9} {r['throughput_Bps']:>9} "
              f"{r['dns_q']:>5} {r['dns_qlen_avg']:>5} {r['dns_entropy_avg']:>5} "
              f"{r['http_post']:>5} {r['ftp_stor']:>5}")

    if args.csv:
        os.makedirs(os.path.dirname(os.path.abspath(args.csv)), exist_ok=True)
        with open(args.csv, "w", newline="") as fh:
            w = csv.DictWriter(fh, fieldnames=COLS)
            w.writeheader()
            w.writerows(rows)
        print(f"\nDa ghi CSV: {args.csv}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
