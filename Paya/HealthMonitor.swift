import Foundation
import os
import MetricKit

/// Crash and freeze black box (Dec 25). The app cannot be run here, so it records for itself what
/// happened right before a crash or a freeze, and shows it on the next launch:
///  - breadcrumbs: the last 40 steps (tab changes, sheets, cards) are saved as they happen;
///  - unclean exit: if the last run did not end normally, the breadcrumbs are printed (Xcode console)
///    and written to the debug log (Settings > Diagnostics > share);
///  - freeze watch: if the main thread is stuck for 2 s or more, that is logged with the last step;
///  - MetricKit: iOS itself delivers crash and hang reports with the exact code frames.
nonisolated enum HealthMonitor {
    private static let crumbKey = "paya_breadcrumbs"
    private static let cleanKey = "paya_clean_exit"
    private static let lock = NSLock()
    nonisolated(unsafe) private static var crumbs: [String] = []
    nonisolated(unsafe) private static var started = false
    nonisolated(unsafe) private static var lastBeat = Date().timeIntervalSince1970
    nonisolated(unsafe) private static var reportedHang = false
    nonisolated(unsafe) private static let subscriber = MetricSubscriber()

    /// Call once at launch.
    static func start() {
        guard !started else { return }
        started = true
        let d = UserDefaults.standard
        let prev = d.stringArray(forKey: crumbKey) ?? []
        if d.object(forKey: cleanKey) != nil, !d.bool(forKey: cleanKey), !prev.isEmpty {
            let text = "PREVIOUS RUN ENDED UNCLEANLY (crash, freeze-kill or memory). Last steps: " + prev.suffix(15).joined(separator: " > ")
            print("PAYA ⚠️ " + text)
            DebugLog.log("crash?", text)
        }
        d.set(false, forKey: cleanKey)
        crumbs = []
        MXMetricManager.shared.add(subscriber)
        startWatchdog()
        note("launch")
    }

    /// Call when the app goes to the background / comes back.
    static func setClean(_ clean: Bool) { UserDefaults.standard.set(clean, forKey: cleanKey) }

    /// One step, e.g. "tab Train", "sheet Share", "card Recovery". Cheap; safe from any thread.
    static func note(_ step: String) {
        lock.lock()
        crumbs.append(step)
        if crumbs.count > 40 { crumbs.removeFirst(crumbs.count - 40) }
        let copy = crumbs
        lock.unlock()
        UserDefaults.standard.set(copy, forKey: crumbKey)
    }

    private static var lastStep: String {
        lock.lock(); defer { lock.unlock() }
        return crumbs.last ?? "?"
    }

    /// A background thread asks the main thread to answer every 0.5 s. No answer for 2 s = a freeze.
    private static func startWatchdog() {
        DispatchQueue.main.async { lastBeat = Date().timeIntervalSince1970 }
        let t = Thread {
            while true {
                Thread.sleep(forTimeInterval: 0.5)   // preflight-ok: own background thread, never main
                DispatchQueue.main.async { lastBeat = Date().timeIntervalSince1970; reportedHang = false }
                Thread.sleep(forTimeInterval: 0.5)   // preflight-ok: own background thread, never main
                let stuck = Date().timeIntervalSince1970 - lastBeat
                if stuck >= 2, !reportedHang {
                    reportedHang = true
                    let msg = String(format: "MAIN THREAD STUCK %.1f s after step: %@", stuck, lastStep)
                    print("PAYA ⚠️ " + msg)
                    DebugLog.log("hang", msg)
                }
            }
        }
        t.name = "paya.watchdog"
        t.qualityOfService = .utility
        t.start()
    }

    final class MetricSubscriber: NSObject, MXMetricManagerSubscriber {
        func didReceive(_ payloads: [MXDiagnosticPayload]) {
            for p in payloads {
                for c in p.crashDiagnostics ?? [] { report("CRASH", c.jsonRepresentation(), c.terminationReason) }
                for h in p.hangDiagnostics ?? [] { report("HANG", h.jsonRepresentation(), nil) }
                for m in p.cpuExceptionDiagnostics ?? [] { report("CPU", m.jsonRepresentation(), nil) }
            }
        }
        private func report(_ kind: String, _ json: Data, _ reason: String?) {
            let text = String(data: json, encoding: .utf8) ?? ""
            let short = String(text.prefix(6000)).replacingOccurrences(of: "\\n", with: " ")
            print("PAYA ⚠️ iOS \(kind) REPORT \(reason ?? "")")
            DebugLog.log("metrickit", "\(kind) \(reason ?? "") \(short)")
        }
    }
}
