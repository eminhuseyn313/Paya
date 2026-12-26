import Foundation

/// Runtime translation for strings that are computed in code (engines, notifications,
/// status labels) and so never reach a SwiftUI `Text("literal")`. Reads the in-app
/// language ("paya_language") and looks the English text up in Localizable.xcstrings,
/// falling back to the English text itself. Exercise names are never passed through here.
nonisolated enum Tr {
    /// Dec 25: the language folder is found on disk once per language, not on every call.
    /// Tr.t runs many times per row, so the old disk lookup each time slowed long lists.
    private static let bundleLock = NSLock()
    nonisolated(unsafe) private static var bundleCache: [String: Bundle] = [:]
    static var bundle: Bundle {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        guard lang != "system" else { return .main }
        bundleLock.lock()
        defer { bundleLock.unlock() }
        if let cached = bundleCache[lang] { return cached }
        guard let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
              let b = Bundle(path: path) else { return .main }
        bundleCache[lang] = b
        return b
    }
    /// Author-year citations like "(Plews et al. 2024)" never belong on a card face. They are
    /// removed from every runtime string; the info sheets that show sources use `Tr.source`.
    private static let citation = try! NSRegularExpression(pattern: #"\s*\((?:[^()]*?\b(?:19|20)\d\d[a-z]?[^()]*?)\)"#)  // preflight-ok: constant pattern
    static func stripCitations(_ s: String) -> String {
        guard s.contains("19") || s.contains("20") else { return s }
        let r = NSRange(s.startIndex..., in: s)
        return citation.stringByReplacingMatches(in: s, range: r, withTemplate: "")
    }
    /// Same lookup, citations kept. Use only in "why" / info sheets.
    static func source(_ key: String) -> String {
        bundle.localizedString(forKey: key, value: key, table: nil)
    }

    /// Technical words → plain words for the active language (see Glossary.md). Catches strings
    /// that fall back to English and any term a translator left in.
    private static let jargonRegex = try! NSRegularExpression(pattern: #"\b(HRV|RPE/RIR|RPE|TRIMP|e?1RM|[Dd]eload)\b"#)  // preflight-ok: constant pattern
    private static let plain: [String: [String: String]] = [
        "en": ["hrv": "heart recovery", "rpe": "effort", "rpe/rir": "effort", "trimp": "training load", "1rm": "estimated max", "e1rm": "estimated max", "deload": "lighter week"],
        "tr": ["hrv": "kalp toparlanması", "rpe": "zorluk", "rpe/rir": "zorluk", "trimp": "antrenman yükü", "1rm": "tahmini maksimum", "e1rm": "tahmini maksimum", "deload": "hafif hafta"],
        "ru": ["hrv": "восстановление сердца", "rpe": "сложность", "rpe/rir": "сложность", "trimp": "тренировочная нагрузка", "1rm": "расчётный максимум", "e1rm": "расчётный максимум", "deload": "лёгкая неделя"],
        "az": ["hrv": "ürək bərpası", "rpe": "çətinlik", "rpe/rir": "çətinlik", "trimp": "məşq yükü", "1rm": "təxmini maksimum", "e1rm": "təxmini maksimum", "deload": "yüngül həftə"],
    ]
    private static func plainWords(_ s: String) -> String {
        guard s.contains("HRV") || s.contains("RPE") || s.contains("TRIMP") || s.contains("1RM") || s.lowercased().contains("deload") else { return s }
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let eff = (lang == "system" ? (Locale.preferredLanguages.first ?? "en") : lang).hasPrefix("az") ? "az" : "en"
        guard let map = plain[eff] ?? plain["en"] else { return s }
        var out = s
        let matches = jargonRegex.matches(in: s, range: NSRange(s.startIndex..., in: s)).reversed()
        for m in matches {
            guard let r = Range(m.range, in: out) else { continue }
            out.replaceSubrange(r, with: map[String(out[r]).lowercased()] ?? String(out[r]))
        }
        return out
    }

    /// Finished strings per (language, key). Tr.t runs hundreds of times per screen; the regex work
    /// and bundle lookup only need to happen once per string.
    private nonisolated(unsafe) static let cache: NSCache<NSString, NSString> = {
        let c = NSCache<NSString, NSString>(); c.countLimit = 6000; return c
    }()

    static func t(_ key: String) -> String {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let ck = "\(lang)|\(key)" as NSString
        if let hit = cache.object(forKey: ck) { return hit as String }
        let out = plainWords(stripCitations(bundle.localizedString(forKey: key, value: key, table: nil)))
        cache.setObject(out as NSString, forKey: ck)
        #if DEBUG
        noteMissing(key, result: out)
        checkJargon(out)
        #endif
        return out
    }

    #if DEBUG
    /// Debug builds only: when the app language is not English and a string comes back unchanged,
    /// print it once ("L10N MISSING"). Filter the Xcode console on that to find English leaks.
    /// Exercise names, numbers and one-word proper names are skipped on purpose.
    nonisolated(unsafe) private static var reported = Set<String>()
    /// Tr.t is called from many threads; this lock guards the two debug sets (reported, jargonSeen).
    private static let debugLock = NSLock()
    private static func noteMissing(_ key: String, result: String) {
        // Cheap checks first: this runs on every Tr.t call in debug builds.
        guard result == key, key.count > 3,
              key.contains(" ") || key.first?.isUppercase == true else { return }
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let effective = lang == "system" ? (Locale.preferredLanguages.first ?? "en") : lang
        guard !effective.hasPrefix("en") else { return }
        debugLock.lock()
        let seen = reported.contains(key)
        debugLock.unlock()
        guard !seen else { return }
        // A catalog entry that is deliberately the same word (exercise names, "Stress") is not missing.
        if bundle.localizedString(forKey: key, value: "\u{1}missing", table: nil) != "\u{1}missing" { return }
        debugLock.lock()
        reported.insert(key)
        debugLock.unlock()
        print("L10N MISSING [\(effective)]: \(key)")
    }

    /// Debug only: technical words that must never reach a card face (see Glossary.md).
    /// Prints "JARGON" once per string shown to the user; filter the console on it.
    nonisolated(unsafe) private static var jargonSeen = Set<String>()
    static let jargon = ["HRV", "RPE", "RIR", "TRIMP", "1RM", "e1RM", "deload", "Deload", "allostatic", "lnRMSSD", "baseline", "REM"]
    static func checkJargon(_ shown: String) {
        guard jargon.contains(where: { shown.contains($0) }) else { return }
        debugLock.lock()
        let isNew = jargonSeen.insert(shown).inserted
        debugLock.unlock()
        guard isNew else { return }
        print("JARGON on screen: \(shown)")
    }
    #endif
    /// Display-only exercise name: translated when Localizable has an entry, else the English
    /// seed name. Never use the result as a data key (history matches on the English name).
    static func exercise(_ name: String) -> String { t(name) }
    /// `Tr.f("%@ is low", name)` — translated format string, then arguments applied.
    static func f(_ key: String, _ args: CVarArg...) -> String {
        let translated = t(key)
        // A translation whose %@ / %lld do not fit the arguments used to crash the app (Dec 25: the
        // share poster). Check first; if it does not fit, fall back to the English text, and if even
        // that does not fit, print it as is. Never crash for words.
        if formatFits(translated, args) { return String(format: translated, arguments: args) }
        if formatFits(key, args) { return String(format: key, arguments: args) }
        return key
    }

    private static let specRegex = try? NSRegularExpression(pattern: #"%(?:(\d+)\$)?[-+ 0#]*(?:\d+)?(?:\.\d+)?(hh|h|ll|l|q|z|t|j)?([@dDiuUxXoOfeEgGcCsSp])"#)

    private static func formatFits(_ format: String, _ args: [CVarArg]) -> Bool {
        guard let re = specRegex else { return true }
        let ns = format.replacingOccurrences(of: "%%", with: "") as NSString
        var next = 0
        for m in re.matches(in: ns as String, range: NSRange(location: 0, length: ns.length)) {
            let idx: Int
            if m.range(at: 1).location != NSNotFound, let n = Int(ns.substring(with: m.range(at: 1))) { idx = n - 1 } else { idx = next; next += 1 }
            guard idx >= 0, idx < args.count else { return false }
            let conv = ns.substring(with: m.range(at: 3))
            let a = args[idx]
            switch conv {
            case "@", "s", "S":
                if a is NSNumber || !(a is String || a is NSObject) { return false }
            case "d", "D", "i", "u", "U", "x", "X", "o", "O", "c", "C", "p":
                if !(a is Int || a is Int8 || a is Int16 || a is Int32 || a is Int64 || a is UInt || a is UInt8 || a is UInt16 || a is UInt32 || a is UInt64 || a is NSNumber) { return false }
            default:   // f e E g G
                if !(a is Double || a is Float || a is CGFloat || a is NSNumber) { return false }
            }
        }
        return true
    }
}
