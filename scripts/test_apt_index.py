#!/usr/bin/env python3
"""Check published Sileo/APT metadata after scripts/update_apt.py runs."""
import bz2
import gzip
import hashlib
import re
import subprocess
from datetime import datetime, timedelta, timezone
from email.utils import parsedate_to_datetime
from pathlib import Path

DOCS = Path(__file__).resolve().parents[1] / "docs"
PACKAGES = DOCS / "Packages"
REQUIRED = {"com.roboa.ios26spoofer", "com.kfn.droid", "com.kfn.gemini"}
REQUIRED.update(f"com.kfn.droid.runtime{i}" for i in range(1, 5))


def fail(message):
    raise SystemExit("KFN APT verification failed: " + message)


def parse_packages():
    data = PACKAGES.read_bytes()
    if gzip.decompress((DOCS / "Packages.gz").read_bytes()) != data:
        fail("Packages.gz is inconsistent with Packages")
    if bz2.decompress((DOCS / "Packages.bz2").read_bytes()) != data:
        fail("Packages.bz2 is inconsistent with Packages")
    packages = {}
    for block in data.decode("utf-8").strip().split("\n\n"):
        if not block.strip():
            continue
        fields = dict(line.split(": ", 1) for line in block.splitlines() if ": " in line)
        identifier = fields.get("Package")
        if not identifier or identifier in packages:
            fail("empty/duplicate package entry: " + repr(identifier))
        packages[identifier] = fields
    if set(packages) != REQUIRED:
        fail(f"unexpected package set; missing={sorted(REQUIRED-set(packages))}, extras={sorted(set(packages)-REQUIRED)}")
    return packages


def check_release():
    release = (DOCS / "Release").read_text(encoding="utf-8")
    date_line = re.search(r"(?m)^Date: (.+)$", release)
    if not date_line:
        fail("Release is missing Date")
    published_at = parsedate_to_datetime(date_line.group(1))
    if not datetime.now(timezone.utc) - timedelta(days=2) <= published_at <= datetime.now(timezone.utc) + timedelta(minutes=5):
        fail("Release Date is stale or in the future")
    checksum_block = release.split("SHA256:\n", 1)
    if len(checksum_block) != 2:
        fail("Release is missing SHA256")
    entries = {}
    for line in checksum_block[1].splitlines():
        if not line.startswith(" "):
            break
        parts = line.split()
        if len(parts) != 3:
            fail("invalid Release checksum line")
        digest, size, filename = parts
        entries[filename] = (digest, int(size))
    if set(entries) != {"Packages", "Packages.gz", "Packages.bz2"}:
        fail("unexpected or missing Release checksum targets")
    for filename, (digest, size) in entries.items():
        path = DOCS / filename
        content = path.read_bytes()
        if len(content) != size or hashlib.sha256(content).hexdigest() != digest:
            fail("Release checksum mismatch: " + filename)


def check_payloads(packages):
    droid_version = packages["com.kfn.droid"]["Version"]
    for i in range(1, 5):
        identity = f"com.kfn.droid.runtime{i}"
        if packages[identity]["Version"] != droid_version:
            fail(f"{identity} does not match KFN Droid version {droid_version}")
        expected_dependency = f"{identity} (= {droid_version})"
        if expected_dependency not in packages["com.kfn.droid"].get("Depends", ""):
            fail(f"missing exact runtime dependency: {expected_dependency}")
    for identity, fields in packages.items():
        filename = fields.get("Filename", "")
        path = (DOCS / filename).resolve()
        if not path.is_relative_to((DOCS / "debs").resolve()) or not path.is_file():
            fail(f"{identity}: package path missing or outside debs")
        if int(fields["Size"]) != path.stat().st_size:
            fail(f"{identity}: package size mismatch")
        digest = hashlib.sha256()
        with path.open("rb") as f:
            for chunk in iter(lambda: f.read(1024 * 1024), b""):
                digest.update(chunk)
        if digest.hexdigest() != fields.get("SHA256"):
            fail(f"{identity}: Debian package SHA256 mismatch")
        control = subprocess.check_output(
            ["dpkg-deb", "-f", str(path), "Package", "Version", "Architecture"], text=True
        ).splitlines()
        expected = [f"Package: {identity}", f"Version: {fields['Version']}",
                    "Architecture: iphoneos-arm64"]
        if control != expected:
            fail(f"{identity}: package control differs from APT index")


if __name__ == "__main__":
    packages = parse_packages()
    check_release()
    check_payloads(packages)
    print("KFN APT index verified: seven current packages, matching runtimes, archives and Release checksums.")
