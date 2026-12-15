#!/usr/bin/env python3
"""KFN Droid alpha11: safe app-scoped reset and recovery before native startup."""
from pathlib import Path
import sys
from fix_alpha8 import change


def fix(root: Path) -> None:
    change(root, "src/app/Husk/HuskApp.swift", [
        (
            "    @UIApplicationDelegateAdaptor(HuskAppDelegate.self) private var appDelegate\n",
            "    @UIApplicationDelegateAdaptor(HuskAppDelegate.self) private var appDelegate\n"
            "    private let kfnResetBlocked: Bool\n",
        ),
        (
            "        HuskLog.start()\n",
            "        // Never start the runtime with a partially erased sandbox.\n"
            "        let resetRequested = KFNFactoryReset.isRequested()\n"
            "        let resetSucceeded = KFNFactoryReset.performIfRequested()\n"
            "        kfnResetBlocked = resetRequested && !resetSucceeded\n"
            "        if kfnResetBlocked { return }\n"
            "        HuskLog.start()\n",
        ),
        (
            "        WindowGroup {\n            ContentView()\n",
            "        WindowGroup {\n"
            "            if kfnResetBlocked {\n"
            "                KFNFactoryResetRecoveryView()\n"
            "            } else {\n"
            "                ContentView()\n",
        ),
        (
            "                    if !AppClip.handle(url) { IncomingFiles.shared.receive(url) }\n"
            "                }\n        }\n",
            "                    if !AppClip.handle(url) { IncomingFiles.shared.receive(url) }\n"
            "                }\n"
            "            }\n"
            "        }\n",
        ),
    ])
    change(root, "src/app/Husk/HuskApp.swift", [
        (
            "        _ = Downloads.shared\n        return true\n",
            "        if KFNFactoryReset.isRequested() {\n"
            "            // Prevent background session resume before a failed wipe is resolved.\n"
            "            guard KFNFactoryReset.performIfRequested() else { return true }\n"
            "        }\n"
            "        _ = Downloads.shared\n"
            "        return true\n",
        ),
        (
            "        HuskLog.log(\"downloads\", \"woken for background download events\")\n",
            "        if KFNFactoryReset.isRequested() {\n"
            "            completionHandler()\n"
            "            return\n"
            "        }\n"
            "        HuskLog.log(\"downloads\", \"woken for background download events\")\n",
        ),
    ])
    # Also block the reverse launch order: game first, Android second.
    # Native game engines keep loaded libraries and GPU memory for the process
    # lifetime, even after their view disappears.
    change(root, "src/app/Husk/ContentView.swift", [
        (
            '        started = true\n        router.androidStarted = true\n        QemuRunner.shared.start()',
            '        if KFNGuestDisplay.constrainedMemory,\n'
            '           husk_native_loaded_apk() != nil,\n'
            '           husk_unity_state() != Int32(HUSK_UNITY_IDLE) {\n'
            '            let message = "A native Android game is loaded. Fully close and reopen KFN Droid before starting Android."\n'
            '            runner.kfnFailure = message\n'
            '            HuskLog.log("ui", message)\n'
            '            host.say("Game Already Loaded", message, good: false)\n'
            '            booting = false\n'
            '            return\n'
            '        }\n'
            '        started = true\n        router.androidStarted = true\n        QemuRunner.shared.start()',
        ),
    ])
    # On a 3 GB iPhone, QEMU plus a native Android game can drive iOS
    # headroom to near zero. Never start the translation layer while the
    # Android guest is active; do not stop or discard the user's Android VM.
    change(root, "src/app/Husk/TranslationLayer.swift", [
        (
            'struct TLAttemptView: View {\n    let app: TLApp\n',
            'struct TLAttemptView: View {\n    let app: TLApp\n'
            '    @ObservedObject private var emulator = QemuRunner.shared\n'
            '    @Environment(\\.dismiss) private var dismiss\n',
        ),
        (
            '            .onAppear { TranslationLayerStore.shared.markPlayed(app); Playtime.begin("tl:" + app.id) }\n',
            '            .onAppear {\n'
            '                if !(KFNGuestDisplay.constrainedMemory && emulator.isRunning) {\n'
            '                    TranslationLayerStore.shared.markPlayed(app)\n'
            '                    Playtime.begin("tl:" + app.id)\n'
            '                }\n'
            '            }\n',
        ),
        (
            '        // Every game the native runtime drives -- Unity included -- gets the same full-screen game screen.\n'
            '        if app.report?.webKind != nil {',
            '        // A game would otherwise share the 3 GB iPhone X budget with QEMU.\n'
            '        if KFNGuestDisplay.constrainedMemory && emulator.isRunning {\n'
            '            VStack(spacing: 16) {\n'
            '                Label("Android Already Running", systemImage: "memorychip")\n'
            '                    .font(.headline)\n'
            '                Text("This iPhone cannot safely run the Android emulator and a game together. Fully close KFN Droid, reopen it without starting Android, then launch the game. You can disable Android auto-start in Settings > JIT & Sideload.")\n'
            '                    .multilineTextAlignment(.center)\n'
            '                Button("Back to Library") { dismiss() }\n'
            '            }.padding()\n'
            '        } else if app.report?.webKind != nil {',
        ),
    ])
    # The floating-window launcher bypasses TLAttemptView, so apply the same
    # non-destructive memory guard before its native UIView is constructed.
    change(root, "src/app/Husk/AppWindows.swift", [
        (
            'private struct AppWindow: View {\n    let app: TLApp\n    let container: CGSize\n',
            'private struct AppWindow: View {\n    let app: TLApp\n    let container: CGSize\n'
            '    @ObservedObject private var emulator = QemuRunner.shared\n',
        ),
        (
            '        .onAppear {\n            if app.report?.webKind == nil { CrashReport.gameStarted(app) }\n',
            '        .onAppear {\n'
            '            guard !(KFNGuestDisplay.constrainedMemory && emulator.isRunning) else { return }\n'
            '            if app.report?.webKind == nil { CrashReport.gameStarted(app) }\n',
        ),
        (
            '    @ViewBuilder private var content: some View {\n        if app.report?.webKind != nil {',
            '    @ViewBuilder private var content: some View {\n'
            '        if KFNGuestDisplay.constrainedMemory && emulator.isRunning {\n'
            '            VStack(spacing: 10) {\n'
            '                Text("Android Already Running").font(.headline)\n'
            '                Text("Close KFN Droid fully and reopen it without starting Android to run a game on this iPhone.")\n'
            '                    .multilineTextAlignment(.center)\n'
            '                Button("Close Window") { windows.close() }\n'
            '            }.padding()\n'
            '        } else if app.report?.webKind != nil {',
        ),
    ])
    change(root, "src/app/Husk/SettingsTab.swift", [
        (
            '                Section {\n'
            '                    row(AndroidSystemPage(), "apps.iphone", AndroidMark.green,',
            '                Section("KFN Droid") {\n'
            '                    row(KFNFactoryResetSettings(), "trash.slash.fill", .red,\n'
            '                        "Factory Reset", "Erase all local KFN Droid data")\n'
            '                }\n\n'
            '                Section {\n'
            '                    row(AndroidSystemPage(), "apps.iphone", AndroidMark.green,',
        ),
    ])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: fix_alpha11.py PATCHED_HUSK_SOURCE_DIR")
    fix(Path(sys.argv[1]))
