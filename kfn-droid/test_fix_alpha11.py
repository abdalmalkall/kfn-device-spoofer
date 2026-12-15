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
        tl = source / "TranslationLayer.swift"
        tl.write_text('''struct TLAttemptView: View {
    let app: TLApp

    var body: some View {
        content
            .onAppear { TranslationLayerStore.shared.markPlayed(app); Playtime.begin("tl:" + app.id) }
            .onDisappear { Playtime.end("tl:" + app.id) }
    }

    @ViewBuilder
    private var content: some View {
        // Every game the native runtime drives -- Unity included -- gets the same full-screen game screen.
        if app.report?.webKind != nil {
            WebAppScreenView(app: app)
        }
    }
}
''')
        content = source / "ContentView.swift"
        content.write_text('''struct ContentView: View {
    private func start() {
        started = true
        router.androidStarted = true
        QemuRunner.shared.start()
        showGuestScreen = true
    }
}
''')
        windows = source / "AppWindows.swift"
        windows.write_text('''private struct AppWindow: View {
    let app: TLApp
    let container: CGSize
    @ObservedObject private var windows = AppWindows.shared

    var body: some View {
        Color.black
        .onAppear {
            if app.report?.webKind == nil { CrashReport.gameStarted(app) }
            model.start()
        }
    }

    @ViewBuilder private var content: some View {
        if app.report?.webKind != nil {
            WebAppSurface(app: app)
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
            translation = (root / "src/app/Husk/TranslationLayer.swift").read_text()
            self.assertIn("if KFNGuestDisplay.constrainedMemory && emulator.isRunning", translation)
            self.assertIn('Label("Android Already Running"', translation)
            self.assertIn('Button("Back to Library") { dismiss() }', translation)
            self.assertIn("} else if app.report?.webKind != nil {", translation)
            content = (root / "src/app/Husk/ContentView.swift").read_text()
            self.assertIn("husk_native_loaded_apk() != nil", content)
            self.assertIn("husk_unity_state() != Int32(HUSK_UNITY_IDLE)", content)
            self.assertIn('host.say("Game Already Loaded"', content)
            self.assertLess(content.index("husk_native_loaded_apk()"),
                            content.index("QemuRunner.shared.start()"))
            windows = (root / "src/app/Husk/AppWindows.swift").read_text()
            self.assertIn("if KFNGuestDisplay.constrainedMemory && emulator.isRunning", windows)
            self.assertIn('Button("Close Window") { windows.close() }', windows)
            self.assertIn("guard !(KFNGuestDisplay.constrainedMemory && emulator.isRunning) else { return }", windows)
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
