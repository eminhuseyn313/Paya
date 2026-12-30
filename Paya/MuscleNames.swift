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
    // MARK: Dec 30 (Emin's pick 12 B "Sıra nömrəsi"): a day without its own name shows its place in the program,
    // "1-ci məşq", "2-ci məşq" … in program order (not the weekday). A name the person typed stays as typed.

    /// Raw day name → place in the program (1-based), refreshed whenever the days are read (TrainingDayStore).
    private static var position: [String: Int] = [:]

    static func remember(_ names: [String]) {
        var m: [String: Int] = [:]
        for (i, n) in names.enumerated() where m[n] == nil { m[n] = i + 1 }
        position = m
    }

    /// Names Paya gave (ready-made programs, the starter days, "New day"), as opposed to a name the person typed.
    private static let given: Set<String> = {
        var s = Set(ProgramTemplates.all.flatMap { $0.days.map(\.name) })
        s.formUnion(["Day A", "Day B", "Day C", "Full body A", "Full body B", "Full body C", "Push Day", "Pull Day",
                     "Squat-dominant", "Hinge-dominant", "Squat-dominant full body", "Hinge-dominant full body", "New day", "Yeni gün"])
        return s
    }()

    static func isGiven(_ raw: String) -> Bool {
        if given.contains(raw) || raw == Tr.t("New day") { return true }
        // "Session A", "Session B" … (the starter days)
        if raw.hasPrefix("Session "), raw.count == 9 { return true }
        return false
    }

    /// "1-ci", "2-ci", "3-cü", "6-cı", "9-cu", "10-cu", "40-cı" (Azerbaijani ordinal suffix by the last sound).
    static func ordinalAZ(_ n: Int) -> String {
        let last = n % 10, tens = (n / 10) % 10
        let suffix: String
        switch last {
        case 1, 2, 5, 7, 8: suffix = "ci"
        case 3, 4: suffix = "cü"
        case 6: suffix = "cı"
        case 9: suffix = "cu"
        default:   // 10, 20 …: by the tens word (on, iyirmi, otuz, qırx, əlli, altmış, yetmiş, səksən, doxsan, yüz)
            switch tens {
            case 1, 3: suffix = "cu"
            case 2, 5, 7, 8: suffix = "ci"
            case 4, 6, 9: suffix = "cı"
            default: suffix = "cü"
            }
        }
        return "\(n)-\(suffix)"
    }

    /// "2-ci məşq" / "Workout 2".
    static func numbered(_ n: Int) -> String {
        NCopy.isAzerbaijani ? ordinalAZ(n) + " məşq" : "Workout \(n)"
    }

    /// When the caller knows the day's place (0-based), e.g. a ready-made program's preview.
    static func name(_ raw: String, index: Int) -> String {
        isGiven(raw) ? numbered(index + 1) : name(raw)
    }

    /// Top 3 muscles of a day by planned sets, in the app language ("Kürək · Bel · Triceps").
    static func tags(_ exercises: [ExerciseDefinition]) -> [String] {
        var out: [String] = []
        for c in TrainMuscles.setCounts(exercises) {
            let n = BodyLiveData.name(c.region)
            if !out.contains(n) { out.append(n) }
            if out.count == 3 { break }
        }
        return out
    }

    static func name(_ raw: String) -> String {
        if isGiven(raw), let n = position[raw] { return numbered(n) }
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
