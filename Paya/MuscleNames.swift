import Foundation

// MARK: - Muscle-group and day-label display names
//
// The program data stores English strings ("Chest", "Middle Back", "Side Delt",
// "Chest · Triceps"...). They were rendered with Text(verbatim:), so Train screens
// mixed English muscle names into Azerbaijani text. Everything here maps at DISPLAY
// time only: stored values, matching logic and exercise names are never changed
// (exercise names stay English by owner rule).

enum MuscleNames {

    /// Canonical English label for the spelling variants found in the exercise pool.
    private static let canonical: [String: String] = [
        "side delt": "Side Delts", "side delts": "Side Delts",
        "rear delt": "Rear Delts", "rear delts": "Rear Delts",
        "front delt": "Front Delts", "front delts": "Front Delts",
        "mid back": "Middle Back", "middle back": "Middle Back",
        "lats": "Lats", "lat": "Lats",
        "upper back": "Upper Back",
        "back": "Back muscles",
        "chest": "Chest", "quads": "Quads", "quadriceps": "Quads", "core": "Core", "hamstrings": "Hamstrings",
        "calves": "Calves", "biceps": "Biceps", "triceps": "Triceps",
        "shoulders": "Shoulders", "glutes": "Glutes", "cardio": "Cardio",
        "brachialis": "Brachialis", "forearms": "Forearms", "abs": "Abs", "traps": "Traps",
        "full body": "Full Body", "general": "General"
    ]

    /// "Chest · Triceps" -> translated part by part; unknown parts pass through unchanged.
    static func display(_ group: String) -> String {
        let parts = group.components(separatedBy: " · ")
        return parts.map { part in
            let trimmed = part.trimmingCharacters(in: .whitespaces)
            guard let key = canonical[trimmed.lowercased()] else { return Tr.t(trimmed) }
            return Tr.t(key)
        }.joined(separator: " · ")
    }
}

enum DayText {

    /// "Session A" -> "A sessiyası" style (name is user-editable, so only the default
    /// "Session X" pattern is templated; anything else goes through Tr.t unchanged).
    static func name(_ raw: String) -> String {
        if raw.hasPrefix("Session "), raw.count > 8 {
            return Tr.f("Session %@", String(raw.dropFirst(8)))
        }
        // "Upper Body 2" -> translate the base, keep the number.
        if let last = raw.split(separator: " ").last, Int(last) != nil, raw.count > last.count + 1 {
            let base = String(raw.dropLast(last.count + 1))
            return Tr.t(base) + " " + last
        }
        // Dec 26 (Emin's screenshot "Full body A"): a one-letter suffix keeps the letter, the base translates.
        let whole = Tr.t(raw)
        if whole == raw, let last = raw.split(separator: " ").last, last.count == 1,
           last.first?.isUppercase == true, raw.count > 2 {
            return Tr.t(String(raw.dropLast(2))) + " " + last
        }
        return whole
    }

    /// First word of the day name for the compact pill ("Session" -> translated).
    static func pillWord(_ raw: String) -> String {
        let first = raw.split(separator: " ").first.map(String.init) ?? raw
        return Tr.t(first)
    }

    /// Day focus ("Unilateral + posterior full body", "Push · Pull · Legs + Arms"):
    /// whole string first, then segment by segment so custom combinations still translate.
    static func focus(_ raw: String) -> String {
        let whole = Tr.t(raw)
        if whole != raw { return whole }
        var out = raw
        for sep in [" · ", " + ", "/"] {
            if out.contains(sep) {
                let joined = out.components(separatedBy: sep).map { segment -> String in
                    let s = segment.trimmingCharacters(in: .whitespaces)
                    return Tr.t(s)
                }.joined(separator: sep)
                out = joined
            }
        }
        return out
    }
}
