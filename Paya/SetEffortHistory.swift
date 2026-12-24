import Foundation

// Local, capped history of Set Effort Check reads, used only for the per-exercise
// trend in the set detail sheet. Medium/high-confidence reads only. Stored on
// device in UserDefaults; nothing is uploaded.

struct SetEffortRecord: Codable, Identifiable, Equatable {
    var id: String            // logged set's UUID, so re-evaluating a session never duplicates
    var date: Date
    var exercise: String
    var medianRepSeconds: Double?
    var velocityLossPercent: Double?
    var kind: String
    var confidence: Double
    /// Saved TrainingSession id, so a reopened session can read its effort reads back. nil for older records.
    var sessionId: String? = nil
    var setNumber: Int? = nil
    /// Logged weight (kg), so the same weight can be compared over weeks (Z2 hidden progress). nil for older records.
    var weightKg: Double? = nil
}

enum SetEffortHistory {
    static let key = "paya_set_effort_history_v1"
    private static let cap = 400

    static func all() -> [SetEffortRecord] {
        guard let data = UserDefaults.standard.data(forKey: key),
              let v = try? JSONDecoder().decode([SetEffortRecord].self, from: data) else { return [] }
        return v
    }

    static func upsert(_ records: [SetEffortRecord]) {
        guard !records.isEmpty else { return }
        var current = all()
        for r in records {
            if let i = current.firstIndex(where: { $0.id == r.id }) {
                var merged = r
                // A later re-evaluation without a session link must not erase the link.
                if merged.sessionId == nil { merged.sessionId = current[i].sessionId; merged.setNumber = current[i].setNumber }
                current[i] = merged
            } else { current.append(r) }
        }
        if current.count > cap { current.removeFirst(current.count - cap) }
        if let data = try? JSONEncoder().encode(current) { UserDefaults.standard.set(data, forKey: key) }
    }

    /// Per-session averages for one exercise, oldest first (last `limit` sessions).
    static func trend(exercise: String, limit: Int = 8) -> [(date: Date, repSeconds: Double?, velocityLoss: Double?)] {
        let mine = all().filter { $0.exercise == exercise }
        let byDay = Dictionary(grouping: mine) { Calendar.current.startOfDay(for: $0.date) }
        return byDay.keys.sorted().suffix(limit).map { day in
            let rs = byDay[day]!
            func avg(_ xs: [Double]) -> Double? { xs.isEmpty ? nil : xs.reduce(0, +) / Double(xs.count) }
            return (day, avg(rs.compactMap(\.medianRepSeconds)), avg(rs.compactMap(\.velocityLossPercent)))
        }
    }

    /// Effort kinds (SetEffortCheck.Kind case names) saved for one finished session.
    static func kinds(sessionId: UUID) -> [String] {
        let sid = sessionId.uuidString
        return all().filter { $0.sessionId == sid }.map(\.kind)
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}
