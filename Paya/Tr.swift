import Foundation

/// Runtime translation for strings that are computed in code (engines, notifications,
/// status labels) and so never reach a SwiftUI `Text("literal")`. Reads the in-app
/// language ("paya_language") and looks the English text up in Localizable.xcstrings,
/// falling back to the English text itself. Exercise names are never passed through here.
nonisolated enum Tr {
    static var bundle: Bundle {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        if lang != "system",
           let path = Bundle.main.path(forResource: lang, ofType: "lproj"),
           let b = Bundle(path: path) { return b }
        return .main
    }
    static func t(_ key: String) -> String {
        let out = bundle.localizedString(forKey: key, value: key, table: nil)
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
    private static func noteMissing(_ key: String, result: String) {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let effective = lang == "system" ? (Locale.preferredLanguages.first ?? "en") : lang
        guard !effective.hasPrefix("en"), result == key, key.count > 3,
              key.contains(" ") || key.first?.isUppercase == true,
              !reported.contains(key) else { return }
        reported.insert(key)
        print("L10N MISSING [\(effective)]: \(key)")
    }

    /// Debug only: technical words that must never reach a card face (see Glossary.md).
    /// Prints "JARGON" once per string shown to the user; filter the console on it.
    nonisolated(unsafe) private static var jargonSeen = Set<String>()
    static let jargon = ["HRV", "RPE", "RIR", "TRIMP", "1RM", "e1RM", "deload", "Deload", "allostatic", "lnRMSSD", "baseline", "REM"]
    static func checkJargon(_ shown: String) {
        guard !jargonSeen.contains(shown), jargon.contains(where: { shown.contains($0) }) else { return }
        jargonSeen.insert(shown)
        print("JARGON on screen: \(shown)")
    }
    #endif
    /// Display-only exercise name: translated when Localizable has an entry, else the English
    /// seed name. Never use the result as a data key (history matches on the English name).
    static func exercise(_ name: String) -> String { t(name) }
    /// `Tr.f("%@ is low", name)` — translated format string, then arguments applied.
    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }
}
