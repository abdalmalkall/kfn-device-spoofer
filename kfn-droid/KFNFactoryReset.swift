// SPDX-License-Identifier: GPL-2.0-or-later
import Foundation

/// A reset request is consumed at the next cold launch, before logs, downloads,
/// Android, or a translation-layer game can open their files. No iOS-wide paths
/// or other applications' containers are touched.
enum KFNFactoryReset {
    private static let markerName = ".kfn-factory-reset-requested"
    private static let markerValue = "KFN_DROID_RESET_ALL_V1\n"

    static var appHome: URL { URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true) }

    private static func marker(in home: URL) -> URL {
        home.appendingPathComponent("Library", isDirectory: true)
            .appendingPathComponent(markerName)
    }

    static func isRequested(in home: URL = appHome) -> Bool {
        (try? String(contentsOf: marker(in: home), encoding: .utf8)) == markerValue
    }

    private static func isSymbolicLink(_ url: URL) -> Bool {
        (try? url.resourceValues(forKeys: [.isSymbolicLinkKey]))?.isSymbolicLink == true
    }

    static func request(in home: URL = appHome) throws {
        let library = home.appendingPathComponent("Library", isDirectory: true)
        // Do not create a reset marker outside the app container through a
        // substituted home or Library symlink.
        guard !isSymbolicLink(home), !isSymbolicLink(library) else {
            throw CocoaError(.fileWriteNoPermission)
        }
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        try markerValue.write(to: marker(in: home), atomically: true, encoding: .utf8)
    }

    /// Returns true only after all local data was removed. On failure, retain
    /// the marker and try again on the next cold launch; never claim success.
    @discardableResult
    static func performIfRequested(in home: URL = appHome) -> Bool {
        guard isRequested(in: home) else { return false }
        let fm = FileManager.default
        let resetMarker = marker(in: home).standardizedFileURL
        // Verify every root before removing even the first file. In particular,
        // a replaced tmp or Library symlink must not cause a partial reset.
        guard !isSymbolicLink(home), !isSymbolicLink(resetMarker) else { return false }
        for folder in ["Documents", "Library", "tmp"] {
            let directory = home.appendingPathComponent(folder, isDirectory: true)
            // A dangling symlink appears nonexistent to fileExists(atPath:).
            // Check the link first, so it cannot survive a claimed full wipe.
            guard !isSymbolicLink(directory) else { return false }
            guard fm.fileExists(atPath: directory.path) else { continue }
            guard (try? directory.resourceValues(forKeys: [.isDirectoryKey]))?.isDirectory == true else {
                return false
            }
        }
        for folder in ["Documents", "Library", "tmp"] {
            let directory = home.appendingPathComponent(folder, isDirectory: true)
            guard fm.fileExists(atPath: directory.path) else { continue }
            guard let entries = try? fm.contentsOfDirectory(at: directory,
                                                             includingPropertiesForKeys: nil) else {
                return false
            }
            for entry in entries {
                if entry.standardizedFileURL == resetMarker { continue }
                do { try fm.removeItem(at: entry) }
                catch { return false }
            }
        }
        // Preferences can be cached by iOS even if their plist was deleted.
        // Only clear the app's own domain and only on the actual app home.
        if home.standardizedFileURL == appHome.standardizedFileURL,
           let bundleID = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: bundleID)
        }
        do { try fm.removeItem(at: resetMarker) }
        catch { return false }
        return true
    }
}
