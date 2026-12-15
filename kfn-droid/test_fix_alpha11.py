#!/usr/bin/env python3
"""Alpha11 factory reset must fail closed before native startup."""
from pathlib import Path
import tempfile
import unittest

from fix_alpha11 import fix


class FactoryResetIntegrationTests(unittest.TestCase):
    def fixture(self, root):
        source = root / "src/app/Husk"
        source.mkdir(parents=True)
        app = source / "HuskApp.swift"
        app.write_text('''final class HuskAppDelegate {
    func launch() -> Bool {
        _ = Downloads.shared
        return true
    }
    func handleEvents(completionHandler: @escaping () -> Void) {
        HuskLog.log("downloads", "woken for background download events")
    }
}
@main
struct HuskApp: App {
    @UIApplicationDelegateAdaptor(HuskAppDelegate.self) private var appDelegate

    init() {
        HuskLog.start()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .onOpenURL { url in
                    if !AppClip.handle(url) { IncomingFiles.shared.receive(url) }
                }
        }
    }
}
''')
        settings = source / "SettingsTab.swift"
        settings.write_text(
            '                Section {\n'
            '                    row(AndroidSystemPage(), "apps.iphone", AndroidMark.green,\n'
            '                    row(InputSettings(), "hand.tap.fill", .indigo,\n'
        )
        return app, settings

    def test_failed_reset_blocks_native_startup_and_downloads(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app, settings = self.fixture(root)
            fix(root)
            source = app.read_text()
            self.assertIn(
                "        kfnResetBlocked = resetRequested && !resetSucceeded\n"
                "        if kfnResetBlocked { return }\n"
                "        HuskLog.start()", source,
            )
            self.assertIn("                KFNFactoryResetRecoveryView()", source)
            self.assertIn("            if kfnResetBlocked {", source)
            self.assertIn(
                "guard KFNFactoryReset.performIfRequested() else { return true }\n"
                "        }\n"
                "        _ = Downloads.shared", source,
            )
            self.assertIn(
                "if KFNFactoryReset.isRequested() {\n"
                "            completionHandler()\n"
                "            return\n"
                "        }\n"
                '        HuskLog.log("downloads"', source,
            )
            self.assertIn('row(KFNFactoryResetSettings(), "trash.slash.fill"',
                          settings.read_text())
            self.assertIn('Section("KFN Droid")', settings.read_text())

    def test_upstream_source_drift_fails_without_silent_success(self):
        with tempfile.TemporaryDirectory() as directory:
            root = Path(directory)
            app, settings = self.fixture(root)
            app.write_text("not the expected startup hook\n")
            with self.assertRaises(SystemExit):
                fix(root)


if __name__ == "__main__":
    unittest.main()
