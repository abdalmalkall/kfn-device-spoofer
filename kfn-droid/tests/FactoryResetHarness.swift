// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

@main
struct FactoryResetHarness {
    static func main() throws {
        let fm = FileManager.default
        let base = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString, isDirectory: true)
        defer { try? fm.removeItem(at: base) }
        let home = base.appendingPathComponent("KFN", isDirectory: true)
        let outside = base.appendingPathComponent("OtherApp-Save")
        try fm.createDirectory(at: home.appendingPathComponent("Documents/TranslationLayer"), withIntermediateDirectories: true)
        try fm.createDirectory(at: home.appendingPathComponent("Library/Caches"), withIntermediateDirectories: true)
        try fm.createDirectory(at: home.appendingPathComponent("tmp"), withIntermediateDirectories: true)
        try "save".write(to: home.appendingPathComponent("Documents/TranslationLayer/save.dat"), atomically: true, encoding: .utf8)
        try "android".write(to: home.appendingPathComponent("Documents/lineage-vda.qcow2"), atomically: true, encoding: .utf8)
        try "cache".write(to: home.appendingPathComponent("Library/Caches/cache"), atomically: true, encoding: .utf8)
        try "tmp".write(to: home.appendingPathComponent("tmp/payload"), atomically: true, encoding: .utf8)
        try "never delete".write(to: outside, atomically: true, encoding: .utf8)

        precondition(!KFNFactoryReset.performIfRequested(in: home))
        try KFNFactoryReset.request(in: home)
        precondition(KFNFactoryReset.isRequested(in: home))
        precondition(KFNFactoryReset.performIfRequested(in: home))
        precondition(!KFNFactoryReset.isRequested(in: home))
        for path in ["Documents/TranslationLayer/save.dat", "Documents/lineage-vda.qcow2",
                     "Library/Caches/cache", "tmp/payload"] {
            precondition(!fm.fileExists(atPath: home.appendingPathComponent(path).path))
        }
        let untouched = try String(contentsOf: outside, encoding: .utf8)
        precondition(untouched == "never delete")
        precondition(!KFNFactoryReset.performIfRequested(in: home))

        // An invalid marker must never trigger a destructive reset.
        try fm.createDirectory(at: home.appendingPathComponent("Library"), withIntermediateDirectories: true)
        try "wrong".write(to: home.appendingPathComponent("Library/.kfn-factory-reset-requested"),
                          atomically: true, encoding: .utf8)
        try "keep".write(to: home.appendingPathComponent("Documents/keep.dat"),
                         atomically: true, encoding: .utf8)
        precondition(!KFNFactoryReset.performIfRequested(in: home))
        precondition(fm.fileExists(atPath: home.appendingPathComponent("Documents/keep.dat").path))
        // A symlink substituted for tmp must stop the reset *before* even the
        // first Documents file is deleted; it must never touch another app.
        let invalid = home.appendingPathComponent("Library/.kfn-factory-reset-requested")
        try fm.removeItem(at: invalid)
        let outsideDir = base.appendingPathComponent("AnotherApp", isDirectory: true)
        try fm.createDirectory(at: outsideDir, withIntermediateDirectories: true)
        try "outside".write(to: outsideDir.appendingPathComponent("user-save"),
                               atomically: true, encoding: .utf8)
        let keep = home.appendingPathComponent("Documents/preserve-on-failed-reset")
        try "keep".write(to: keep, atomically: true, encoding: .utf8)
        try KFNFactoryReset.request(in: home)
        let tmp = home.appendingPathComponent("tmp")
        try fm.removeItem(at: tmp)
        try fm.createSymbolicLink(at: tmp, withDestinationURL: outsideDir)
        precondition(!KFNFactoryReset.performIfRequested(in: home))
        precondition(KFNFactoryReset.isRequested(in: home))
        precondition(fm.fileExists(atPath: keep.path))
        precondition(fm.fileExists(atPath: outsideDir.appendingPathComponent("user-save").path))
        try fm.removeItem(at: tmp)
        // Broken symlinks are reported as nonexistent by fileExists(atPath:),
        // but must also block the wipe to avoid leaving a dangerous redirect.
        try fm.createSymbolicLink(at: tmp, withDestinationURL: base.appendingPathComponent("MissingTarget"))
        precondition(!KFNFactoryReset.performIfRequested(in: home))
        precondition(fm.fileExists(atPath: keep.path))
        precondition(KFNFactoryReset.isRequested(in: home))
        try fm.removeItem(at: tmp)
        try fm.createDirectory(at: tmp, withIntermediateDirectories: true)
        precondition(KFNFactoryReset.performIfRequested(in: home))
        precondition(!fm.fileExists(atPath: keep.path))

        // Scheduling itself must reject a Library symlink rather than writing
        // a marker into another app's directory.
        let linkedHome = base.appendingPathComponent("SymlinkHome", isDirectory: true)
        try fm.createDirectory(at: linkedHome, withIntermediateDirectories: true)
        try fm.createSymbolicLink(at: linkedHome.appendingPathComponent("Library"),
                                  withDestinationURL: outsideDir)
        do {
            try KFNFactoryReset.request(in: linkedHome)
            preconditionFailure("Factory reset request followed a Library symlink")
        } catch {
            precondition(!fm.fileExists(atPath: outsideDir.appendingPathComponent(
                ".kfn-factory-reset-requested").path))
        }
        print("PASS: confirmed reset, symlink boundary checks, fail-closed preflight and retry")
    }
}
