import plistlib
import stat
import tempfile
import unittest
from pathlib import Path

from package_rootless import APP_ID, APP_NAME, branding, ipa_relative_path


class PackageTests(unittest.TestCase):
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
