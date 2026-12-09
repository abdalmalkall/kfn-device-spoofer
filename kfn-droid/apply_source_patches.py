#!/usr/bin/env python3
"""Apply KFN Droid alpha6 source patches to a pinned Husk 3.4 checkout.

This is deterministic and runs against the pinned upstream commit.
It adds guest diagnostics and iPhone-X display/DPI settings without
changing the APK translation layer or KFN Device Spoofer.
"""
from __future__ import annotations

import sys
from pathlib import Path

REV = "acfd7bcb6d1d2f6655a24e43d1d6f87cf142667a"


def replace_once(text: str, old: str, new: str, path: Path) -> str:
    if old not in text:
        if new in text:
            return text
        raise SystemExit(f"patch anchor missing in {path}")
    return text.replace(old, new, 1)


def patch_guest_image(root: Path) -> None:
    p = root / "src/app/Husk/GuestImage.swift"
    s = p.read_text()
    old = """    static var wantsSnapshot: Bool {
        UserDefaults.standard.object(forKey: "husk.downloadSnapshot") as? Bool ?? true
    }
"""
    new = """    static var wantsSnapshot: Bool {
        UserDefaults.standard.object(forKey: "husk.downloadSnapshot") as? Bool ?? true
    }

    // KFN Droid: iPhone X portrait-friendly guest display defaults.
    struct DisplayPreset: Identifiable, Equatable {
        let id: String
        let title: String
        let width: Int
        let height: Int
    }

    static let displayPresets: [DisplayPreset] = [
        .init(id: "360x776", title: "360x776 (compact)", width: 360, height: 776),
        .init(id: "480x1040", title: "480x1040 (default)", width: 480, height: 1040),
        .init(id: "720x1560", title: "720x1560 (high)", width: 720, height: 1560),
    ]
    static let dpiOptions = [160, 240, 320, 400]

    static var displayPresetID: String {
        get { UserDefaults.standard.string(forKey: "kfn.display.preset") ?? "480x1040" }
        set { UserDefaults.standard.set(newValue, forKey: "kfn.display.preset") }
    }
    static var displayDPI: Int {
        get {
            let v = UserDefaults.standard.integer(forKey: "kfn.display.dpi")
            return dpiOptions.contains(v) ? v : 240
        }
        set { UserDefaults.standard.set(newValue, forKey: "kfn.display.dpi") }
    }
    static var selectedPreset: DisplayPreset {
        displayPresets.first(where: { $0.id == displayPresetID }) ?? displayPresets[1]
    }
    static var selectedResolution: (w: Int, h: Int) {
        let p = selectedPreset
        return (p.width, p.height)
    }
"""
    s = replace_once(s, old, new, p)
    p.write_text(s)


def patch_qemu_runner(root: Path) -> None:
    p = root / "src/app/Husk/QemuRunner.swift"
    s = p.read_text()
    old = """    /// Guest resolution, for mapping touches back -- read from what QEMU was
    /// actually told rather than kept as a second copy here, which is how this
    /// came to claim 640 while the command line said 800.
    nonisolated(unsafe) static var lastGuestRes = (w: 360, h: 800)
"""
    new = """    /// Guest resolution, for mapping touches back -- read from what QEMU was
    /// actually told rather than kept as a second copy here, which is how this
    /// came to claim 640 while the command line said 800.
    nonisolated(unsafe) static var lastGuestRes = (w: 480, h: 1040)
"""
    if old in s:
        s = replace_once(s, old, new, p)
    else:
        s = replace_once(s,
            '    nonisolated(unsafe) static var lastGuestRes = (w: 360, h: 800)',
            '    nonisolated(unsafe) static var lastGuestRes = (w: 480, h: 1040)', p)

    old = """    private var computedGuestResolution: (w: Int, h: Int) {
        if let custom = QemuRunner.customResolution { return custom }
"""
    new = """    private var computedGuestResolution: (w: Int, h: Int) {
        let kfn = GuestImage.selectedResolution
        if kfn.w > 0, kfn.h > 0 { return kfn }
        if let custom = QemuRunner.customResolution { return custom }
"""
    if old not in s:
        old = """    private var computedGuestResolution: (w: Int, h: Int) {
"""
        new = """    private var computedGuestResolution: (w: Int, h: Int) {
        let kfn = GuestImage.selectedResolution
        if kfn.w > 0, kfn.h > 0 { return kfn }
"""
    s = replace_once(s, old, new, p)

    old = """        let size = HuskGLView.pixelSize
        guard size.width > 0, size.height > 0 else { return (360, 640) }
        let w = 360
        let exact = Double(w) * Double(size.height) / Double(size.width)
        let h = max(480, Int((exact / 8).rounded()) * 8)
        return (w, h)
    }"""
    new = """        let size = HuskGLView.pixelSize
        guard size.width > 0, size.height > 0 else { return (480, 1040) }
        // KFN iPhone X default: keep a phone portrait shape unless user selected custom.
        let preset = GuestImage.selectedPreset
        if preset.id == "480x1040" || preset.id == "360x776" || preset.id == "720x1560" {
            return (preset.width, preset.height)
        }
        let w = 480
        let exact = Double(w) * Double(size.height) / Double(size.width)
        let h = max(776, Int((exact / 8).rounded()) * 8)
        return (w, h)
    }"""
    s = replace_once(s, old, new, p)
    p.write_text(s)


def patch_bridge(root: Path) -> None:
    p = root / "src/app/Husk/HuskBridgeFS.swift"
    s = p.read_text()
    marker = "final class AndroidHost: ObservableObject {"
    if marker not in s:
        raise SystemExit(f"patch anchor missing in {p}")
    inject = r"""
// KFN Droid diagnostics
struct KFNDiagnostics: Equatable {
    var imageState: String = "Unknown"
    var imageDetail: String = ""
    var jitState: String = "Unknown"
    var jitDetail: String = ""
    var qemuState: String = "Unknown"
    var qemuDetail: String = ""
    var bootState: String = "Unknown"
    var bootDetail: String = ""
    var uiState: String = "Unknown"
    var uiDetail: String = ""
    var failureReason: String = "None"
}

@MainActor
final class KFNDiagnosticsModel: ObservableObject {
    static let shared = KFNDiagnosticsModel()
    @Published var snapshot = KFNDiagnostics()
    @Published var lines: [String] = []

    func refresh() {
        let guest = GuestImage.shared
        let runner = QemuRunner.shared
        let host = AndroidHost.shared

        var d = KFNDiagnostics()
        switch guest.state {
        case .missing:
            d.imageState = "Missing"
            d.imageDetail = "Android system image not installed."
            d.failureReason = "Android image is missing."
        case .downloading(let p, let received, let total):
            d.imageState = "Downloading"
            let pct = Int(p * 100)
            d.imageDetail = "\(pct)% (\(ByteCountFormatter.string(fromByteCount: received, countStyle: .file)) / \(ByteCountFormatter.string(fromByteCount: total, countStyle: .file)))"
        case .installing:
            d.imageState = "Installing"
            d.imageDetail = "Decompressing/validating guest image."
        case .ready:
            d.imageState = "Ready"
            d.imageDetail = "Guest image present and validated."
        case .failed(let reason):
            d.imageState = "Failed"
            d.imageDetail = reason
            d.failureReason = reason
        }

        if JITBootstrap.isLive {
            d.jitState = "Ready"
            d.jitDetail = "JIT mapping/live executable memory available."
        } else if JITBootstrap.isDebuggerAttached {
            d.jitState = "Debugger attached"
            d.jitDetail = JITBootstrap.lastFailure ?? "Waiting for executable memory grant."
        } else {
            d.jitState = "Not ready"
            d.jitDetail = JITBootstrap.lastFailure ?? "No debugger/JIT entitlement path active."
            if d.failureReason == "None" { d.failureReason = d.jitDetail }
        }

        if runner.isRunning {
            d.qemuState = "Running"
            d.qemuDetail = "QEMU started (\(runner.displayKind == .gl ? "GL" : runner.displayKind == .software ? "software" : "display pending"))."
        } else {
            d.qemuState = "Stopped"
            d.qemuDetail = "QEMU not running."
        }

        if host.isReady {
            d.bootState = "Android booted"
            d.bootDetail = host.status
        } else if runner.isRunning {
            d.bootState = "Booting"
            d.bootDetail = runner.setupMessage ?? host.status
        } else {
            d.bootState = "Not started"
            d.bootDetail = host.status
        }

        if host.isReady && runner.displayKind != .undecided {
            d.uiState = "Ready for display"
            d.uiDetail = "Android reported boot_completed and display backend is \(runner.displayKind == .gl ? "GL" : "software")."
        } else if runner.isRunning {
            d.uiState = "Waiting"
            d.uiDetail = "Waiting for boot_completed/UI readiness."
        } else {
            d.uiState = "Idle"
            d.uiDetail = "Guest not running."
        }

        if d.failureReason == "None" {
            if case .failed(let reason) = guest.state { d.failureReason = reason }
            else if !runner.isRunning, guest.state == .ready, !JITBootstrap.isLive, !JITBootstrap.mapJITWorks {
                d.failureReason = JITBootstrap.lastFailure ?? "JIT unavailable for QEMU TCG."
            } else if runner.isRunning && !host.isReady {
                d.failureReason = "Guest running but Android has not reported boot_completed."
            } else {
                d.failureReason = "No fatal error detected."
            }
        }

        snapshot = d
        var out: [String] = []
        out.append("image: \(d.imageState) - \(d.imageDetail)")
        out.append("jit: \(d.jitState) - \(d.jitDetail)")
        out.append("qemu: \(d.qemuState) - \(d.qemuDetail)")
        out.append("boot: \(d.bootState) - \(d.bootDetail)")
        out.append("ui: \(d.uiState) - \(d.uiDetail)")
        out.append("failure: \(d.failureReason)")
        lines = out
    }
}
"""
    if "struct KFNDiagnostics" not in s:
        s = s.replace(marker, inject + marker, 1)

    # Apply selected DPI after guest is ready.
    old = r"""                        HuskLog.log("bridge", "guest is ready after \(attempt) attempts")
                        // Take the connection now and never let go. New
                        // connections worked for the first hundred seconds of
                        // the last session and not afterwards, so the moment the
                        // guest first answers is the moment to claim one.
                        GuestBridge.shared.holdConnection()
                        await self?.quietAbsentHardware()
                        await self?.refreshPackages()
                        await MainActor.run { self?.dumpDiagnostics() }
                        return
"""
    new = r"""                        HuskLog.log("bridge", "guest is ready after \(attempt) attempts")
                        // Take the connection now and never let go. New
                        // connections worked for the first hundred seconds of
                        // the last session and not afterwards, so the moment the
                        // guest first answers is the moment to claim one.
                        GuestBridge.shared.holdConnection()
                        await self?.quietAbsentHardware()
                        await self?.refreshPackages()
                        await self?.applyDisplaySettings()
                        await MainActor.run { self?.dumpDiagnostics() }
                        return
"""
    if old in s:
        s = s.replace(old, new, 1)
    elif "await self?.applyDisplaySettings()" not in s:
        raise SystemExit(f"patch anchor missing in {p} (applyDisplaySettings)")

    if "func applyDisplaySettings()" not in s:
        add = r"""
    /// Apply guest display density after boot using Android's own window manager.
    /// This runs inside the guest (adb shell equivalent), not on iOS.
    func applyDisplaySettings() async {
        let dpi = GuestImage.displayDPI
        guard dpi > 0 else { return }
        do {
            let out = try GuestBridge.shared.shell("wm density \(dpi); wm density", timeout: 20)
            HuskLog.log("bridge", "applied guest dpi \(dpi): \(out.trimmingCharacters(in: .whitespacesAndNewlines))")
        } catch {
            HuskLog.log("bridge", "could not apply guest dpi \(dpi): \(error.localizedDescription)")
        }
    }
"""
        s = s.replace("    /// Installed third-party packages -- the things a person actually put there.", add + "    /// Installed third-party packages -- the things a person actually put there.", 1)
    p.write_text(s)


def patch_content_view(root: Path) -> None:
    p = root / "src/app/Husk/ContentView.swift"
    s = p.read_text()
    old = """            if booting {
                BootScreen { withAnimation(.easeInOut(duration: 0.3)) { booting = false } }
                    .transition(.opacity)
                    .zIndex(3)
                    .onChange(of: host.isReady) { ready in
                        if ready { withAnimation(.easeInOut(duration: 0.45)) { booting = false } }
                    }
            }
"""
    new = """            if booting {
                BootScreen { withAnimation(.easeInOut(duration: 0.3)) { booting = false } }
                    .transition(.opacity)
                    .zIndex(3)
                    .onChange(of: host.isReady) { ready in
                        if ready {
                            withAnimation(.easeInOut(duration: 0.45)) { booting = false }
                            Task { await AndroidHost.shared.applyDisplaySettings() }
                        }
                    }
            }
"""
    if old in s:
        s = s.replace(old, new, 1)
    p.write_text(s)


def patch_settings(root: Path) -> None:
    p = root / "src/app/Husk/SettingsTab.swift"
    s = p.read_text()


    # Add diagnostics page in Android Emulator section.
    if "KFNDiagnosticsView()" not in s:
        needle = '                row(AndroidSystemPage(), "apps.iphone", AndroidMark.green, "Android", "Experimental: full Android in an emulator")\n                row(InputSettings(), "hand.tap.fill", .indigo, "Input", "Screen, touch, keyboard")'
        repl = '                row(AndroidSystemPage(), "apps.iphone", AndroidMark.green, "Android", "Experimental: full Android in an emulator")\n                row(KFNDiagnosticsView(), "stethoscope", .red, "Diagnostics", "Boot, JIT, QEMU, image and failure reason")\n                row(InputSettings(), "hand.tap.fill", .indigo, "Input", "Screen, touch, keyboard")'
        if needle in s:
            s = s.replace(needle, repl, 1)
        else:
            needle2 = 'row(AndroidSystemPage(), "apps.iphone", AndroidMark.green, "Android", "Experimental: full Android in an emulator")'
            repl2 = 'row(AndroidSystemPage(), "apps.iphone", AndroidMark.green, "Android", "Experimental: full Android in an emulator")\n                row(KFNDiagnosticsView(), "stethoscope", .red, "Diagnostics", "Boot, JIT, QEMU, image and failure reason")'
            s = replace_once(s, needle2, repl2, p)

    # Replace InputSettings with KFN-aware version.
    start = "struct InputSettings: View {"
    end = "// MARK: - Network"
    if start not in s or end not in s:
        raise SystemExit(f"patch anchor missing in {p} (InputSettings)")
    replacement = r'''struct InputSettings: View {
    @State private var presetID = GuestImage.displayPresetID
    @State private var dpi = GuestImage.displayDPI
    @State private var landscapeGuest =
        UserDefaults.standard.bool(forKey: "husk.landscapeGuest")
    @ObservedObject private var host = AndroidHost.shared
    @State private var applying = false
    @State private var message: String?

    var body: some View {
        HuskForm {
            Section {
                Picker("Resolution", selection: $presetID) {
                    ForEach(GuestImage.displayPresets) { p in
                        Text(p.title).tag(p.id)
                    }
                }
                .onChange(of: presetID) { v in
                    GuestImage.displayPresetID = v
                    message = "Saved. Restart Android to apply the new panel size."
                }

                Picker("DPI", selection: $dpi) {
                    ForEach(GuestImage.dpiOptions, id: \.self) { v in
                        Text("\(v)").tag(v)
                    }
                }
                .onChange(of: dpi) { v in
                    GuestImage.displayDPI = v
                    message = "Saved. Apply now for a running guest, or it will apply on next boot."
                }

                HStack {
                    Button(applying ? "Applying…" : "Apply DPI now") {
                        applying = true
                        Task {
                            await host.applyDisplaySettings()
                            await MainActor.run {
                                applying = false
                                message = host.isReady ? "Requested guest density \(dpi)." : "Android is not ready yet; saved for next boot."
                            }
                        }
                    }
                    .disabled(applying)
                    Spacer()
                    Text("Recommended: 240")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("Display")
            } footer: {
                Text("iPhone X portrait defaults: 480x1040 @ 240 DPI. 360x776 and 720x1560 are available for testing. Resolution is applied when the guest starts; DPI is applied through Android's window manager after boot.")
            }

            Section {
                Picker("Orientation", selection: $landscapeGuest) {
                    Text("Portrait").tag(false)
                    Text("Landscape").tag(true)
                }
                .pickerStyle(.segmented)
                .onChange(of: landscapeGuest) { v in
                    UserDefaults.standard.set(v, forKey: "husk.landscapeGuest")
                }
            } header: {
                Text("Orientation")
            } footer: {
                Text("Portrait is recommended on iPhone X. Landscape creates a different guest panel and may require a cold boot/snapshot reset.")
            }

            if let message {
                Section {
                    Text(message).font(.footnote).foregroundStyle(.secondary)
                }
            }

            Section {
                DetailRow(label: "Running now", value: QemuRunner.shared.isRunning ? "\(QemuRunner.lastGuestRes.w) × \(QemuRunner.lastGuestRes.h)" : "not started")
                DetailRow(label: "Selected DPI", value: "\(dpi)")
            } header: {
                Text("Status")
            }
        }
        .huskForm()
        .navigationTitle("Input")
    }
}

struct KFNDiagnosticsView: View {
    @ObservedObject private var model = KFNDiagnosticsModel.shared
    @ObservedObject private var guest = GuestImage.shared
    @ObservedObject private var runner = QemuRunner.shared
    @ObservedObject private var host = AndroidHost.shared

    var body: some View {
        HuskForm {
            Section {
                diagRow("Android image", model.snapshot.imageState, model.snapshot.imageDetail)
                diagRow("JIT", model.snapshot.jitState, model.snapshot.jitDetail)
                diagRow("QEMU", model.snapshot.qemuState, model.snapshot.qemuDetail)
                diagRow("Guest boot", model.snapshot.bootState, model.snapshot.bootDetail)
                diagRow("Android UI", model.snapshot.uiState, model.snapshot.uiDetail)
            } header: { Text("Status") }

            Section {
                Text(model.snapshot.failureReason)
                    .font(.footnote)
                    .foregroundStyle(model.snapshot.failureReason == "No fatal error detected." ? .secondary : .red)
            } header: { Text("Exact failure reason") }

            Section {
                DetailRow(label: "Guest memory", value: QemuRunner.shared.lastGuestMiB > 0 ? "\(QemuRunner.shared.lastGuestMiB) MiB" : "not started")
                DetailRow(label: "Display", value: runner.displayKind == .gl ? "GL" : runner.displayKind == .software ? "software" : "undecided")
                DetailRow(label: "Boot progress", value: "\(runner.bootProgress)%")
                DetailRow(label: "Resolution", value: "\(QemuRunner.lastGuestRes.w)x\(QemuRunner.lastGuestRes.h)")
                DetailRow(label: "DPI", value: "\(GuestImage.displayDPI)")
                DetailRow(label: "Setup", value: runner.setupMessage ?? "—")
            } header: { Text("Details") }

            Section {
                Button("Refresh") { model.refresh() }
            }
        }
        .huskForm()
        .navigationTitle("Diagnostics")
        .onAppear { model.refresh() }
        .onChange(of: guest.state) { _ in model.refresh() }
        .onChange(of: runner.bootProgress) { _ in model.refresh() }
        .onChange(of: runner.displayKind) { _ in model.refresh() }
        .onChange(of: host.isReady) { _ in model.refresh() }
        .onChange(of: host.status) { _ in model.refresh() }
    }

    private func diagRow(_ title: String, _ value: String, _ detail: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title)
                Spacer()
                Text(value).foregroundStyle(.secondary)
            }
            if !detail.isEmpty {
                Text(detail).font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

'''
    s = s[:s.index(start)] + replacement + s[s.index(end):]
    p.write_text(s)


def main() -> None:
    if len(sys.argv) != 2:
        raise SystemExit("Usage: apply_source_patches.py HUSK_CHECKOUT")
    root = Path(sys.argv[1]).resolve()
    # basic sanity
    if not (root / "src/app/Husk/GuestImage.swift").exists():
        raise SystemExit(f"Not a Husk checkout: {root}")
    patch_guest_image(root)
    patch_qemu_runner(root)
    patch_bridge(root)
    patch_content_view(root)
    patch_settings(root)
    print("KFN Droid source patches applied")


if __name__ == "__main__":
    main()
