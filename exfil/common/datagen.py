#!/usr/bin/env python3
"""Sinh du lieu tong hop cho lab (chay tren Victim).

Tao ~SYNTH_SIZE_KB ban ghi gia (ho ten, email, so the GIA, mat khau da bam) va
manifest.sha256 de doi chieu "du lieu lot qua" o External. KHONG chua du lieu that.
"""
import argparse
import hashlib
import os
import random
import string

from exfil_lib import DATA_DIR, PAYLOAD, MANIFEST, load_env

FIRST = ["An", "Binh", "Chi", "Dung", "Giang", "Hoa", "Khoi", "Lan", "Minh", "Nam"]
LAST = ["Nguyen", "Tran", "Le", "Pham", "Hoang", "Vu", "Dang", "Bui", "Do", "Ho"]


def fake_record(i: int) -> str:
    name = f"{random.choice(LAST)} {random.choice(FIRST)}"
    email = f"user{i:05d}@lab.invalid"
    # So the GIA 16 chu so (khong phai so the that), chi de do kich thuoc/entropy.
    card = "".join(random.choice(string.digits) for _ in range(16))
    pw_hash = hashlib.sha256(f"lab-secret-{i}".encode()).hexdigest()
    return f"{i:05d}|{name}|{email}|{card}|{pw_hash}"


def main():
    env = load_env()
    ap = argparse.ArgumentParser(description="Sinh du lieu tong hop cho lab")
    ap.add_argument("--size-kb", type=int, default=None,
                    help="kich thuoc payload (KB); ghi de SYNTH_SIZE_KB - dung cho sweep nhieu kich thuoc")
    ap.add_argument("--records", type=int, default=None,
                    help="gioi han so ban ghi; ghi de SYNTH_RECORD_COUNT")
    args = ap.parse_args()

    size_kb = args.size_kb if args.size_kb is not None else int(env.get("SYNTH_SIZE_KB", "1024"))
    count = args.records if args.records is not None else int(env.get("SYNTH_RECORD_COUNT", "4000"))
    target = size_kb * 1024

    os.makedirs(DATA_DIR, exist_ok=True)
    lines, total, i = [], 0, 0
    while total < target and i < count * 10:
        rec = fake_record(i) + "\n"
        lines.append(rec)
        total += len(rec.encode())
        i += 1
    data = "".join(lines).encode()

    with open(PAYLOAD, "wb") as fh:
        fh.write(data)
    digest = hashlib.sha256(data).hexdigest()
    with open(MANIFEST, "w") as fh:
        fh.write(f"{digest}  payload.bin\n")

    print(f"Da sinh {PAYLOAD}: {len(data)} bytes, {i} ban ghi")
    print(f"SHA-256: {digest}")
    print(f"Manifest: {MANIFEST}")


if __name__ == "__main__":
    main()
