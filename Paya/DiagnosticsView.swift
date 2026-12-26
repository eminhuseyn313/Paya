import SwiftUI

// Settings > About > Diagnostics: share the phone log and the last watch log in one file.
struct DiagnosticsView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var shareURL: URL?
    @State private var preview = ""
    @State private var requested = false

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Text("Records sync events between the phone and the watch (weights, sets, timings). No health or personal data. Share the file when something looks wrong.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
                Section {
                    Button {
                        WatchSessionManager.shared.requestWatchLogs()
                        requested = true
                        Task {
                            try? await Task.sleep(nanoseconds: 4_000_000_000)
                            prepare()
                        }
                    } label: {
                        Label("Request watch log", systemImage: "applewatch")
                    }
                    if requested {
                        Text("Asked the watch. Open the watch app and wait a few seconds, then share.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                    Button { prepare() } label: {
                        Label("Refresh", systemImage: "arrow.clockwise")
                    }
                    if let shareURL {
                        ShareLink(item: shareURL) {
                            Label("Share log", systemImage: "square.and.arrow.up")
                        }
                    }
                    Button(role: .destructive) {
                        DebugLog.clear()
                        try? FileManager.default.removeItem(at: DebugLog.receivedWatchLogURL)
                        prepare()
                    } label: {
                        Label("Clear logs", systemImage: "trash")
                    }
                }
                Section {
                    Text(verbatim: preview.isEmpty ? "—" : preview)
                        .font(.pulse(size: 13, weight: .medium, design: .monospaced))
                        .textSelection(.enabled)
                }
            }
            .navigationTitle("Diagnostics")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Close")) { dismiss() } } }
            .onAppear { prepare() }
        }
    }

    private func prepare() {
        let phone = DebugLog.read()
        let watch = (try? String(contentsOf: DebugLog.receivedWatchLogURL, encoding: .utf8)) ?? ""
        let combined = "===== PHONE LOG =====\n\(phone)\n\n===== WATCH LOG =====\n\(watch.isEmpty ? "(none received yet)\n" : watch)"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("paya-debug-log.txt")
        try? combined.write(to: url, atomically: true, encoding: .utf8)
        shareURL = url
        preview = String(combined.suffix(3000))
    }
}
