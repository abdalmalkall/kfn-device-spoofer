#!/usr/bin/env python3
"""Exercise the production URLSession delegate against a local Range server."""
import hashlib
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path
import subprocess
import sys
import tempfile
import threading
import time
import unittest

MIB = 1024 * 1024
SIZE = 64 * MIB
BLOCK = b"\x00" * (64 * 1024)
MAGIC = b"QFI\xfb"
hash_value = hashlib.sha256(MAGIC + BLOCK[len(MAGIC):])
for _ in range(SIZE // len(BLOCK) - 1):
    hash_value.update(BLOCK)
DIGEST = hash_value.hexdigest()


class Handler(BaseHTTPRequestHandler):
    protocol_version = "HTTP/1.1"

    def do_GET(self):
        if self.path == "/redirect":
            self.send_response(302)
            self.send_header("Location", "/image")
            self.send_header("Content-Length", "0")
            self.end_headers()
            return
        start = self.headers.get("Range")
        self.server.requests.append((start, self.headers.get("If-Range")))
        offset = int(start[6:-1]) if start else 0
        mode = self.server.mode
        if mode == "reject-range" and start:
            self.send_error(416)
            return
        if mode == "ignore-range":
            offset = 0
        self.send_response(206 if offset else 200)
        tag = '"v2"' if mode == "changed-validator" and offset else '"v1"'
        self.send_header("Last-Modified" if mode in ("last-modified", "last-modified-interrupt") else "ETag",
                         "Wed, 09 Dec 2026 12:00:00 GMT" if mode in ("last-modified", "last-modified-interrupt") else tag)
        self.send_header("Content-Length", str(SIZE - offset))
        if offset:
            range_start = offset + (1 if mode == "malformed-range" else 0)
            self.send_header("Content-Range", f"bytes {range_start}-{SIZE - 1}/{SIZE}")
        interrupted = mode in ("interrupt", "last-modified-interrupt")
        if interrupted:
            self.send_header("Connection", "close")
        self.end_headers()
        limit = min(offset + MIB, SIZE) if interrupted else SIZE
        try:
            for pos in range(offset, limit, len(BLOCK)):
                chunk = MAGIC + BLOCK[len(MAGIC):] if pos == 0 else BLOCK
                self.wfile.write(chunk[:min(len(BLOCK), limit - pos)])
                if mode == "slow" and pos % (4 * MIB) == 0:
                    time.sleep(0.25)
            if interrupted:
                self.wfile.flush()
                time.sleep(0.35)
                self.close_connection = True
        except (BrokenPipeError, ConnectionResetError):
            pass

    def log_message(self, *_):
        pass


class TransferTests(unittest.TestCase):
    def setUp(self):
        self.server = ThreadingHTTPServer(("127.0.0.1", 0), Handler)
        self.server.requests = []
        self.server.mode = "normal"
        self.thread = threading.Thread(target=self.server.serve_forever, daemon=True)
        self.thread.start()
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.addCleanup(self.server.server_close)
        self.addCleanup(self.server.shutdown)
        self.dir = Path(self.temp.name)
        self.partial = self.dir / "system.partial"
        self.installed = self.dir / "system.qcow2"

    def run_transfer(self, mode="normal", *, measure=False):
        cmd = [str(HARNESS), f"http://127.0.0.1:{self.server.server_port}/redirect",
               str(self.dir), str(SIZE), DIGEST, mode]
        if measure:
            timer_args = ["-l"] if sys.platform == "darwin" else [
                "-f", "%e real seconds, %M KiB maximum resident set size"]
            cmd = ["/usr/bin/time", *timer_args, *cmd]
        result = subprocess.run(cmd, check=True, timeout=70, capture_output=True, text=True)
        if measure:
            for line in result.stderr.splitlines():
                if "maximum resident set size" in line or " real " in line:
                    print(f"PROFILE 64 MiB / {line.strip()}", flush=True)
            samples = (self.dir / "samples").read_text().splitlines()
            print(f"PROFILE 64 MiB / {len(samples)} progress callbacks", flush=True)
        return (self.dir / "result").read_text()

    def seed_interrupted(self, mode="interrupt"):
        self.server.mode = mode
        result = self.run_transfer()
        self.assertNotEqual(result, "installed")
        have = self.partial.stat().st_size
        self.assertGreater(have, 0, f"{result} / {self.server.requests} / {(self.dir / 'samples').read_text()}")
        self.assertLess(have, SIZE)
        return have

    def test_interruption_resume_and_single_task(self):
        have = self.seed_interrupted()
        self.server.mode = "normal"
        self.assertEqual(self.run_transfer(measure=True), "installed")
        self.assertEqual(self.server.requests, [(None, None), (f"bytes={have}-", '"v1"')])
        self.assertEqual(self.installed.stat().st_size, SIZE)

    def test_last_modified_can_resume_without_an_etag(self):
        have = self.seed_interrupted("last-modified-interrupt")
        self.server.mode = "last-modified"
        self.assertEqual(self.run_transfer(), "installed")
        self.assertEqual(self.server.requests[-1], (f"bytes={have}-", "Wed, 09 Dec 2026 12:00:00 GMT"))

    def test_range_not_supported_restarts_cleanly(self):
        self.seed_interrupted()
        self.server.mode = "ignore-range"
        self.assertEqual(self.run_transfer(), "installed")
        self.assertEqual(len(self.server.requests), 2)

    def test_changed_validator_bad_range_and_416_restart(self):
        for mode in ("changed-validator", "malformed-range", "reject-range"):
            with self.subTest(mode=mode):
                if self.installed.exists():
                    self.installed.unlink()
                self.seed_interrupted()
                self.server.mode = mode
                self.assertEqual(self.run_transfer(), "installed")
                self.assertEqual(self.server.requests[-1], (None, None))

    def test_corrupt_partial_never_installs(self):
        self.seed_interrupted()
        with self.partial.open("r+b") as file:
            file.seek(128)
            file.write(b"corrupt")
        self.server.mode = "normal"
        self.assertIn("SHA-256 mismatch", self.run_transfer())
        self.assertFalse(self.partial.exists())
        self.assertFalse(self.installed.exists())

    def test_insufficient_disk_preserves_partial(self):
        have = self.seed_interrupted()
        self.assertIn("Insufficient storage", self.run_transfer("low-space"))
        self.assertEqual(self.partial.stat().st_size, have)
        self.assertEqual(len(self.server.requests), 1)

    def test_pause_preserves_bytes(self):
        self.server.mode = "slow"
        self.assertNotEqual(self.run_transfer("pause"), "installed")
        have = self.partial.stat().st_size
        self.assertGreater(have, 0)
        self.server.mode = "normal"
        self.assertEqual(self.run_transfer(), "installed")
        self.assertEqual(self.server.requests[-1], (f"bytes={have}-", '"v1"'))

    def test_install_does_not_replace_existing_file(self):
        self.installed.write_text("existing")
        self.assertNotEqual(self.run_transfer(), "installed")
        self.assertEqual(self.installed.read_text(), "existing")
        self.assertEqual(self.partial.stat().st_size, SIZE)


if __name__ == "__main__":
    HARNESS = Path(sys.argv.pop(1)).resolve()
    unittest.main(verbosity=2)
