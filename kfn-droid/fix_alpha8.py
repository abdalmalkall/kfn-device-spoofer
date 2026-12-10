#!/usr/bin/env python3
"""Source-level KFN Droid alpha8 fixes applied after the pinned alpha6/alpha7 patches.

Fail closed on upstream drift: do not silently emit a build without these fixes.
"""
from pathlib import Path
import sys


def change(root: Path, rel: str, replacements: list[tuple[str, str]]) -> None:
    path = root / rel
    text = path.read_text()
    for old, new in replacements:
        count = text.count(old)
        if count != 1:
            raise SystemExit(f"Expected one source match in {rel}, found {count}: {old[:100]!r}")
        text = text.replace(old, new, 1)
    path.write_text(text)


def fix(root: Path) -> None:
    q = "src/app/Husk/QemuRunner.swift"
    change(root, q, [
        (
            '    @Published var kfnFailure: String?\n',
            '    @Published var kfnFailure: String?\n'
            '    @Published var kfnSaveNotice: String?\n',
        ),
        (
            '    nonisolated static var soundDeviceEnabled: Bool {\n'
            '        UserDefaults.standard.object(forKey: "husk.soundDevice") as? Bool ?? true\n'
            '    }\n',
            '    nonisolated static var soundDeviceEnabled: Bool {\n'
            '        UserDefaults.standard.object(forKey: "husk.soundDevice") as? Bool ?? true\n'
            '    }\n'
            '    // QEMU machine configuration is fixed at boot, not when Settings changes.\n'
            '    nonisolated(unsafe) static var runningUsesNonMigratableSound = false\n',
        ),
        (
            '            + (soundEnabled ? "+snd" : "")',
            '            + (soundEnabled && soundDeviceEnabled ? "+snd" : "")',
        ),
        (
            '        UserDefaults.standard.object(forKey: "husk.autoSave") as? Bool ?? !KFNGuestDisplay.constrainedMemory',
            '        !runningUsesNonMigratableSound && (UserDefaults.standard.object(forKey: "husk.autoSave") as? Bool ?? !KFNGuestDisplay.constrainedMemory)',
        ),
        (
            '        guard isRunning else { completion?(false); return }\n'
            '        guard !isSavingState else {',
            '        guard isRunning else { completion?(false); return }\n'
            '        // QEMU cannot migrate virtio-sound. Avoid a blocking/failing snapshot.\n'
            '        guard !QemuRunner.runningUsesNonMigratableSound else {\n'
            '            let why = "Saving is unavailable with the virtio sound device attached. "\n'
            '                + "Turn off Attach the sound device in Settings > Performance, "\n'
            '                + "then restart Android before saving."\n'
            '            kfnSaveNotice = why\n'
            '            HuskLog.log("snap", "save skipped: \(why)")\n'
            '            completion?(false)\n'
            '            return\n'
            '        }\n'
            '        kfnSaveNotice = nil\n'
            '        guard !isSavingState else {',
        ),
        (
            '    private func phase1Arguments() -> [String] {\n'
            '        let guest = GuestImage.shared\n'
            '        let memMiB = guestMemoryMiB()\n',
            '    private func phase1Arguments() -> [String] {\n'
            '        let guest = GuestImage.shared\n'
            '        let memMiB = guestMemoryMiB()\n'
            '        QemuRunner.runningUsesNonMigratableSound = QemuRunner.soundEnabled && QemuRunner.soundDeviceEnabled\n',
        ),
        (
            '            && haveDisplay == "sw" && !QemuRunner.glProven && !QemuRunner.soundEnabled\n',
            '            && haveDisplay == "sw" && !QemuRunner.glProven\n'
            '            && !(QemuRunner.soundEnabled && QemuRunner.soundDeviceEnabled)\n',
        ),
        (
            '        QemuRunner.qemuReady = false\n'
            '        recordKFNStage("Stopped")',
            '        QemuRunner.qemuReady = false\n'
            '        QemuRunner.runningUsesNonMigratableSound = false\n'
            '        recordKFNStage("Stopped")',
        ),
    ])

    change(root, "src/app/Husk/SettingsTab.swift", [
        (
            '                .disabled(runner.isSavingState)\n'
            '            } footer: {\n'
            '                Text("Husk restores a saved machine',
            '                .disabled(runner.isSavingState || QemuRunner.runningUsesNonMigratableSound)\n'
            '                if QemuRunner.runningUsesNonMigratableSound {\n'
            '                    Text("Saving is unavailable while the virtio sound device is attached. Turn off Attach the sound device in Performance and restart Android.")\n'
            '                        .font(.caption).foregroundStyle(.orange)\n'
            '                }\n'
            '                if let notice = runner.kfnSaveNotice {\n'
            '                    Text(LocalizedStringKey(notice)).font(.caption).foregroundStyle(.orange)\n'
            '                }\n'
            '            } footer: {\n'
            '                Text("Husk restores a saved machine',
        ),
    ])

    change(root, "src/app/Husk/ContentView.swift", [
        (
            '                    .disabled(runner.isSavingState)\n'
            '                    Button { showLogs = true }',
            '                    .disabled(runner.isSavingState || QemuRunner.runningUsesNonMigratableSound)\n'
            '                    Button { showLogs = true }',
        ),
        (
            '                    let latest = HuskLog.recentLines(800)\n'
            '                    guard latest != lines else { return }\n'
            '                    lines = latest\n'
            '                    if let last = lines.indices.last {\n'
            '                        proxy.scrollTo(last, anchor: .bottom)\n'
            '                    }',
            '                    let latest = HuskLog.recentLines(300)\n'
            '                    guard latest != lines else { return }\n'
            '                    lines = latest\n'
            '                    if let last = latest.indices.last {\n'
            '                        // Defer scrolling until the new rows are laid out;\n'
            '                        // synchronous scrolling in an onReceive update can\n'
            '                        // create SwiftUI AttributeGraph layout cycles.\n'
            '                        DispatchQueue.main.async { proxy.scrollTo(last, anchor: .bottom) }\n'
            '                    }',
        ),
    ])

    change(root, "src/app/Husk/HuskKeyboard.swift", [
        (
            'struct KeyCapture: UIViewRepresentable {\n'
            '    @Binding var active: Bool\n\n'
            '    func makeUIView(context: Context) -> KeyCapturingView {',
            'struct KeyCapture: UIViewRepresentable {\n'
            '    @Binding var active: Bool\n\n'
            '    final class Coordinator {\n'
            '        var desired = false\n'
            '        var scheduled = false\n'
            '    }\n\n'
            '    func makeCoordinator() -> Coordinator { Coordinator() }\n\n'
            '    func makeUIView(context: Context) -> KeyCapturingView {',
        ),
        (
            '    func updateUIView(_ view: KeyCapturingView, context: Context) {\n'
            '        // Showing the on-screen keyboard and capturing hardware keys are the same\n'
            '        // thing here: first-responder status drives both.\n'
            '        if active, !view.isFirstResponder {\n'
            '            view.becomeFirstResponder()\n'
            '        } else if !active, view.isFirstResponder {\n'
            '            view.resignFirstResponder()\n'
            '        }\n'
            '    }',
            '    func updateUIView(_ view: KeyCapturingView, context: Context) {\n'
            '        // UIKit keyboard geometry cannot be changed synchronously\n'
            '        // inside a SwiftUI update pass (AttributeGraph cycles on iOS 16).\n'
            '        let coordinator = context.coordinator\n'
            '        coordinator.desired = active\n'
            '        guard !coordinator.scheduled else { return }\n'
            '        coordinator.scheduled = true\n'
            '        DispatchQueue.main.async { [weak view, weak coordinator] in\n'
            '            guard let coordinator else { return }\n'
            '            coordinator.scheduled = false\n'
            '            guard let view else { return }\n'
            '            if coordinator.desired, !view.isFirstResponder {\n'
            '                view.becomeFirstResponder()\n'
            '            } else if !coordinator.desired, view.isFirstResponder {\n'
            '                view.resignFirstResponder()\n'
            '            }\n'
            '        }\n'
            '    }',
        ),
    ])



    # Keep readiness and Home launch separate and bound the optional identity
    # probe, so an unanswered shell does not delay every boot-status check.
    change(root, "src/app/Husk/HuskBridgeFS.swift", [
        (
            r'''let who = (try? GuestBridge.shared.shell("id")) ?? "(no answer)"''',
            r'''let who = (try? GuestBridge.shared.shell("id", timeout: 5)) ?? "(no answer)"''',
        ),
        (
            r'''                            self?.status = "Android is ready"
                            self?.polling = false''',
            r'''                            self?.status = self?.kfnHomeStarted == true
                                ? "Android is ready"
                                : "Android booted; Home launch not confirmed"
                            self?.polling = false''',
        ),
        (
            r'''                        self?.status = attempt < 4 ? "Starting Android…"
                                                   : "Waiting for Android (\(attempt * 3)s)…"''',
            r'''                        self?.status = attempt < 4 ? "Starting Android…"
                                                   : "Waiting for Android shell…"''',
        ),
    ])

    # User-selectable Arabic localization with right-to-left SwiftUI navigation.
    change(root, "src/app/Husk/ContentView.swift", [
        (
            '    @State private var showWhatsNew = false\n',
            '    @State private var showWhatsNew = false\n'
            '    @AppStorage("kfn.language") private var kfnLanguage = "system"\n',
        ),
        (
            '        .tint(theme.accentColor)',
            '        .environment(\\.locale, Locale(identifier: '
            'kfnLanguage == "system" ? (Locale.preferredLanguages.first ?? "en") : kfnLanguage))\n'
            '        .environment(\\.layoutDirection, '
            'kfnLanguage == "ar" || (kfnLanguage == "system" '
            '&& (Locale.preferredLanguages.first ?? "en").hasPrefix("ar")) '
            '? .rightToLeft : .leftToRight)\n'
            '        .tint(theme.accentColor)',
        ),
    ])

    change(root, "src/app/Husk/SettingsTab.swift", [
        (
            '    @State private var custom: Color = AppTheme.shared.accentColor\n',
            '    @State private var custom: Color = AppTheme.shared.accentColor\n'
            '    @AppStorage("kfn.language") private var kfnLanguage = "system"\n',
        ),
        (
            '                .onChange(of: appearance) { v in\n'
            '                    HuskLog.log("ui", "appearance: \(v.rawValue)")\n'
            '                }\n',
            '                .onChange(of: appearance) { v in\n'
            '                    HuskLog.log("ui", "appearance: \(v.rawValue)")\n'
            '                }\n'
            '                Picker("Language", selection: $kfnLanguage) {\n'
            '                    Text("Follow System").tag("system")\n'
            '                    Text("العربية").tag("ar")\n'
            '                    Text("English").tag("en")\n'
            '                }\n',
        ),
    ])

    change(root, "src/app/Husk/KFNAndroidSettings.swift", [
        (
            '            Text(title).font(.headline)\n'
            '            Text(value).foregroundStyle(.secondary).textSelection(.enabled)',
            '            Text(LocalizedStringKey(title)).font(.headline)\n'
            '            Text(LocalizedStringKey(value)).foregroundStyle(.secondary).textSelection(.enabled)',
        ),
    ])

    change(root, "src/app/Husk/Info.plist", [
        (
            '\t\t<string>ja</string>\n\t</array>',
            '\t\t<string>ja</string>\n\t\t<string>ar</string>\n\t</array>',
        ),
    ])


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: python3 kfn-droid/fix_alpha8.py /path/to/checked-out-Husk")
    fix(Path(sys.argv[1]))
    print("KFN alpha8: snapshot/audio guard, keyboard update and log-view fixes applied.")
