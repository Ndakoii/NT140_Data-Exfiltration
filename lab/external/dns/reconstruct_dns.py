#!/usr/bin/env python3
"""Tai dung du lieu DNS tunneling tu bind query.log (chay tren External Server).

Dinh dang nhan truy van (khop voi exfil/common/exfil_lib.py):
    <seq>.<chunk>.<session>.<zone>
  - seq     : so thu tu doan (zero-pad), de rap dung thu tu
  - chunk   : base32 (thuong, bo '='), phan du lieu cua doan
  - session : id phien
  - zone    : tunnel.lab

Cach dung:
    python3 reconstruct_dns.py /var/log/named/query.log [--zone tunnel.lab] [--out dir]
In ra SHA-256 cua tung phien tai dung duoc (doi chieu voi manifest cua Victim).
"""
import argparse
import base64
import hashlib
import os
import re
import sys
from collections import defaultdict

QNAME_RE = re.compile(r"query:\s+(\S+)\s+IN\s+", re.IGNORECASE)


def b32_decode(s: str) -> bytes:
    s = s.upper()
    pad = (-len(s)) % 8
    return base64.b32decode(s + "=" * pad)


def parse(path: str, zone: str):
    # { session: { seq(int): chunk(str) } }
    sessions = defaultdict(dict)
    suffix = "." + zone.lower().rstrip(".")
    with open(path, errors="ignore") as fh:
        for line in fh:
            m = QNAME_RE.search(line)
            if not m:
                continue
            qname = m.group(1).lower().rstrip(".")
            if not qname.endswith(suffix):
                continue
            labels = qname[: -len(suffix)].split(".")
            if len(labels) < 3:
                continue
            seq_s, chunk, session = labels[0], labels[1], labels[2]
            if not seq_s.isdigit():
                continue
            sessions[session][int(seq_s)] = chunk
    return sessions


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("logfile")
    ap.add_argument("--zone", default=os.environ.get("TUNNEL_ZONE", "tunnel.lab"))
    ap.add_argument("--out", default="/var/lib/exfil-lab/dns")
    args = ap.parse_args()

    sessions = parse(args.logfile, args.zone)
    if not sessions:
        print("Khong tim thay truy van tunneling nao.")
        return 1

    os.makedirs(args.out, exist_ok=True)
    for session, parts in sessions.items():
        joined = "".join(parts[k] for k in sorted(parts))
        try:
            data = b32_decode(joined)
        except Exception as exc:  # noqa: BLE001
            print(f"session={session}: giai ma that bai ({exc})")
            continue
        digest = hashlib.sha256(data).hexdigest()
        out_path = os.path.join(args.out, f"{session}.bin")
        with open(out_path, "wb") as f:
            f.write(data)
        print(f"session={session} doan={len(parts)} bytes={len(data)} "
              f"sha256={digest} -> {out_path}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
