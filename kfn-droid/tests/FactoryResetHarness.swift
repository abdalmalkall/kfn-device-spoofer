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
        print("PASS: pending-only reset, all local directories, no outside deletion, invalid marker ignored")
    }
}
