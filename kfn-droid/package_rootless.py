#!/usr/bin/env python3
"""Build rootless KFN Droid .deb packages from the pinned, verified Husk IPA.

The app is split into small dependency packages so every blob fits GitHub's
100 MB file limit; Sileo installs them together as one application.
Requires macOS codesign, dpkg-deb and the original upstream license.
"""
import argparse
import hashlib
import os
import plistlib
import shutil
import stat
import subprocess
import tempfile
import zipfile
from pathlib import Path

APP_ID = "com.kfn.droid"
APP_NAME = "KFN Droid"
VERSION = "0.1.0~alpha1"
ARCH = "iphoneos-arm64"
HUSK_34_SHA256 = "3907f099d91411c24d703d825276102d2ba213c628cd6701fb977c25fe398fab"
MAX_SIZE = 95000000
# Conservative per-group budget based on the IPA's existing compressed sizes.
BUDGET = 48000000


def run(*args):
    subprocess.run(args, check=True)


def sha256(path):
    h = hashlib.sha256()
    with open(path, "rb") as f:
        for block in iter(lambda: f.read(1024 * 1024), b""):
            h.update(block)
    return h.hexdigest()


def check_ipa(ipa, allow_unverified):
    if not ipa.is_file():
        raise SystemExit(f"IPA not found: {ipa}")
    digest = sha256(ipa)
    if not allow_unverified and digest != HUSK_34_SHA256:
        raise SystemExit("Refusing unrecognized Husk IPA: SHA256 mismatch")
    print("IPA SHA256:", digest)


def sign_app(app, entitlements):
    if not shutil.which("codesign"):
        raise SystemExit("macOS codesign is required to re-sign the branded .app")
    # Sign from the inside out; do not overwrite binaries or change SDK minimums.
    for f in sorted(app.rglob("*.dylib"), key=lambda p: len(p.parts), reverse=True):
        run("codesign", "--force", "--sign", "-", "--timestamp=none", str(f))
    for suffix in ("*.framework", "*.appex"):
        for f in sorted(app.rglob(suffix), key=lambda p: len(p.parts), reverse=True):
            if f.is_dir():
                run("codesign", "--force", "--sign", "-", "--timestamp=none", str(f))
    run("codesign", "--force", "--sign", "-", "--timestamp=none",
        "--entitlements", str(entitlements), str(app))
    run("codesign", "--verify", "--deep", "--strict", str(app))


def branding(app):
    info_file = app / "Info.plist"
    with info_file.open("rb") as f:
        info = plistlib.load(f)
    original_id = info["CFBundleIdentifier"]
    info["CFBundleDisplayName"] = APP_NAME
    info["CFBundleName"] = APP_NAME
    info["CFBundleIdentifier"] = APP_ID
    locales = list(info.get("CFBundleLocalizations", ["en"]))
    if "ar" not in locales:
        locales.append("ar")
    info["CFBundleLocalizations"] = locales
    for entry in info.get("CFBundleURLTypes", []):
        schemes = entry.get("CFBundleURLSchemes", [])
        if "husk" in schemes and "kfndroid" not in schemes:
            schemes.append("kfndroid")
        entry["CFBundleURLName"] = APP_ID
    with info_file.open("wb") as f:
        plistlib.dump(info, f)

    # Extension IDs must be prefixed by the host app's new bundle ID.
    for ext in (app / "PlugIns").glob("*.appex"):
        plist = ext / "Info.plist"
        if not plist.exists():
            continue
        with plist.open("rb") as f:
            data = plistlib.load(f)
        old = data.get("CFBundleIdentifier", "")
        if old.startswith(original_id + "."):
            data["CFBundleIdentifier"] = APP_ID + old[len(original_id):]
            with plist.open("wb") as f:
                plistlib.dump(data, f)


def write_control(folder, package, name, description, dependencies="", recommends=""):
    debian = folder / "DEBIAN"
    debian.mkdir(parents=True, exist_ok=True)
    lines = [
        f"Package: {package}", f"Name: {name}", f"Version: {VERSION}",
        f"Architecture: {ARCH}", "Section: Applications",
        "Maintainer: KFN", "Author: KFN (based on Husk by Leviidev)",
        "Homepage: https://github.com/Leviidev/Husk",
        f"Description: {description}",
    ]
    if dependencies:
        lines.append(f"Depends: {dependencies}")
    if recommends:
        lines.append(f"Recommends: {recommends}")
    (debian / "control").write_text("\n".join(lines) + "\n", encoding="utf-8")


def install_scripts(stage):
    debian = stage / "DEBIAN"
    postinst = """#!/bin/sh
set -e
if command -v uicache >/dev/null 2>&1; then
    uicache -p /var/jb/Applications/KFNDroid.app || uicache -a || true
fi
exit 0
"""
    postrm = """#!/bin/sh
set -e
if command -v uicache >/dev/null 2>&1; then
    uicache -u /var/jb/Applications/KFNDroid.app || uicache -a || true
fi
exit 0
"""
    for name, data in (("postinst", postinst), ("postrm", postrm)):
        p = debian / name
        p.write_text(data)
        p.chmod(0o755)


def emit(stage, output, package):
    deb = output / f"{package}_{VERSION}_{ARCH}.deb"
    run("dpkg-deb", "--root-owner-group", "-Zgzip", "--build", str(stage), str(deb))
    size = deb.stat().st_size
    print(f"{deb.name}: {size} bytes")
    if size > MAX_SIZE:
        deb.unlink()
        raise SystemExit(f"Package {package} exceeds GitHub 95 MB safety limit")
    got = subprocess.check_output(["dpkg-deb", "-f", str(deb), "Package"], text=True).strip()
    if got != package:
        raise SystemExit("dpkg control package mismatch")
    return deb


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--entitlements", type=Path, required=True)
    parser.add_argument("--license", type=Path, required=True)
    parser.add_argument("--allow-unverified", action="store_true",
                        help="Local testing only; CI must never use this.")
    parser.add_argument("--skip-sign", action="store_true",
                        help="Local test fixtures only; CI must never use this.")
    args = parser.parse_args()
    if args.skip_sign and not args.allow_unverified:
        raise SystemExit("--skip-sign is for unverified local test fixtures only")
    check_ipa(args.ipa, args.allow_unverified)
    args.out.mkdir(parents=True, exist_ok=True)

    with tempfile.TemporaryDirectory(prefix="kfn-droid-") as td:
        temp = Path(td)
        payload = temp / "extracted"
        with zipfile.ZipFile(args.ipa) as z:
            names = [n for n in z.namelist() if n.startswith("Payload/") and ".app/" in n]
            roots = sorted({n.split(".app/", 1)[0] + ".app" for n in names})
            if len(roots) != 1:
                raise SystemExit(f"Expected one app bundle, got: {roots}")
            root = roots[0]
            compressed = {}
            for member in z.infolist():
                if not member.filename.startswith(root + "/") or member.is_dir():
                    continue
                # Fixed upstream checksum is required; still disallow zip traversal.
                relative = member.filename[len(root) + 1:]
                if not relative or ".." in Path(relative).parts:
                    raise SystemExit("Unsafe IPA member path")
                target = payload / "KFNDroid.app" / relative
                target.parent.mkdir(parents=True, exist_ok=True)
                with z.open(member) as src, target.open("wb") as dest:
                    shutil.copyfileobj(src, dest)
                unix_mode = (member.external_attr >> 16) & 0o7777
                if unix_mode:
                    target.chmod(unix_mode)
                compressed[relative] = member.compress_size
        app = payload / "KFNDroid.app"
        branding(app)
        if not args.skip_sign:
            sign_app(app, args.entitlements)
        with (app / "Info.plist").open("rb") as f:
            info = plistlib.load(f)
        executable = app / info.get("CFBundleExecutable", "")
        if not executable.is_file():
            raise SystemExit("Missing Husk executable in packaged app")

        # Keep the main executable, metadata, and directories in the visible
        # package. Split all other actual files into dependencies at ~48 MB.
        base = ["Info.plist", info["CFBundleExecutable"]]
        groups = [[]]
        weights = [0]
        for file in sorted(app.rglob("*")):
            if not file.is_file():
                continue
            rel = str(file.relative_to(app))
            if rel in base:
                continue
            weight = compressed.get(rel, max(4096, file.stat().st_size))
            if weights[-1] + weight > BUDGET and groups[-1]:
                groups.append([])
                weights.append(0)
            groups[-1].append(rel)
            weights[-1] += weight
        if groups == [[]]:
            groups = []
        runtime_names = [f"{APP_ID}.runtime{i}" for i in range(1, len(groups) + 1)]
        stages = []
        for i, files in enumerate([base] + groups):
            package = APP_ID if i == 0 else runtime_names[i - 1]
            stage = temp / f"stage-{i}"
            dest = stage / "var/jb/Applications/KFNDroid.app"
            dest.mkdir(parents=True, exist_ok=True)
            for rel in files:
                source = app / rel
                target = dest / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
            if i == 0:
                requires = "firmware (>= 15.5)"
                if runtime_names:
                    requires += ", " + ", ".join(
                        f"{name} (= {VERSION})" for name in runtime_names)
                write_control(stage, package, APP_NAME,
                              "Android APK runner for rootless iOS; GPL fork based on Husk. Experimental.",
                              dependencies=requires,
                              recommends="ai.akemi.appsyncunified")
                install_scripts(stage)
                notice = stage / "var/jb/usr/share/doc/kfn-droid"
                notice.mkdir(parents=True, exist_ok=True)
                shutil.copy2(args.license, notice / "LICENSE")
                (notice / "SOURCE").write_text(
                    "Husk source: https://github.com/Leviidev/Husk/tree/3.4\n"
                    "KFN branding / packager: "
                    "https://github.com/abdalmalkall/kfn-device-spoofer/tree/main/kfn-droid\n"
                    "License: GPL-2.0-or-later; bundled libraries retain their own notices.\n")
            else:
                write_control(stage, package, APP_NAME + " runtime",
                              "Required files for the KFN Droid Android compatibility runtime.")
            stages.append((stage, package))
        packages = [emit(stage, args.out, package) for stage, package in stages]
        for p in packages:
            print("SHA256", p.name, sha256(p))
        print(f"KFN Droid prepared in {len(packages)} independently installable .deb parts")


if __name__ == "__main__":
    main()
