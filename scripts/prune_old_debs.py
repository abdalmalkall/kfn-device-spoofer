#!/usr/bin/env python3
"""Remove obsolete .deb files from GitHub Pages after verifying the current APT index.

Only published package versions are retained under docs/debs. The complete Git
history retains old builds, while docs/sources keeps corresponding source archives.
No file is removed unless every current indexed .deb matches its size and SHA256.
"""
from pathlib import Path
import argparse
import hashlib
import re


def prune_old_debs(docs: Path, dry_run: bool = False):
    docs = docs.resolve()
    deb_dir = (docs / "debs").resolve()
    if not deb_dir.is_dir():
        raise SystemExit("Missing docs/debs; refusing to prune")
    packages = docs / "Packages"
    if not packages.is_file():
        raise SystemExit("Missing docs/Packages; refusing to prune")

    keep = set()
    ids = set()
    for block in packages.read_text(encoding="utf-8").strip().split("\n\n"):
        if not block.strip():
            continue
        fields = dict(
            line.split(": ", 1) for line in block.splitlines() if ": " in line
        )
        package = fields.get("Package")
        filename = fields.get("Filename", "")
        if not package or package in ids:
            raise SystemExit(f"Duplicate or invalid package: {package!r}")
        ids.add(package)
        if not re.fullmatch(r"debs/[A-Za-z0-9_.~+-]+\.deb", filename):
            raise SystemExit(f"Unsafe APT filename for {package}: {filename!r}")
        deb = deb_dir / filename.removeprefix("debs/")
        if deb.is_symlink() or not deb.is_file():
            raise SystemExit(f"Missing or unsafe indexed .deb: {filename}")
        size = int(fields.get("Size", "-1"))
        expected_sha = fields.get("SHA256", "")
        if size != deb.stat().st_size or not re.fullmatch("[0-9a-f]{64}", expected_sha):
            raise SystemExit(f"Index size/hash metadata invalid: {filename}")
        digest = hashlib.sha256()
        with deb.open("rb") as input_file:
            for chunk in iter(lambda: input_file.read(1024 * 1024), b""):
                digest.update(chunk)
        if digest.hexdigest() != expected_sha:
            raise SystemExit(f"Checksum mismatch; nothing removed: {filename}")
        keep.add(deb.name)

    expected = {"com.kfn.droid", "com.roboa.ios26spoofer", "com.kfn.gemini"}
    expected.update(f"com.kfn.droid.runtime{i}" for i in range(1, 5))
    if ids != expected:
        raise SystemExit(f"Unexpected package set; nothing removed: {sorted(ids)}")

    candidates = sorted(deb_dir.glob("*.deb"))
    if any(p.is_symlink() for p in candidates):
        raise SystemExit("Symlink found in deb directory; refusing to prune")
    old = [p for p in candidates if p.name not in keep]
    total = sum(p.stat().st_size for p in old)
    print(f"APT retention: {len(keep)} current packages, "
          f"{len(old)} obsolete packages, {total} bytes to reclaim")
    if not dry_run:
        for path in old:
            path.unlink()
    return len(old), total


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--docs", type=Path,
                        default=Path(__file__).resolve().parents[1] / "docs")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args()
    prune_old_debs(args.docs, args.dry_run)
