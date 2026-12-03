#!/usr/bin/env python3
"""HTTP receiver cua ben nhan (External Server) - testbed Data Exfiltration.

Nhan du lieu exfil qua HTTP POST va tai dung theo phien, so khop SHA-256.
Ho tro ca ba vi tri giau du lieu cua Kenh 1:
  - request body (mac dinh)
  - header  X-Exfil-Data (base64)
  - cookie  exfil=<base64>

Header dieu khien (do client exfil/http dat):
  X-Exfil-Session : id phien (moi lan truyen mot id)
  X-Exfil-Seq     : so thu tu doan (de rap dung dung thu tu)
  X-Exfil-Final   : "1" o doan cuoi -> rap file + tinh sha256
  X-Exfil-Sha256  : (tuy chon) hash goc do client gui de doi chieu ngay

Chi dung trong lab co lap. Khong xac thuc, khong gioi han - day la phia "ke nhan".
"""
import base64
import hashlib
import http.server
import json
import os
import socketserver
import sys
from datetime import datetime

OUT_DIR = os.environ.get("EXFIL_HTTP_DIR", "/var/lib/exfil-lab/http")
LOG_PATH = os.environ.get("EXFIL_HTTP_LOG", "/var/log/exfil-lab/http-receiver.log")
PORT = int(os.environ.get("HTTP_RECEIVER_PORT", "8080"))

# { session_id: { seq(int): bytes } }
_buffers: dict = {}


def _log(msg: str) -> None:
    line = f"{datetime.now().isoformat(timespec='seconds')} {msg}"
    print(line, flush=True)
    try:
        with open(LOG_PATH, "a") as fh:
            fh.write(line + "\n")
    except OSError:
        pass


def _extract(handler) -> bytes:
    """Lay du lieu tu body, header hoac cookie theo thu tu uu tien."""
    length = int(handler.headers.get("Content-Length", "0") or "0")
    body = handler.rfile.read(length) if length else b""
    if body:
        return body
    hdr = handler.headers.get("X-Exfil-Data")
    if hdr:
        return base64.b64decode(hdr)
    cookie = handler.headers.get("Cookie", "")
    for part in cookie.split(";"):
        part = part.strip()
        if part.startswith("exfil="):
            return base64.b64decode(part[len("exfil="):])
    return b""


class Handler(http.server.BaseHTTPRequestHandler):
    server_version = "ExfilLabReceiver/1.0"

    def log_message(self, *args):  # tat log mac dinh (tu ghi ben duoi)
        return

    def _reply(self, code=200, payload=None):
        body = json.dumps(payload or {"status": "ok"}).encode()
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def do_GET(self):
        # /health de kiem tra dich vu
        self._reply(200, {"status": "up", "sessions": list(_buffers)})

    def do_POST(self):
        session = self.headers.get("X-Exfil-Session", "default")
        seq = int(self.headers.get("X-Exfil-Seq", "0") or "0")
        final = self.headers.get("X-Exfil-Final", "0") == "1"
        client_hash = self.headers.get("X-Exfil-Sha256")
        data = _extract(self)

        _buffers.setdefault(session, {})[seq] = data
        _log(f"POST session={session} seq={seq} bytes={len(data)} final={final} "
             f"from={self.client_address[0]}")

        if not final:
            self._reply(200, {"status": "chunk", "seq": seq, "bytes": len(data)})
            return

        # Rap dung theo thu tu seq va so khop hash
        os.makedirs(OUT_DIR, exist_ok=True)
        chunks = _buffers.pop(session, {})
        assembled = b"".join(chunks[k] for k in sorted(chunks))
        out_path = os.path.join(OUT_DIR, f"{session}.bin")
        with open(out_path, "wb") as fh:
            fh.write(assembled)
        digest = hashlib.sha256(assembled).hexdigest()
        with open(out_path + ".sha256", "w") as fh:
            fh.write(digest + "\n")
        match = (client_hash == digest) if client_hash else None
        _log(f"ASSEMBLED session={session} bytes={len(assembled)} "
             f"sha256={digest} match={match} -> {out_path}")
        self._reply(200, {"status": "done", "bytes": len(assembled),
                          "sha256": digest, "match": match})


class ThreadingServer(socketserver.ThreadingMixIn, http.server.HTTPServer):
    daemon_threads = True


def main():
    os.makedirs(OUT_DIR, exist_ok=True)
    srv = ThreadingServer(("0.0.0.0", PORT), Handler)
    _log(f"HTTP receiver listening on 0.0.0.0:{PORT} -> {OUT_DIR}")
    try:
        srv.serve_forever()
    except KeyboardInterrupt:
        pass


if __name__ == "__main__":
    sys.exit(main())
