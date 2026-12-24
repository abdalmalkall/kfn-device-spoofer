#!/usr/bin/env python3
"""Build rootless KFN Droid .deb packages from a pinned Husk 3.4 source build.

The app is split into small dependency packages so every blob fits GitHub's
100 MB file limit; Sileo installs them together as one application.
Requires macOS codesign, dpkg-deb and the original upstream license.
"""
import argparse
import hashlib
import plistlib
import re
import shutil
import stat
import subprocess
import tempfile
import zipfile
from pathlib import Path, PurePosixPath

APP_ID = "com.kfn.droid"
APP_NAME = "KFN Droid"
VERSION = "0.1.0~alpha11"
ARCH = "iphoneos-arm64"
APP_PATH = "var/jb/Applications/KFNDroid.app"
HUSK_34_SHA256 = "3907f099d91411c24d703d825276102d2ba213c628cd6701fb977c25fe398fab"
MAX_SIZE = 95000000
# Conservative per-group budget based on the IPA's existing compressed sizes.
BUDGET = 48000000
IPHONE_X_IOS = (16, 7, 16)
MACHO_MAGIC = {bytes.fromhex(magic) for magic in (
    "feedface", "cefaedfe", "feedfacf", "cffaedfe", "cafebabe", "bebafeca",
    "cafebabf", "bfbafeca",
)}
CONTAINER_REQUIRED = "com.apple.private.security.container-required"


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


def rootless_entitlements(upstream, bundle_id=APP_ID):
    # uicache registers the app outside the user application bundle directory.
    # Explicitly bind the sandbox to the data container for this bundle.
    return {**upstream, CONTAINER_REQUIRED: bundle_id}


def bundle_profiles(app, upstream):
    # uicache binds every bundle in the app to a data container: the host uses
    # an app-data container and each extension uses a PluginKit container.
    # Signing only the host leaves the sandbox unattached to both.
    extensions = sorted((app / "PlugIns").glob("*.appex"),
                        key=lambda p: len(p.parts), reverse=True)
    for bundle in [*extensions, app]:
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        identifier = info["CFBundleIdentifier"]
        profile = rootless_entitlements(upstream, identifier) if bundle == app else {
            CONTAINER_REQUIRED: identifier,
        }
        yield bundle, identifier, profile


def sign_app(app, upstream):
    if not shutil.which("codesign"):
        raise SystemExit("macOS codesign is required to re-sign the branded .app")
    # Sign from the inside out; do not overwrite binaries or change SDK minimums.
    for f in sorted(app.rglob("*.dylib"), key=lambda p: len(p.parts), reverse=True):
        run("codesign", "--force", "--sign", "-", "--timestamp=none", str(f))
    for f in sorted(app.rglob("*.framework"), key=lambda p: len(p.parts), reverse=True):
        if f.is_dir():
            run("codesign", "--force", "--sign", "-", "--timestamp=none", str(f))
    with tempfile.TemporaryDirectory(prefix="kfn-droid-entitlements-") as directory:
        for index, (bundle, identifier, profile) in enumerate(bundle_profiles(app, upstream)):
            path = Path(directory) / f"{index}.plist"
            path.write_bytes(plistlib.dumps(profile))
            run("codesign", "--force", "--sign", "-", "--timestamp=none",
                "--identifier", identifier, "--entitlements", str(path), str(bundle))


def bundle_executables(app):
    for bundle in [app, *sorted((app / "PlugIns").glob("*.appex"))]:
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        name = info["CFBundleExecutable"]
        if not name or name != Path(name).name or name in (".", ".."):
            raise SystemExit(f"Invalid executable name in {bundle}")
        executable = bundle / name
        if not executable.is_file():
            raise SystemExit(f"Missing executable: {executable}")
        yield executable, info


def normalize_permissions(app):
    executables = {path for path, _ in bundle_executables(app)}
    for path in [app, *app.rglob("*")]:
        executable = path.is_dir() or path in executables or path.stat().st_mode & 0o111
        path.chmod(0o755 if executable else 0o644)


def verify_permissions(app):
    for path in [app, *app.rglob("*")]:
        required = 0o005 if path.is_dir() else 0o004
        if path.stat().st_mode & required != required:
            raise SystemExit(f"Unreadable app payload for mobile user: {path.relative_to(app)}")
    for executable, _ in bundle_executables(app):
        if not executable.stat().st_mode & 0o001:
            raise SystemExit(f"Missing execute permission for mobile user: {executable.relative_to(app)}")


def macho_load_commands(output):
    minimum = None
    dependencies = []
    rpaths = []
    platform = None
    for block in re.split(r"(?m)^Load command \d+\s*$", output)[1:]:
        command = re.search(r"(?m)^\s*cmd (LC_\w+)", block).group(1)
        if command == "LC_BUILD_VERSION":
            platform = re.search(r"(?m)^\s*platform (\S+)", block).group(1).lower()
            minimum = re.search(r"(?m)^\s*minos ([\d.]+)", block).group(1)
        elif command == "LC_VERSION_MIN_IPHONEOS":
            platform = "ios"
            minimum = re.search(r"(?m)^\s*version ([\d.]+)", block).group(1)
        elif command in ("LC_LOAD_DYLIB", "LC_LOAD_WEAK_DYLIB",
                         "LC_REEXPORT_DYLIB", "LC_LOAD_UPWARD_DYLIB", "LC_LAZY_LOAD_DYLIB"):
            name = re.search(r"(?m)^\s*name (.+) \(offset", block).group(1)
            dependencies.append((name, command == "LC_LOAD_WEAK_DYLIB"))
        elif command == "LC_RPATH":
            rpaths.append(re.search(r"(?m)^\s*path (.+) \(offset", block).group(1))
    if platform not in ("2", "ios") or minimum is None:
        raise SystemExit("Expected an iOS arm64 Mach-O with a deployment target")
    return os_version(minimum), dependencies, rpaths


def os_version(value):
    return tuple(int(part) for part in (value.split(".") + ["0", "0"])[:3])


def audit_macho(app, otool=("otool",)):
    images = {}
    for path in sorted(app.rglob("*")):
        if not path.is_file() or path.suffix == ".class":
            continue
        with path.open("rb") as source:
            if source.read(4) not in MACHO_MAGIC:
                continue
        output = subprocess.check_output([*otool, "-arch", "arm64", "-l", str(path)], text=True)
        images[path] = macho_load_commands(output)
        minimum, dependencies, _ = images[path]
        local = [name for name, weak in dependencies if not weak and name.startswith("@")]
        mode = stat.S_IMODE(path.stat().st_mode)
        print(f"{path.relative_to(app)}: mode {mode:04o}; arm64 iOS "
              f"{'.'.join(map(str, minimum))}; local loads {local}")

    def expand(value, executable, loader):
        for token, directory in (("@executable_path/", executable.parent),
                                 ("@loader_path/", loader.parent)):
            if value.startswith(token):
                return (directory / value[len(token):]).resolve()
        if value.startswith("/"):
            return Path(value)
        raise SystemExit(f"Unsupported dyld path: {value}")

    def visit(image, executable, target, inherited, ancestors):
        if image in ancestors:
            return
        if image not in images:
            raise SystemExit(f"Missing arm64 iOS Mach-O: {image}")
        minimum, dependencies, rpaths = images[image]
        if minimum > target:
            raise SystemExit(f"{image.relative_to(app)} exceeds the deployment target of {executable.name}")
        search = [expand(rpath, executable, image) for rpath in rpaths] + inherited
        for name, weak in dependencies:
            if name.startswith("@rpath/"):
                candidates = [(p / name[len("@rpath/"):]).resolve() for p in search]
            else:
                candidates = [expand(name, executable, image)]
            for candidate in candidates:
                # Absolute system names are resolved by the device shared cache.
                if name.startswith(("/usr/lib/", "/System/Library/")):
                    break
                if candidate.is_file() and candidate.is_relative_to(app):
                    visit(candidate, executable, target, search, ancestors | {image})
                    break
            else:
                if not weak:
                    raise SystemExit(f"{image.relative_to(app)}: unresolved required load {name}")

    app = app.resolve()
    # Paths from package extraction are absolute. Resolve the keys as well for
    # the standalone audit used on a user-provided extraction.
    images = {path.resolve(): data for path, data in images.items()}
    for index, (executable, info) in enumerate(bundle_executables(app)):
        target = os_version(info["MinimumOSVersion"])
        if index == 0 and target > IPHONE_X_IOS:
            raise SystemExit("Host app requires an iOS version newer than the iPhone X test target")
        visit(executable, executable, target, [], set())


def verify_packages(packages, destination, source_app, entitlements, skip_sign):
    for package in packages:
        run("dpkg-deb", "--extract", str(package), str(destination))
    app = destination / APP_PATH
    verify_permissions(app)
    # A split package must not introduce files that were absent from the
    # staged signed bundle, even if every expected file still checks out.
    expected_files = {path.relative_to(source_app) for path in source_app.rglob("*") if path.is_file()}
    packaged_files = {path.relative_to(app) for path in app.rglob("*") if path.is_file()}
    unexpected = packaged_files - expected_files
    if unexpected:
        raise SystemExit(f"Unexpected packaged file: {sorted(unexpected, key=str)[0]}")
    for source in source_app.rglob("*"):
        if source.is_file():
            relative = source.relative_to(source_app)
            packaged = app / relative
            if not packaged.is_file():
                raise SystemExit(f"Missing packaged file: {relative}")
            if stat.S_IMODE(packaged.stat().st_mode) != stat.S_IMODE(source.stat().st_mode):
                raise SystemExit(f"Packaged file mode changed: {relative}")
            # The split Debian archives must reproduce every original app byte,
            # including non-executable runtime resources not covered by code signing.
            if sha256(packaged) != sha256(source):
                raise SystemExit(f"Packaged file content changed: {relative}")
    if skip_sign:
        return
    audit_macho(app)
    run("codesign", "--verify", "--deep", "--strict", str(app))
    embedded = subprocess.check_output(
        ["codesign", "--display", "--entitlements", "-", "--xml", str(app)]
    )
    if plistlib.loads(embedded) != plistlib.loads(entitlements.read_bytes()):
        raise SystemExit("Packaged app entitlements do not match the signing input")
    identity = subprocess.check_output(
        ["codesign", "--display", "--verbose=2", str(app)],
        stderr=subprocess.STDOUT, text=True,
    )
    if f"Identifier={APP_ID}" not in identity.splitlines():
        raise SystemExit("Packaged CodeDirectory identifier does not match the bundle ID")
    for bundle in sorted((app / "PlugIns").glob("*.appex")):
        info = plistlib.loads((bundle / "Info.plist").read_bytes())
        identifier = info["CFBundleIdentifier"]
        extension = subprocess.check_output(
            ["codesign", "--display", "--entitlements", "-", "--xml", str(bundle)]
        )
        if plistlib.loads(extension) != {CONTAINER_REQUIRED: identifier}:
            raise SystemExit(f"Extension {identifier} is not bound to its data container")
        print(f"Signed extension: {identifier}; required data container: {identifier}")
    print(f"Signed identifier: {APP_ID}; required data container: {APP_ID}")


def ipa_relative_path(relative, mode):
    path = PurePosixPath(relative)
    if (not path.parts or path.is_absolute() or ".." in path.parts
            or "\\" in relative or ":" in relative
            or stat.S_IFMT(mode) not in (0, stat.S_IFREG)):
        raise SystemExit(f"Unsupported IPA member: {relative!r}")
    return path


def branding(app, source_build=False):
    info_file = app / "Info.plist"
    with info_file.open("rb") as f:
        info = plistlib.load(f)
    original_id = info["CFBundleIdentifier"]
    info["CFBundleDisplayName"] = APP_NAME
    info["CFBundleName"] = APP_NAME
    info["CFBundleIdentifier"] = APP_ID
    for entry in info.get("CFBundleURLTypes", []):
        if entry.get("CFBundleURLName") == original_id:
            entry["CFBundleURLName"] = APP_ID
    prefix = original_id + "."
    if "BGTaskSchedulerPermittedIdentifiers" in info:
        info["BGTaskSchedulerPermittedIdentifiers"] = [
            APP_ID + identifier[len(original_id):] if identifier.startswith(prefix) else identifier
            for identifier in info["BGTaskSchedulerPermittedIdentifiers"]
        ]
    with info_file.open("wb") as f:
        if source_build:
            info["HuskBuildCommit"] = "acfd7bc-kfn-" + VERSION.split("~")[-1]
            info.pop("HuskBuildDate", None)
        plistlib.dump(info, f)

    for strings in app.glob("*.lproj/InfoPlist.strings"):
        localized = plistlib.loads(strings.read_bytes())
        localized.update(CFBundleName=APP_NAME, CFBundleDisplayName=APP_NAME)
        strings.write_bytes(plistlib.dumps(localized, fmt=plistlib.FMT_BINARY))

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


def write_control(folder, package, name, description, dependencies=""):
    debian = folder / "DEBIAN"
    debian.mkdir(parents=True, exist_ok=True)
    lines = [
        f"Package: {package}", f"Name: {name}", f"Version: {VERSION}",
        f"Architecture: {ARCH}", "Section: Applications",
        "Maintainer: KFN", "Author: KFN (based on Husk by Leviidev)",
        "Homepage: https://github.com/abdalmalkall/kfn-device-spoofer",
        f"Description: {description}",
    ]
    if dependencies:
        lines.append(f"Depends: {dependencies}")
    (debian / "control").write_text("\n".join(lines) + "\n", encoding="utf-8")


def install_scripts(stage):
    debian = stage / "DEBIAN"
    postinst = """#!/bin/sh
set -e
if [ "$1" = configure ]; then
    /var/jb/usr/bin/uicache -p /var/jb/Applications/KFNDroid.app
    printf '%s\n' 'KFN Droid LaunchServices registration:'
    /var/jb/usr/bin/uicache -i com.kfn.droid ||
        echo "KFN Droid: could not read the LaunchServices record" >&2
fi
"""
    postrm = """#!/bin/sh
set -e
if [ "$1" = remove ] && [ -x /var/jb/usr/bin/uicache ]; then
    /var/jb/usr/bin/uicache -u /var/jb/Applications/KFNDroid.app ||
        /var/jb/usr/bin/uicache -a ||
        echo "KFN Droid: uicache failed to remove the icon" >&2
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
    if size >= MAX_SIZE:
        deb.unlink()
        raise SystemExit(f"Package {package} exceeds GitHub 95 MB safety limit")
    for field, expected in (("Package", package), ("Version", VERSION), ("Architecture", ARCH)):
        actual = subprocess.check_output(["dpkg-deb", "-f", str(deb), field], text=True).strip()
        if actual != expected:
            raise SystemExit(f"{deb.name}: unexpected {field}: {actual}")
    return deb


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--ipa", type=Path, required=True)
    parser.add_argument("--source-executable", type=Path,
                        help="Husk host rebuilt from pinned source by build_alpha11.sh.")
    parser.add_argument("--out", type=Path, required=True)
    parser.add_argument("--entitlements", type=Path, required=True)
    parser.add_argument("--license", type=Path, required=True)
    parser.add_argument("--allow-unverified", action="store_true",
                        help="Unsigned test fixtures only; CI never uses this.")
    parser.add_argument("--skip-sign", action="store_true",
                        help="Local test fixtures only; CI must never use this.")
    args = parser.parse_args()
    if args.allow_unverified != args.skip_sign:
        raise SystemExit("Unverified IPAs are supported only for unsigned test fixtures")
    if not args.skip_sign and args.source_executable is None:
        raise SystemExit("KFN Droid release requires the rebuilt host executable")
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
                unix_mode = member.external_attr >> 16
                path = ipa_relative_path(relative, unix_mode)
                target = payload / "KFNDroid.app" / path
                target.parent.mkdir(parents=True, exist_ok=True)
                with z.open(member) as src, target.open("xb") as dest:
                    shutil.copyfileobj(src, dest)
                if unix_mode:
                    target.chmod(unix_mode & 0o777)
                compressed[path.as_posix()] = member.compress_size
        app = payload / "KFNDroid.app"
        if args.source_executable is not None:
            pl = plistlib.loads((app / "Info.plist").read_bytes())
            host = app / pl["CFBundleExecutable"]
            if sha256(host) == sha256(args.source_executable):
                raise SystemExit("Source executable matches the unmodified release executable")
            print("Rebuilt host SHA256:", sha256(args.source_executable))
            shutil.copyfile(args.source_executable, host)
            if not args.skip_sign:
                arabic = args.source_executable.parent / "ar.lproj"
                for name in ("Localizable.strings", "InfoPlist.strings"):
                    strings = arabic / name
                    entries = plistlib.loads(strings.read_bytes())
                    if not entries or (name == "Localizable.strings" and len(entries) < 490):
                        raise SystemExit(f"Incomplete Arabic resource: {strings}")
                    target = app / "ar.lproj" / name
                    target.parent.mkdir(parents=True, exist_ok=True)
                    shutil.copyfile(strings, target)
                localizations = pl.setdefault("CFBundleLocalizations", [])
                if "ar" not in localizations:
                    localizations.append("ar")
                (app / "Info.plist").write_bytes(plistlib.dumps(pl))
        branding(app, source_build=args.source_executable is not None)
        normalize_permissions(app)
        signing_input = temp / "rootless.entitlements"
        if not args.skip_sign:
            upstream = plistlib.loads(args.entitlements.read_bytes())
            signing_input.write_bytes(plistlib.dumps(rootless_entitlements(upstream, APP_ID)))
            sign_app(app, upstream)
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
            rel = file.relative_to(app).as_posix()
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
        if not args.skip_sign and len(groups) != 4:
            raise SystemExit(f"Expected four runtime packages, got {len(groups)}")
        runtime_names = [f"{APP_ID}.runtime{i}" for i in range(1, len(groups) + 1)]
        stages = []
        for i, files in enumerate([base] + groups):
            package = APP_ID if i == 0 else runtime_names[i - 1]
            stage = temp / f"stage-{i}"
            dest = stage / APP_PATH
            dest.mkdir(parents=True, exist_ok=True)
            for rel in files:
                source = app / rel
                target = dest / rel
                target.parent.mkdir(parents=True, exist_ok=True)
                shutil.copy2(source, target)
            if i == 0:
                requires = f"firmware (>= {info['MinimumOSVersion']}), uikittools"
                if runtime_names:
                    requires += ", " + ", ".join(
                        f"{name} (= {VERSION})" for name in runtime_names)
                write_control(stage, package, APP_NAME,
                              "Android APK runner for rootless iOS; GPL fork based on Husk. Experimental.",
                              dependencies=requires)
                install_scripts(stage)
                notice = stage / "var/jb/usr/share/doc/kfn-droid"
                notice.mkdir(parents=True, exist_ok=True)
                shutil.copy2(args.license, notice / "LICENSE")
                (notice / "SOURCE").write_text(
                    "Husk source: https://github.com/Leviidev/Husk/tree/"
                    "acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a\n"
                    f"KFN-Droid-{VERSION.split('~')[-1]}-source.tar.gz: https://abdalmalkall.github.io/kfn-device-spoofer/sources/KFN-Droid-{VERSION.split('~')[-1]}-source.tar.gz\n"
                    "KFN branding / packager: "
                    "https://github.com/abdalmalkall/kfn-device-spoofer/tree/main/kfn-droid\n"
                    "License: GPL-2.0-or-later; bundled libraries retain their own notices.\n")
            else:
                write_control(stage, package, APP_NAME + " runtime",
                              "Required files for the KFN Droid Android compatibility runtime.")
            stages.append((stage, package))
        build_output = temp / "packages"
        build_output.mkdir()
        packages = [emit(stage, build_output, package) for stage, package in stages]
        verify_packages(packages, temp / "reassembled", app, signing_input, args.skip_sign)
        for p in packages:
            print("SHA256", p.name, sha256(p))
            shutil.move(p, args.out / p.name)
        print(f"KFN Droid prepared in {len(packages)} .deb parts")


if __name__ == "__main__":
    main()
