import plistlib
import shutil
import stat
import subprocess
import sys
import tarfile
import tempfile
import unittest
import zipfile
from pathlib import Path
from unittest.mock import patch

from package_rootless import (
    APP_ID, APP_NAME, APP_PATH, CONTAINER_REQUIRED, audit_macho, branding, bundle_profiles,
    ipa_relative_path, rootless_entitlements, sign_app, verify_packages,
)


class PackageTests(unittest.TestCase):
    def test_rootless_profile_requires_the_apps_own_sandbox_container(self):
        upstream = {
            "get-task-allow": True,
            "dynamic-codesigning": True,
            "com.apple.developer.kernel.increased-memory-limit": True,
            "com.apple.developer.kernel.extended-virtual-addressing": True,
        }
        profile = rootless_entitlements(upstream)
        self.assertEqual(profile, {**upstream, CONTAINER_REQUIRED: APP_ID})
        self.assertNotIn(CONTAINER_REQUIRED, upstream)
        self.assertNotIn("com.apple.private.security.no-container", profile)
        self.assertNotIn("com.apple.private.security.no-sandbox", profile)
        for identity in ("application-identifier", "com.apple.developer.team-identifier",
                         "keychain-access-groups"):
            self.assertNotIn(identity, profile)

    def test_each_bundle_binds_its_own_data_container(self):
        upstream = {"get-task-allow": True}
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            extension = app / "PlugIns" / "Widget.appex"
            extension.mkdir(parents=True)
            (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": APP_ID}))
            widget_id = APP_ID + ".Downloads"
            (extension / "Info.plist").write_bytes(
                plistlib.dumps({"CFBundleIdentifier": widget_id}))
            profiles = list(bundle_profiles(app, upstream))
        self.assertEqual([identifier for _, identifier, _ in profiles], [widget_id, APP_ID])
        self.assertEqual(profiles[0][2], {CONTAINER_REQUIRED: widget_id})
        self.assertEqual(profiles[1][2], {**upstream, CONTAINER_REQUIRED: APP_ID})

    def test_signs_extensions_before_host_with_matching_profiles(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory) / "KFNDroid.app"
            extension = app / "PlugIns" / "Widget.appex"
            extension.mkdir(parents=True)
            framework = app / "Frameworks" / "Foo.framework"
            framework.mkdir(parents=True)
            (app / "Info.plist").write_bytes(plistlib.dumps({"CFBundleIdentifier": APP_ID}))
            widget_id = APP_ID + ".Downloads"
            (extension / "Info.plist").write_bytes(
                plistlib.dumps({"CFBundleIdentifier": widget_id}))
            calls = []

            def fake_run(*arguments):
                call = [str(argument) for argument in arguments]
                if "--entitlements" in call:
                    path = Path(call[call.index("--entitlements") + 1])
                    call.append(plistlib.loads(path.read_bytes()))
                calls.append(call)

            upstream = {"get-task-allow": True}
            with patch("package_rootless.shutil.which", return_value="/usr/bin/codesign"), \
                    patch("package_rootless.run", side_effect=fake_run):
                sign_app(app, upstream)

        signed = [call for call in calls if "--entitlements" in call]
        self.assertEqual([call[-5] for call in signed], [widget_id, APP_ID])
        self.assertEqual([Path(call[-2]).name for call in signed], ["Widget.appex", "KFNDroid.app"])
        self.assertEqual([call[-1] for call in signed], [
            {CONTAINER_REQUIRED: widget_id},
            {**upstream, CONTAINER_REQUIRED: APP_ID},
        ])
        self.assertTrue(any(call[-1] == str(framework) for call in calls))

    @unittest.skipUnless(shutil.which("dpkg-deb"), "requires dpkg-deb")
    def test_root_owned_deb_makes_private_ipa_members_readable(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            ipa = root / "fixture.ipa"
            with zipfile.ZipFile(ipa, "w") as archive:
                for name, contents in {
                    "Info.plist": plistlib.dumps({
                        "CFBundleIdentifier": "com.husk.app", "CFBundleExecutable": "Husk",
                        "MinimumOSVersion": "15.5",
                    }),
                    "Husk": b"executable",
                    "Frameworks/libFilePickerFix.dylib": b"library",
                    "Frameworks/libRuntime.dylib": b"library with upstream execute permission",
                    "Frameworks/Renderer.framework/Renderer": b"framework binary",
                    "PlugIns/Widget.appex/Info.plist": plistlib.dumps({
                        "CFBundleIdentifier": "com.husk.app.Widget", "CFBundleExecutable": "Widget",
                    }),
                    "PlugIns/Widget.appex/Widget": b"extension executable",
                    "initramfs-virt": b"guest resource",
                }.items():
                    member = zipfile.ZipInfo("Payload/Husk.app/" + name)
                    member.create_system = 3
                    mode = 0o700 if name.endswith(("libRuntime.dylib", "/Renderer")) else 0o600
                    member.external_attr = (stat.S_IFREG | mode) << 16
                    archive.writestr(member, contents)
            license_file = root / "LICENSE"
            license_file.write_text("Fixture license")
            out = root / "packages"
            host = root / "Husk-alpha10"
            host.write_bytes(b"rebuilt executable")
            subprocess.run([
                sys.executable, str(Path(__file__).with_name("package_rootless.py")),
                "--ipa", str(ipa), "--license", str(license_file),
                "--entitlements", str(root / "unused"), "--out", str(out),
                "--allow-unverified", "--skip-sign", "--source-executable", str(host),
            ], check=True, capture_output=True, text=True)
            files = {}
            for deb in out.glob("*.deb"):
                with subprocess.Popen(["dpkg-deb", "--fsys-tarfile", str(deb)],
                                      stdout=subprocess.PIPE) as process:
                    with tarfile.open(fileobj=process.stdout, mode="r|") as archive:
                        for member in archive:
                            if member.isfile() and member.name.startswith("./" + APP_PATH + "/"):
                                self.assertEqual((member.uid, member.gid), (0, 0))
                                files[Path(member.name).name] = member.mode
                    self.assertEqual(process.wait(), 0)
            self.assertEqual(files["Husk"], 0o755)
            self.assertEqual(files["libFilePickerFix.dylib"], 0o644)
            self.assertEqual(files["libRuntime.dylib"], 0o755)
            self.assertEqual(files["Renderer"], 0o755)
            self.assertEqual(files["Widget"], 0o755)
            self.assertEqual(files["initramfs-virt"], 0o644)
            extracted = root / "extracted"
            for deb in out.glob("*.deb"):
                subprocess.run(["dpkg-deb", "-x", str(deb), str(extracted)], check=True)
            app = extracted / APP_PATH
            self.assertEqual((app / "Husk").read_bytes(), host.read_bytes())
            info = plistlib.loads((app / "Info.plist").read_bytes())
            self.assertEqual(info["HuskBuildCommit"], "acfd7bc-kfn-alpha10")
            source = root / "expected"
            shutil.copytree(app, source)
            (app / "Frameworks/Renderer.framework/Renderer").chmod(0o644)
            with self.assertRaisesRegex(SystemExit, "Packaged file mode changed: Frameworks/Renderer"):
                verify_packages([], extracted, source, None, skip_sign=True)

    def test_reassembled_payload_rejects_changed_bytes_with_same_mode(self):
        # Detect corruption even when a resource keeps its original size/mode.
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            original = root / "original"
            packaged = root / "reassembled" / APP_PATH
            original.mkdir(parents=True)
            packaged.mkdir(parents=True)
            files = {
                "Info.plist": (plistlib.dumps({"CFBundleExecutable": "Husk"}), 0o644),
                "Husk": (b"fixture-host", 0o755),
                "resource.bin": (b"original data", 0o644),
            }
            for relative, (payload, mode) in files.items():
                for parent in (original, packaged):
                    target = parent / relative
                    target.write_bytes(payload)
                    target.chmod(mode)

            verify_packages([], root / "reassembled", original, None, skip_sign=True)
            injected = packaged / "untrusted.bin"
            injected.write_bytes(b"unexpected package payload")
            with self.assertRaisesRegex(SystemExit, "Unexpected packaged file: untrusted.bin"):
                verify_packages([], root / "reassembled", original, None, skip_sign=True)
            injected.unlink()
            corrupt = packaged / "resource.bin"
            corrupt.write_bytes(b"modified data")
            self.assertEqual(corrupt.stat().st_size, (original / "resource.bin").stat().st_size)
            with self.assertRaisesRegex(SystemExit, "Packaged file content changed: resource.bin"):
                verify_packages([], root / "reassembled", original, None, skip_sign=True)

    def test_dyld_checks_host_and_extension_as_separate_processes(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            helper = app / "PlugIns" / "Helper.appex"
            helper.mkdir(parents=True)
            library = app / "Frameworks" / "New.dylib"
            library.parent.mkdir()
            for bundle, name, version in ((app, "Husk", "15.5"), (helper, "Helper", "26.0")):
                (bundle / "Info.plist").write_bytes(plistlib.dumps({
                    "CFBundleExecutable": name, "MinimumOSVersion": version,
                }))
                (bundle / name).write_bytes(bytes.fromhex("cffaedfe"))
            library.write_bytes(bytes.fromhex("cffaedfe"))
            load = ("Load command 1\n cmd LC_LOAD_DYLIB\n name @rpath/New.dylib (offset 24)\n"
                    "Load command 2\n cmd LC_RPATH\n path @loader_path/../../Frameworks (offset 12)\n")
            host_load = load.replace("@loader_path/../../", "@executable_path/")
            headers = {
                "Husk": ("15.5", ""),
                "New.dylib": ("17.4", ""),
                "Helper": ("26.0", load),
            }

            def otool(args, *, text):
                version, commands = headers[Path(args[-1]).name]
                return f"Load command 0\n cmd LC_BUILD_VERSION\n platform 2\n minos {version}\n{commands}"

            with patch("package_rootless.subprocess.check_output", side_effect=otool):
                audit_macho(app)
                headers["Husk"] = ("15.5", host_load)
                with self.assertRaisesRegex(SystemExit, "exceeds the deployment target of Husk"):
                    audit_macho(app)
                library.unlink()
                with self.assertRaisesRegex(SystemExit, "unresolved required load @rpath/New.dylib"):
                    audit_macho(app)

    def test_branding_preserves_import_and_rekeys_bundle_metadata(self):
        with tempfile.TemporaryDirectory() as directory:
            app = Path(directory)
            info = app / "Info.plist"
            info.write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "com.husk.app",
                "CFBundleLocalizations": ["ja"],
                "CFBundleURLTypes": [{
                    "CFBundleURLName": "com.husk.app",
                    "CFBundleURLSchemes": ["husk"],
                }],
                "BGTaskSchedulerPermittedIdentifiers": ["com.husk.app.pairing.*"],
                "CFBundleDocumentTypes": [{"LSItemContentTypes": ["com.android.package-archive"]}],
                "LSSupportsOpeningDocumentsInPlace": True,
                "UIFileSharingEnabled": True,
                "MinimumOSVersion": "15.5",
            }))
            localized = app / "ja.lproj" / "InfoPlist.strings"
            localized.parent.mkdir()
            localized.write_bytes(plistlib.dumps({"CFBundleDisplayName": "Husk", "Android App": "アプリ"}))
            extension = app / "PlugIns" / "Helper.appex" / "Info.plist"
            extension.parent.mkdir(parents=True)
            extension.write_bytes(plistlib.dumps({
                "CFBundleIdentifier": "com.husk.app.helper",
                "MinimumOSVersion": "26.0",
            }))

            branding(app)

            data = plistlib.loads(info.read_bytes())
            self.assertEqual(data["CFBundleIdentifier"], APP_ID)
            self.assertEqual(data["CFBundleDisplayName"], APP_NAME)
            self.assertEqual(data["CFBundleLocalizations"], ["ja"])
            self.assertEqual(data["CFBundleURLTypes"][0]["CFBundleURLSchemes"], ["husk"])
            self.assertEqual(data["BGTaskSchedulerPermittedIdentifiers"], [APP_ID + ".pairing.*"])
            self.assertEqual(data["CFBundleDocumentTypes"][0]["LSItemContentTypes"], ["com.android.package-archive"])
            self.assertIs(data["LSSupportsOpeningDocumentsInPlace"], True)
            self.assertIs(data["UIFileSharingEnabled"], True)
            self.assertEqual(data["MinimumOSVersion"], "15.5")
            self.assertEqual(plistlib.loads(localized.read_bytes()), {
                "CFBundleDisplayName": APP_NAME, "CFBundleName": APP_NAME, "Android App": "アプリ",
            })
            self.assertEqual(plistlib.loads(extension.read_bytes()), {
                "CFBundleIdentifier": APP_ID + ".helper", "MinimumOSVersion": "26.0",
            })

    def test_ipa_paths_reject_escape_and_non_regular_files(self):
        for name, mode in [
            ("../escape", 0), ("/absolute", 0), ("C:/absolute", 0),
            (r"dir\..\escape", 0), ("link", stat.S_IFLNK), ("pipe", stat.S_IFIFO),
        ]:
            with self.subTest(name=name), self.assertRaises(SystemExit):
                ipa_relative_path(name, mode)
        self.assertEqual(ipa_relative_path("Frameworks/library.dylib", stat.S_IFREG).as_posix(),
                         "Frameworks/library.dylib")
