// SPDX-License-Identifier: GPL-2.0-or-later
#if canImport(CryptoKit)
import CryptoKit
#endif
import Foundation

@main
enum ImageTransferHarness {
    static func main() throws {
        let args = CommandLine.arguments
        let directory = URL(fileURLWithPath: args[2], isDirectory: true)
        let file = directory.appendingPathComponent("system.partial")
        let dest = directory.appendingPathComponent("system.qcow2")
        let image = KFNImageTransfer.Image(url: URL(string: args[1])!, sha256: args[4], size: Int64(args[3])!)
        let mode = args[5]
        let semaphore = DispatchSemaphore(value: 0)
        let result = directory.appendingPathComponent("result")
        let samples = directory.appendingPathComponent("samples")
        FileManager.default.createFile(atPath: samples.path, contents: nil)
        let trace = try FileHandle(forWritingTo: samples)
        defer { try? trace.close() }

        let transfer = KFNImageTransfer(image: image, file: file, available: {
            mode == "low-space" ? 0 : 4 * 1024 * 1024 * 1024
        }, progress: { bytes, _, stage in
            try? trace.write(contentsOf: Data("\(bytes) \(stage)\n".utf8))
        }, validate: { url in
            let input = try FileHandle(forReadingFrom: url)
            defer { try? input.close() }
            let header = try input.read(upToCount: 4)
            guard header == Data([0x51, 0x46, 0x49, 0xfb]) else {
                throw KFNImageTransfer.Failure("invalid QCOW2 magic: \(header.map { Array($0) } ?? [])")
            }
            let size = KFNImageTransfer.fileSize(url)
            guard size == image.size else {
                throw KFNImageTransfer.Failure("invalid QCOW2 size: \(size) instead of \(image.size)")
            }
            #if canImport(CryptoKit)
            try input.seek(toOffset: 0)
            var hash = SHA256()
            while let data = try input.read(upToCount: 1024 * 1024), !data.isEmpty {
                hash.update(data: data)
            }
            let digest = hash.finalize().map { String(format: "%02x", $0) }.joined()
            #else
            let process = Process()
            process.executableURL = URL(fileURLWithPath: "/usr/bin/sha256sum")
            process.arguments = [url.path]
            let pipe = Pipe()
            process.standardOutput = pipe
            try process.run()
            let output = pipe.fileHandleForReading.readDataToEndOfFile()
            process.waitUntilExit()
            guard process.terminationStatus == 0,
                  let digest = String(decoding: output, as: UTF8.self).split(separator: " ").first.map({ String($0) }) else {
                throw KFNImageTransfer.Failure("sha256sum failed")
            }
            #endif
            guard digest == image.sha256 else { throw KFNImageTransfer.Failure("SHA-256 mismatch") }
        }, completion: { outcome in
            let message: String
            do {
                let verified = try outcome.get()
                try KFNImageTransfer.install(verified, at: dest)
                message = "installed"
            } catch {
                message = error.localizedDescription
            }
            try? message.write(to: result, atomically: true, encoding: .utf8)
            semaphore.signal()
        })
        transfer.start()
        transfer.start()
        if mode == "pause" {
            DispatchQueue.global().asyncAfter(deadline: .now() + 1) { transfer.pause() }
        }
        guard semaphore.wait(timeout: .now() + 60) == .success else {
            throw KFNImageTransfer.Failure("transfer harness timed out")
        }
    }
}
