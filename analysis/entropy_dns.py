#!/usr/bin/env python3
"""Phat hien DNS tunneling tu Zeek dns.log (chay tren Gateway/Kali hoac offline).

NGUON DU LIEU THU HAI, doc lap voi pcap: analysis/scripts/compute_metrics.py tinh
entropy tu PCAP (qua tshark); file nay tinh tu LOG (Zeek dns.log). Dung CHUNG mot
cong thuc Shannon nen hai nguon doi chieu truc tiep duoc (methodology.md muc 7:
khong ket luan chi dua vao mot cong cu/interface).

Voi moi truy van: entropy va do dai ten truy van. Gom theo dia chi NGUON
(id.orig_h) de track_by_src giong luat Suricata, roi gan co nghi van khi
entropy trung binh hoac do dai vuot nguong.

  python3 analysis/entropy_dns.py /opt/zeek/logs/current/dns.log
  python3 analysis/entropy_dns.py dns.log --zone tunnel.lab --csv analysis/metrics/dns_entropy.csv
  python3 analysis/entropy_dns.py dns.log --by query        # liet ke tung truy van

Zeek ghi JSON (local.zeek: use_json=T). Van doc duoc dns.log dang TSV neu can.
Chi dung thu vien chuan cua Python.
"""
import argparse
import csv
import json
import math
import os
import sys
from collections import defaultdict


def shannon(s: str) -> float:
    """Shannon entropy tren tap ky tu - GIONG compute_metrics.shannon (bo dau '.')."""
    s = s.replace(".", "")
    if not s:
        return 0.0
    freq = {c: s.count(c) for c in set(s)}
    n = len(s)
    return -sum((c / n) * math.log2(c / n) for c in freq.values())


def iter_records(path):
    """Sinh (query, src, qtype) tu mot dns.log Zeek (JSON hoac TSV).

    Chi lay ban ghi CO truong 'query'. Phan hoi khong co query se bi bo qua.
    """
    tsv_cols = None
    fmt = None  # "json" | "tsv", quyet dinh o dong du lieu dau tien
    with open(path, errors="ignore") as fh:
        for raw in fh:
            line = raw.rstrip("\n")
            if not line.strip():
                continue
            if line.startswith("#"):                 # dong tieu de cua TSV
                if line.startswith("#fields"):
                    tsv_cols = line.split("\t")[1:]
                    fmt = "tsv"
                continue
            if fmt is None:
                fmt = "json" if line.lstrip().startswith("{") else "tsv"

            if fmt == "json":
                try:
                    obj = json.loads(line)
                except json.JSONDecodeError:
                    continue
                q = obj.get("query")
                if not q:
                    continue
                yield q, obj.get("id.orig_h", "?"), obj.get("qtype_name", "?")
            else:
                if tsv_cols is None:
                    continue
                row = dict(zip(tsv_cols, line.split("\t")))
                q = row.get("query")
                if not q or q == "-":
                    continue
                yield q, row.get("id.orig_h", "?"), row.get("qtype_name", "?")


def main():
    ap = argparse.ArgumentParser(description="Entropy/do dai DNS tu Zeek dns.log")
    ap.add_argument("logs", nargs="+", help="mot hoac nhieu dns.log")
    ap.add_argument("--zone", default=os.environ.get("TUNNEL_ZONE", "tunnel.lab"),
                    help="chi tinh cho truy van thuoc zone nay (de trong = tat ca)")
    ap.add_argument("--all-zones", action="store_true",
                    help="tinh cho MOI truy van, khong loc theo zone")
    ap.add_argument("--ent-threshold", type=float, default=3.8,
                    help="nguong entropy trung binh de gan co nghi van (mac dinh 3.8)")
    ap.add_argument("--len-threshold", type=float, default=40.0,
                    help="nguong do dai ten trung binh (mac dinh 40)")
    ap.add_argument("--by", choices=["src", "query"], default="src",
                    help="gom theo nguon (mac dinh) hoac liet ke tung truy van")
    ap.add_argument("--csv", help="ghi ket qua ra CSV")
    args = ap.parse_args()

    suffix = None if args.all_zones else "." + args.zone.lower().rstrip(".")

    # { src: [ (query, ent, qlen, qtype), ... ] }
    by_src = defaultdict(list)
    query_rows = []
    total = kept = 0
    for path in args.logs:
        if not os.path.isfile(path):
            print(f"Bo qua (khong thay): {path}", file=sys.stderr)
            continue
        for query, src, qtype in iter_records(path):
            total += 1
            qn = query.lower().rstrip(".")
            if suffix and not qn.endswith(suffix):
                continue
            kept += 1
            ent = shannon(qn)
            qlen = len(qn)
            by_src[src].append((qn, ent, qlen, qtype))
            query_rows.append({"src": src, "query": qn, "entropy": round(ent, 2),
                               "qlen": qlen, "qtype": qtype})

    if kept == 0:
        scope = "moi zone" if args.all_zones else f"zone {args.zone}"
        print(f"Khong co truy van nao ({scope}) trong {total} ban ghi doc duoc.")
        return 1

    if args.by == "query":
        print(f"{'src':<16}{'ent':>6}{'qlen':>6}{'qtype':>6}  query")
        for r in query_rows:
            print(f"{r['src']:<16}{r['entropy']:>6}{r['qlen']:>6}{r['qtype']:>6}  {r['query'][:70]}")
        rows_out = query_rows
        cols = ["src", "query", "entropy", "qlen", "qtype"]
    else:
        rows_out = []
        print(f"{'src':<16}{'n_qry':>6}{'ent_tb':>7}{'ent_max':>8}{'len_tb':>7}{'len_max':>8}  nghi_van")
        for src, recs in sorted(by_src.items(), key=lambda kv: -len(kv[1])):
            n = len(recs)
            ents = [e for _, e, _, _ in recs]
            lens = [l for _, _, l, _ in recs]
            ent_tb = sum(ents) / n
            len_tb = sum(lens) / n
            suspect = ent_tb >= args.ent_threshold or len_tb >= args.len_threshold
            flag = "CO" if suspect else "-"
            print(f"{src:<16}{n:>6}{ent_tb:>7.2f}{max(ents):>8.2f}"
                  f"{len_tb:>7.1f}{max(lens):>8}  {flag}")
            rows_out.append({"src": src, "n_queries": n,
                             "entropy_avg": round(ent_tb, 2), "entropy_max": round(max(ents), 2),
                             "qlen_avg": round(len_tb, 1), "qlen_max": max(lens),
                             "suspect": int(suspect)})
        cols = ["src", "n_queries", "entropy_avg", "entropy_max",
                "qlen_avg", "qlen_max", "suspect"]
        print(f"\nNguong: entropy_tb >= {args.ent_threshold} HOAC do_dai_tb >= {args.len_threshold}"
              f"  -> gan co nghi van (track by_src).")
        print("Doi chieu cot entropy voi dns_entropy_avg tu compute_metrics.py (nguon pcap).")

    if args.csv:
        os.makedirs(os.path.dirname(os.path.abspath(args.csv)), exist_ok=True)
        with open(args.csv, "w", newline="") as fh:
            w = csv.DictWriter(fh, fieldnames=cols)
            w.writeheader()
            w.writerows(rows_out)
        print(f"\nDa ghi CSV: {args.csv}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
