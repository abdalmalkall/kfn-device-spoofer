#!/usr/bin/env python3
"""Alpha9 low-memory boot mitigation, applied after alpha8."""
from pathlib import Path
import sys
from fix_alpha8 import change


def fix(root):
    change(root, "src/app/Husk/QemuRunner.swift", [
        ("    private var machineSmp: Int {\n        GuestImage.shared.hasShippedSnapshot ? GuestImage.shared.snapshotPins.smp\n                                            : GuestImage.defaultSmp\n    }", "    private var machineSmp: Int {\n        if KFNGuestDisplay.constrainedMemory { return 2 }\n        return GuestImage.shared.hasShippedSnapshot ? GuestImage.shared.snapshotPins.smp\n                                            : GuestImage.defaultSmp\n    }"),
        ("let target = available > 0 ? max(1024, min(1536, available - 512)) : 1024", "let target = available >= 1792 ? 1280 : 1024"),
        ("\"kfn-anonymous-v1-\" + machineStamp", "\"kfn-anonymous-v2-smp2-\" + machineStamp"),
        ("let floorMiB = 350", "let floorMiB = KFNGuestDisplay.constrainedMemory ? 220 : 350"),
        ("let newSize = max(768, QemuRunner.balloonTargetMiB\n                                         ?? QemuRunner.shared.lastGuestMiB) - shortfall", "let minimum = KFNGuestDisplay.constrainedMemory ? 1024 : 768\n                    let current = QemuRunner.balloonTargetMiB ?? QemuRunner.shared.lastGuestMiB\n                    let newSize = max(minimum, current - shortfall)"),
        ("if newSize >= 768, newSize != QemuRunner.balloonTargetMiB {", "if newSize < current, newSize != QemuRunner.balloonTargetMiB {"),
        ("if QemuRunner.shared.verbosity != .normal || line.contains(\"Kernel panic\")", "if line.contains(\"received SIGKILL\"), line.contains(\"Service 'zygote'\") {\n                        HuskLog.log(\"guest\", \"Android framework restarted: \\(line)\")\n                        DispatchQueue.main.async {\n                            QemuRunner.shared.kfnFailure = \"Android framework restarted during boot. See guest serial log.\"\n                        }\n                    }\n                    if QemuRunner.shared.verbosity != .normal || line.contains(\"Kernel panic\")"),
        ("QemuRunner.bootCompletedAt = Date()\n                        HuskLog.log(\"snap\",", "QemuRunner.bootCompletedAt = Date()\n                        DispatchQueue.main.async {\n                            if QemuRunner.shared.kfnFailure == \"Android framework restarted during boot. See guest serial log.\" {\n                                QemuRunner.shared.kfnFailure = nil\n                            }\n                        }\n                        HuskLog.log(\"snap\","),
    ])
    change(root, "src/app/Husk/ContentView.swift", [
        ("        runner.kfnFailure = nil\n        guard guest.state == .ready else {", "        runner.kfnFailure = nil\n        // One-time safe profile for older devices; only preferences change.\n        if KFNGuestDisplay.constrainedMemory {\n            let defaults = UserDefaults.standard\n            if !defaults.bool(forKey: \"kfn.alpha9.safeProfileApplied\") {\n                defaults.set(false, forKey: \"husk.sound\")\n                defaults.set(false, forKey: \"husk.customRes\")\n                defaults.set(\"360x776\", forKey: KFNGuestDisplay.resolutionKey)\n                defaults.set(160, forKey: KFNGuestDisplay.densityKey)\n                defaults.set(true, forKey: \"kfn.alpha9.safeProfileApplied\")\n                HuskLog.log(\"ui\", \"alpha9 low-memory profile: sound off, reduced display, two vCPUs\")\n            }\n        }\n        guard guest.state == .ready else {"),
        ("KeyCapture(active: $keyboard).frame(width: 0, height: 0)", "KeyCapture(active: $keyboard).frame(width: 1, height: 1).opacity(0.01).allowsHitTesting(false)"),
    ])
    change(root, "src/app/Husk/HuskBridgeFS.swift", [
        ("let property = try GuestBridge.shared.run(\"getprop sys.boot_completed\", timeout: 10)", "let property = try GuestBridge.shared.run(\"getprop sys.boot_completed\", timeout: 15)"),
        ("if Date() > deadline {\n                    throw BridgeError.timeout(\"waiting for `\\(command.prefix(60))`\")", "if Date() > deadline {\n                    dropControl(\"command timed out\")\n                    throw BridgeError.timeout(\"waiting for `\\(command.prefix(60))`\")"),
        ("let status = Int(out[r.upperBound...]\n                    .trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0", "let suffix = out[r.upperBound...]\n                guard let newline = suffix.firstIndex(of: \"\\n\"),\n                      let status = Int(suffix[..<newline].trimmingCharacters(in: .whitespacesAndNewlines)) else {\n                    if Date() > deadline {\n                        dropControl(\"incomplete shell response\")\n                        throw BridgeError.timeout(\"waiting for shell response marker\")\n                    }\n                    continue\n                }"),
    ])


if __name__ == "__main__":
    fix(Path(sys.argv[1]))
