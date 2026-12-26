import Foundation
import os

// MARK: - Debug log (phone + watch)
//
// Plain-text ring buffer on disk plus os.Logger. The SAME file exists in both
// targets ('Paya/DebugLog.swift' and 'PayaWatch Watch App/DebugLog.swift'); keep
// them identical. Log weights, ids and timings only, never personal data.
//
// Phone: Settings > Diagnostics shares the phone log and the last watch log.
// Watch: sends its log to the phone with transferFile on request.
nonisolated enum DebugLog {

    #if os(watchOS)
    static let device = "W"
    #else
    static let device = "P"
    #endif

    private static let logger = Logger(subsystem: Bundle.main.bundleIdentifier ?? "paya", category: "sync")
    private static let queue = DispatchQueue(label: "paya.debuglog")
    private static let maxLines = 2000
    private static let keepLines = 1500
    nonisolated(unsafe) private static var appendsSinceTrim = 0

    static var fileURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("debuglog-\(device).txt")
    }

    /// Where the phone stores the log it received from the watch.
    static var receivedWatchLogURL: URL {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("debuglog-W-received.txt")
    }

    static func log(_ category: String, _ message: String) {
        let now = Date()
        logger.log("[\(category, privacy: .public)] \(message, privacy: .private)")
        queue.async {
            let f = ISO8601DateFormatter()
            f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            let line = "\(f.string(from: now)) \(device) [\(category)] \(message)\n"
            append(line)
        }
    }

    private static func append(_ line: String) {
        guard let data = line.data(using: .utf8) else { return }
        let url = fileURL
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        if let handle = try? FileHandle(forWritingTo: url) {
            _ = try? handle.seekToEnd()
            try? handle.write(contentsOf: data)
            try? handle.close()
        }
        appendsSinceTrim += 1
        if appendsSinceTrim >= 250 {
            appendsSinceTrim = 0
            trim(url)
        }
    }

    private static func trim(_ url: URL) {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return }
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count > maxLines else { return }
        let kept = lines.suffix(keepLines).joined(separator: "\n") + "\n"
        try? kept.write(to: url, atomically: true, encoding: .utf8)
    }

    /// Current log text (call off the main thread if the log is large).
    static func read() -> String {
        queue.sync { (try? String(contentsOf: fileURL, encoding: .utf8)) ?? "" }
    }

    static func clear() {
        queue.sync { try? FileManager.default.removeItem(at: fileURL) }
    }

    /// A stable copy of the log for WCSession.transferFile (the live file keeps changing).
    static func snapshotForTransfer() -> URL? {
        queue.sync {
            guard let data = try? Data(contentsOf: fileURL), !data.isEmpty else { return nil }
            let tmp = FileManager.default.temporaryDirectory
                .appendingPathComponent("debuglog-\(device)-\(Int(Date().timeIntervalSince1970)).txt")
            do { try data.write(to: tmp); return tmp } catch { return nil }
        }
    }
}
