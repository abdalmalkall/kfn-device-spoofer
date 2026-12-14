#!/usr/bin/env python3
"""Alpha11 factory reset UI must be wired before native startup."""
from pathlib import Path
import tempfile
import unittest

from fix_alpha11 import fix


class FactoryResetIntegrationTests(unittest.TestCase):
    def fixture(self, root):
        source = root / "src/app/Husk"
        source.mkdir(parents=True)
        app = source / "HuskApp.swift"
        app.write_text("    func application() {\n        _ = Downloads.shared\n    }\n    init() {\n        HuskLog.start()\n    }\n")
        settings = source / "SettingsTab.swift"
        settings.write_text(
            '                Section {\n'
            '                    row(AndroidSystemPage(), "apps.iphone", AndroidMark.green,\n'
            '                    row(InputSettings(), "hand.tap.fill", .indigo,\n'
        )
        return app, settings

    def test_reset_runs_before_logging_and_has_settings_navigation(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app, settings = self.fixture(root)
            fix(root)
            self.assertLess(app.read_text().index("KFNFactoryReset.performIfRequested()"),
                            app.read_text().index("HuskLog.start()"))
            self.assertIn("        _ = KFNFactoryReset.performIfRequested()\n        _ = Downloads.shared", app.read_text())
            text = settings.read_text()
            self.assertIn('row(KFNFactoryResetSettings(), "trash.slash.fill"', text)
            self.assertIn('Section("KFN Droid")', text)
            self.assertIn('row(AndroidSystemPage()', text)

    def test_upstream_source_drift_fails_without_silent_success(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app, settings = self.fixture(root)
            app.write_text("not the expected startup hook\n")
            with self.assertRaises(SystemExit):
                fix(root)


if __name__ == "__main__":
    unittest.main()
