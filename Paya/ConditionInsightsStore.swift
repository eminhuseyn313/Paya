import Foundation
import SwiftData
import Observation

// MARK: - Condition insights store
//
// Gathers the day table, runs the ten pre-registered engines, applies
// Benjamini-Hochberg across every hypothesis test from every engine (so adding
// engines cannot quietly add false positives), and composes the items the card
// shows. Pure display layer: it never changes a score, an alert or a setting.
// The only writes are user-initiated (marking illness days, starting an experiment)
// and the humidity/temperature backfill into EnvironmentalReading.

@MainActor
@Observable
final class ConditionInsightsStore {

    static let shared = ConditionInsightsStore()

    typealias Snapshot = ConditionSnapshot

    private(set) var snapshot: Snapshot?
    private(set) var isLoading = false
    private let ttl: TimeInterval = 30 * 60

    func refresh(context: ModelContext, sexRaw: String, force: Bool = false) async {
        if !force, let s = snapshot, Date().timeIntervalSince(s.computedAt) < ttl { return }
        guard !isLoading else { return }
        isLoading = true
        defer { isLoading = false }
        snapshot = await Self.compute(context: context, sexRaw: sexRaw)
    }

    static func compute(context: ModelContext, sexRaw: String) async -> Snapshot {
        await ConditionWeatherBackfill.runIfNeeded(context: context)

        let female = sexRaw.lowercased() == "female"
        var luteal: Bool?
        var known = false
        if female {
            let o = await CycleAwareEngine.compute(sexRaw: sexRaw)
            known = o.isAvailable
            luteal = o.isAvailable ? (o.currentPhase == .luteal) : nil
        }
        let input = await ConditionDataGatherer.gather(context: context, female: female, luteal: luteal, cycleKnown: known)
        return analyze(input)
    }

    static func analyze(_ input: CIInput) -> Snapshot { ConditionCompose.analyze(input) }

    // MARK: User actions

    /// Marks today and the previous `days - 1` days as illness days (or clears them).
    /// Past days without a HealthLog are skipped - no empty log is invented for them.
    @discardableResult
    static func setIllness(_ on: Bool, days: Int, context: ModelContext) -> Int {
        let cal = Calendar.current
        let pid = ActiveProfile.id
        var changed = 0
        for off in 0..<max(1, days) {
            guard let day = cal.date(byAdding: .day, value: -off, to: cal.startOfDay(for: .now)),
                  let next = cal.date(byAdding: .day, value: 1, to: day) else { continue }
            let d = FetchDescriptor<HealthLog>(predicate: #Predicate<HealthLog> { $0.date >= day && $0.date < next && $0.profileId == pid })
            let logs = (try? context.fetch(d)) ?? []
            if logs.isEmpty {
                guard off == 0, on else { continue }
                let log = HealthLog(date: .now)
                log.profileId = pid
                log.isIllnessDay = true
                context.insert(log)
                changed += 1
            } else {
                for l in logs where l.isIllnessDay != on { l.isIllnessDay = on; changed += 1 }
            }
        }
        try? context.save()
        return changed
    }

    static func illnessDayCount(context: ModelContext) -> Int {
        let pid = ActiveProfile.id
        let d = FetchDescriptor<HealthLog>(predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.isIllnessDay == true })
        return (try? context.fetchCount(d)) ?? 0
    }

    static func startExperiment(_ e: CIExperiment, context: ModelContext) {
        ExperimentStore.add(title: e.title, metric: .jointPain, startDate: .now, notes: e.notes, context: context)
    }
}

// MARK: - Humidity / temperature backfill
//
// EnvironmentalReading only ever stored pressure and air quality, so the
// humidity/temperature half of the weather test would never fill. This fills the two
// optional fields from Open-Meteo's free forecast endpoint (daily means, up to 92
// past days) using the coordinates already stored on the readings, rounded to 2
// decimals. At most one request per day; any failure is silent and leaves the
// fields nil (the weather test then just says it is still collecting).
// Note: `relative_humidity_2m_mean` / `temperature_2m_mean` and `past_days` are
// Open-Meteo daily variables as best known; not verified against the live API here.

@MainActor
enum ConditionWeatherBackfill {

    private static let key = "paya_cond_weather_backfill_day"

    static func runIfNeeded(context: ModelContext) async {
        let cal = Calendar.current
        let todayKey = ISO8601DateFormatter().string(from: cal.startOfDay(for: .now))
        if UserDefaults.standard.string(forKey: key) == todayKey { return }

        let pid = ActiveProfile.id
        let since = cal.date(byAdding: .day, value: -90, to: cal.startOfDay(for: .now)) ?? .now
        let desc = FetchDescriptor<EnvironmentalReading>(predicate: #Predicate<EnvironmentalReading> { $0.date >= since && $0.profileId == pid },
                                                         sortBy: [SortDescriptor(\.date)])
        let rows = (try? context.fetch(desc)) ?? []
        let missing = rows.filter { $0.humidityPct == nil || $0.temperatureC == nil }
        guard let oldest = missing.first,
              let anchor = rows.last(where: { $0.latitude != nil && $0.longitude != nil }),
              let lat = anchor.latitude, let lon = anchor.longitude else { return }
        UserDefaults.standard.set(todayKey, forKey: key)

        let past = min(92, (cal.dateComponents([.day], from: oldest.date, to: .now).day ?? 0) + 1)
        let latS = String(format: "%.2f", lat), lonS = String(format: "%.2f", lon)
        let urlString = "https://api.open-meteo.com/v1/forecast?latitude=\(latS)&longitude=\(lonS)&daily=temperature_2m_mean,relative_humidity_2m_mean&past_days=\(past)&forecast_days=1&timezone=auto"
        guard let url = URL(string: urlString) else { return }
        do {
            let (data, _) = try await URLSession.shared.data(from: url)
            let r = try JSONDecoder().decode(Response.self, from: data)
            let f = DateFormatter()
            f.dateFormat = "yyyy-MM-dd"
            f.timeZone = .current
            var byDay: [Date: (h: Double?, t: Double?)] = [:]
            for (i, s) in r.daily.time.enumerated() {
                guard let date = f.date(from: s) else { continue }
                byDay[cal.startOfDay(for: date)] = (r.daily.relative_humidity_2m_mean?[safe: i] ?? nil,
                                                    r.daily.temperature_2m_mean?[safe: i] ?? nil)
            }
            for row in missing {
                guard let v = byDay[cal.startOfDay(for: row.date)] else { continue }
                if row.humidityPct == nil { row.humidityPct = v.h }
                if row.temperatureC == nil { row.temperatureC = v.t }
            }
            try? context.save()
        } catch { }
    }

    private struct Response: Decodable {
        struct Daily: Decodable {
            let time: [String]
            let temperature_2m_mean: [Double?]?
            let relative_humidity_2m_mean: [Double?]?
        }
        let daily: Daily
    }
}

private extension Array {
    subscript(safe i: Int) -> Element? { indices.contains(i) ? self[i] : nil }
}
