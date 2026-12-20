#!/usr/bin/env python3
"""Regenerate Sileo/Zebra APT metadata from actual .deb files only."""
from pathlib import Path
from datetime import datetime, timezone
from email.utils import format_datetime
import bz2
import gzip
import hashlib
import re
import subprocess

root = Path(__file__).resolve().parents[1]
docs = root / "docs"
debs = sorted((docs / "debs").glob("*.deb"))
if not debs:
    raise SystemExit("No .deb packages found; refusing to publish an empty repo.")

for deb in debs:
    subprocess.run(["dpkg-deb", "--info", str(deb)], check=True, stdout=subprocess.DEVNULL)
    pkg = subprocess.check_output(["dpkg-deb", "-f", str(deb), "Package"], text=True).strip()
    arch = subprocess.check_output(["dpkg-deb", "-f", str(deb), "Architecture"], text=True).strip()
    supported = (
        pkg == "com.roboa.ios26spoofer"
        or pkg == "com.kfn.gemini"
        or pkg == "com.kfn.droid"
        or re.fullmatch(r"com\.kfn\.droid\.runtime[1-9][0-9]*", pkg) is not None
    )
    if not supported or arch != "iphoneos-arm64":
        raise SystemExit(f"Unexpected package or architecture: {deb.name} ({pkg}, {arch})")

# Sileo/APT should see one current candidate per package. Published old .debs
# are pruned separately after index verification to keep GitHub Pages below 1 GB.
# Historical builds remain recoverable from Git history.
# dpkg-scanpackages without -m selects the highest Debian version itself.
raw = subprocess.check_output(
    ["dpkg-scanpackages", "debs", "/dev/null"], cwd=docs
).decode("utf-8")
base = "https://abdalmalkall.github.io/kfn-device-spoofer/"
out = []
for stanza in raw.strip().split("\n\n"):
    if not stanza.strip():
        continue
    stanza = re.sub(r"(?m)^(Icon|Depiction):.*\n?", "", stanza)
    is_droid = re.search(r"(?m)^Package: com\.kfn\.droid(?:\.runtime[0-9]+)?$", stanza) is not None
    depiction = "kfn-droid.html" if is_droid else "depiction.html"
    out.append(stanza + f"\nIcon: {base}CydiaIcon.png\nDepiction: {base}{depiction}")
packages = ("\n\n".join(out) + "\n\n").encode("utf-8")
(docs / "Packages").write_bytes(packages)
(docs / "Packages.gz").write_bytes(gzip.compress(packages, mtime=0))
(docs / "Packages.bz2").write_bytes(bz2.compress(packages))
version = subprocess.check_output(
    ["dpkg-deb", "-f", str(debs[-1]), "Version"], text=True
).strip()
candidate = root / "source" / "control"
if candidate.exists():
    match = re.search(r"(?m)^Version:\s*(\S+)", candidate.read_text())
    if match and any(match.group(1) in f.name for f in debs):
        version = match.group(1)
release = (
    "Origin: KFN Device Spoofer\n"
    "Label: KFN Device Spoofer\n"
    "Suite: stable\n"
    "Codename: ios\n"
    f"Version: {version}\n"
    "Architectures: iphoneos-arm64\n"
    "Components: main\n"
    "Description: KFN device labels and Arabic customizable Lock Screen for rootless iOS\n"
    f"Date: {format_datetime(datetime.now(timezone.utc))}\n"
)
names = ["Packages", "Packages.gz", "Packages.bz2"]
for algo, heading in [("md5", "MD5Sum"), ("sha256", "SHA256")]:
    release += heading + ":\n"
    for name in names:
        data = (docs / name).read_bytes()
        release += f" {hashlib.new(algo, data).hexdigest()} {len(data):>16} {name}\n"
(docs / "Release").write_text(release)
print("APT metadata regenerated for:", ", ".join(p.name for p in debs))
