import WidgetKit
import SwiftUI

// MARK: - Readiness Complication
//
// Glanceable readiness score right on the watch face — no app open. The
// watch app has never had a complication despite the whole app existing;
// this was the single most-requested "watchOS-native" gap (see Whoop/Oura,
// which both lead with exactly this). Reads from an App Group snapshot the
// watch app writes on every WatchConnectivity update from the phone — see
// ComplicationSnapshotWriter.swift in the watch app target.

// Mirrors ComplicationSnapshotWriter.WatchComplicationSnapshot in the watch
// app target. Duplicated rather than shared across targets — same call as
// PayaWidgets' RecoveryWidget.swift made for the phone widget: this
// project's file-system-synchronized target groups make cross-target file
// membership more fragile than a small, deliberately-duplicated contract.
struct WatchComplicationSnapshot: Codable {
    var readinessScore: Int?
    var readinessBand: String?
    var sessionLabel: String?
    var waterMl: Int
    var waterTargetMl: Int
    var updatedAt: Date
    var nextSetText: String? = nil
    var briefing: String? = nil
}

struct ReadinessEntry: TimelineEntry {
    let date: Date
    let snapshot: WatchComplicationSnapshot?
}

struct ReadinessProvider: TimelineProvider {
    static let appGroupId = "group.Paya.Paya.shared"
    static let snapshotKey = "watch_complication_snapshot"

    func placeholder(in context: Context) -> ReadinessEntry {
        ReadinessEntry(date: .now, snapshot: WatchComplicationSnapshot(
            readinessScore: 78, readinessBand: "Steady", sessionLabel: "Push Day",
            waterMl: 1200, waterTargetMl: 2500, updatedAt: .now
        ))
    }

    func getSnapshot(in context: Context, completion: @escaping (ReadinessEntry) -> Void) {
        completion(ReadinessEntry(date: .now, snapshot: loadSnapshot()))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ReadinessEntry>) -> Void) {
        let entry = ReadinessEntry(date: .now, snapshot: loadSnapshot())
        // The watch app pushes a fresh snapshot + WidgetCenter reload on
        // every WatchConnectivity update, so this scheduled refresh is a
        // backstop for when the phone hasn't been reachable in a while —
        // not the primary update path.
        let nextUpdate = Calendar.current.date(byAdding: .hour, value: 1, to: .now) ?? .now.addingTimeInterval(3600)
        completion(Timeline(entries: [entry], policy: .after(nextUpdate)))
    }

    private func loadSnapshot() -> WatchComplicationSnapshot? {
        guard let defaults = UserDefaults(suiteName: Self.appGroupId),
              let data = defaults.data(forKey: Self.snapshotKey) else { return nil }
        return try? JSONDecoder().decode(WatchComplicationSnapshot.self, from: data)
    }
}

// MARK: - Views

private struct CompState { let word: String; let icon: String; let color: Color }

private func compState(_ score: Int) -> CompState {
    switch score {
    case 80...: return CompState(word: "Ready", icon: "checkmark.circle.fill", color: Color(red: 0.29, green: 0.90, blue: 0.54))
    case 60..<80: return CompState(word: "Good", icon: "circle.fill", color: Color(red: 0.24, green: 0.84, blue: 0.78))
    case 40..<60: return CompState(word: "Take it easier", icon: "minus.circle.fill", color: Color(red: 1.0, green: 0.71, blue: 0.28))
    default: return CompState(word: "Low", icon: "arrow.down.circle.fill", color: Color(red: 0.29, green: 0.61, blue: 1.0))
    }
}

struct ReadinessComplicationView: View {
    var entry: ReadinessEntry
    @Environment(\.widgetFamily) var family

    var body: some View {
        if let next = entry.snapshot?.nextSetText, family == .accessoryRectangular || family == .accessoryInline {
            // Active session: the most useful thing on the face is the next set.
            if family == .accessoryInline {
                Text("Next: \(next)")
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("NEXT SET")
                        .font(.system(size: 13, weight: .bold))
                        .foregroundStyle(.white.opacity(0.78))
                    Text(next)
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .lineLimit(2)
                    if let label = entry.snapshot?.sessionLabel {
                        Text(label).font(.system(size: 13)).foregroundStyle(.white.opacity(0.78)).lineLimit(1)
                    }
                }
            }
        } else if let snapshot = entry.snapshot, let score = snapshot.readinessScore {
            switch family {
            case .accessoryCircular:
                circular(score: score)
            case .accessoryRectangular:
                rectangular(snapshot: snapshot, score: score)
            case .accessoryInline:
                Text("Recovery \(score)\(snapshot.sessionLabel.map { " · \($0)" } ?? "")")
            case .accessoryCorner:
                Text("\(score)")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(compState(score).color)
                    .widgetLabel {
                        Gauge(value: Double(score), in: 0...100) { }
                            .tint(compState(score).color)
                    }
            @unknown default:
                Text("\(score)")
            }
        } else {
            Text("—")
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(.white.opacity(0.78))
        }
    }

    // Emin's watch pick 20A "Ölçü halqası" (Dec 23): a closed gauge ring around the
    // score with the small recovery icon on top of the number.
    private func circular(score: Int) -> some View {
        Gauge(value: Double(max(0, min(100, score))), in: 0...100) {
            Image(systemName: "bolt.heart.fill")
        } currentValueLabel: {
            VStack(spacing: 0) {
                Image(systemName: "bolt.heart.fill")
                    .font(.system(size: 10, weight: .semibold))
                    .widgetAccentable()
                Text("\(score)")
                    .font(.system(size: 17, weight: .bold, design: .rounded))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
            }
        }
        .gaugeStyle(.accessoryCircularCapacity)
        .tint(compState(score).color)
    }

    private func rectangular(snapshot: WatchComplicationSnapshot, score: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text("RECOVERY")
                .font(.system(size: 13, weight: .bold))
                .foregroundStyle(.white.opacity(0.78))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text("\(score)")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                let st = compState(score)
                Label(st.word, systemImage: st.icon)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(st.color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .widgetAccentable()
            }
            if let line = snapshot.briefing ?? snapshot.sessionLabel {
                Text(line)
                    .font(.system(size: 13))
                    .foregroundStyle(.white.opacity(0.78))
                    .lineLimit(2)
            }
        }
    }
}

struct ReadinessComplication: Widget {
    let kind: String = "PayaReadinessComplication"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: kind, provider: ReadinessProvider()) { entry in
            ReadinessComplicationView(entry: entry)
        }
        .configurationDisplayName("Recovery")
        .description("Your recovery score, right on your watch face.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline, .accessoryCorner])
    }
}
