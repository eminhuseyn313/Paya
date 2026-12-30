import Foundation

// MARK: - Fill a past workout from text (Dec 30)
// Emin couldn't log his Dec 28 workout (adding from the library mid-session failed) and wrote it as text:
//   "Bench press machine 15,30,40- 12x, Amrap 40 6x"
//   "Cable upfront shoulder 25,30kq -12x,30kq -11x, drop 15kq-6x"
// "Log Past Workout" can now read lines like these (one exercise per line) and fill the form, which he
// checks and saves. Both his way of writing and "Name: 15x12, 30x12" work.
//   - weights listed before "-12x" each get 12 reps
//   - "40x6" / "40 × 6" is one set
//   - "drop" / "amrap" before a set marks that set's type
// Pure (no SwiftUI / SwiftData) so it stays easy to test.

nonisolated enum WorkoutTextImport {

    struct ParsedSet: Equatable {
        var weightKg: Double
        var reps: Int
        var type: String   // "", "drop", "amrap"
    }

    struct ParsedExercise: Equatable {
        var name: String
        var sets: [ParsedSet]
    }

    static func parse(_ text: String) -> [ParsedExercise] {
        text.components(separatedBy: .newlines).compactMap(parseLine)
    }

    static func parseLine(_ raw: String) -> ParsedExercise? {
        var line = raw.trimmingCharacters(in: .whitespaces)
        // List markers: "- [ ]", "- [x]", "-", "•", "*", "1."
        for prefix in ["- [ ]", "- [x]", "- [X]", "[ ]", "[x]", "-", "•", "*"] where line.hasPrefix(prefix) {
            line = String(line.dropFirst(prefix.count)).trimmingCharacters(in: .whitespaces)
            break
        }
        if let r = line.range(of: #"^\d+[.)]\s+"#, options: .regularExpression) { line.removeSubrange(r) }
        guard let firstDigit = line.firstIndex(where: { $0.isNumber }) else { return nil }
        var name = String(line[..<firstDigit])
        // A word like "drop" / "amrap" right before the first number belongs to the sets, not the name.
        var leadingType = ""
        if let r = name.range(of: #"(?i)\b(drop|amrap)\s*$"#, options: .regularExpression) {
            leadingType = name[r].trimmingCharacters(in: .whitespaces).lowercased()
            name.removeSubrange(r)
        }
        name = name.trimmingCharacters(in: CharacterSet(charactersIn: " -–—:·,"))
        guard !name.isEmpty else { return nil }
        let sets = parseSets(String(line[firstDigit...]).lowercased(), leadingType: leadingType)
        guard !sets.isEmpty else { return nil }
        return ParsedExercise(name: tidyName(name), sets: sets)
    }

    /// Reads the sets part of a line.
    static func parseSets(_ s: String, leadingType: String = "") -> [ParsedSet] {
        // pair "40x6" | reps "12x" (no number right after) | word | weight
        let pattern = #"(\d+(?:\.\d+)?)\s*(?:kq|kg)?\s*[x×]\s*(\d+)|(\d+)\s*[x×](?!\s*\d)|(drop|amrap)|(\d+(?:\.\d+)?)"#
        guard let re = try? NSRegularExpression(pattern: pattern) else { return [] }
        let ns = s as NSString
        var out: [ParsedSet] = []
        var pending: [(kg: Double, type: String)] = []   // weights waiting for their "-12x"
        var type = leadingType                            // "drop" / "amrap" for the next weight
        func str(_ m: NSTextCheckingResult, _ i: Int) -> String? {
            let r = m.range(at: i)
            return r.location == NSNotFound ? nil : ns.substring(with: r)
        }
        for m in re.matches(in: s, range: NSRange(location: 0, length: ns.length)) {
            if let w = str(m, 1), let r = str(m, 2), let kg = Double(w), let reps = Int(r) {
                for p in pending { out.append(ParsedSet(weightKg: p.kg, reps: reps, type: p.type)) }
                pending = []
                out.append(ParsedSet(weightKg: kg, reps: reps, type: type))
                type = ""
            } else if let r = str(m, 3), let reps = Int(r) {
                for p in pending { out.append(ParsedSet(weightKg: p.kg, reps: reps, type: p.type)) }
                pending = []
                type = ""
            } else if let word = str(m, 4) {
                type = word
            } else if let w = str(m, 5), let kg = Double(w) {
                pending.append((kg, type))
                type = ""
            }
        }
        return out
    }

    /// "Romaniammdeadlift" → "Romanian deadlift"; first letter capital.
    static func tidyName(_ n: String) -> String {
        var s = n.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
        let fixes = ["romaniammdeadlift": "Romanian deadlift", "romaniandeadlift": "Romanian deadlift",
                     "romanian dedlift": "Romanian deadlift"]
        if let f = fixes[s.lowercased()] { s = f }
        return s.prefix(1).uppercased() + s.dropFirst()
    }

    // MARK: Name matching

    private static let stop: Set<String> = ["the", "for", "with", "a", "of", "on", "to"]
    private static let synonyms: [String: String] = [
        "pushdown": "pushdown", "push": "pushdown", "down": "",
        "db": "dumbbell", "dumbbells": "dumbbell", "bb": "barbell",
        "upfront": "front", "frontal": "front",
        "triceps": "tricep", "biceps": "bicep",
        "rdl": "romanian", "deadlifts": "deadlift",
        "machines": "machine", "cables": "cable"
    ]

    static func words(_ name: String) -> Set<String> {
        let parts = name.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted).filter { !$0.isEmpty }
        return Set(parts.compactMap { w -> String? in
            if stop.contains(w) { return nil }
            let m = synonyms[w] ?? w
            return m.isEmpty ? nil : m
        })
    }

    /// The closest name from the person's own history / program, so the past workout lands on the same
    /// exercise (records, progress). Nil when nothing is close enough: the typed name is kept.
    static func bestMatch(for name: String, in known: [String]) -> String? {
        let a = words(name)
        guard !a.isEmpty else { return nil }
        var best: (String, Double)? = nil
        for k in known {
            let b = words(k)
            guard !b.isEmpty else { continue }
            let common = Double(a.intersection(b).count)
            let score = common / Double(a.union(b).count)
            if score >= 0.5, score > (best?.1 ?? 0) { best = (k, score) }
        }
        return best?.0
    }
}
