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
        bundle.localizedString(forKey: key, value: key, table: nil)
    }
    /// Display-only exercise name: translated when Localizable has an entry, else the English
    /// seed name. Never use the result as a data key (history matches on the English name).
    static func exercise(_ name: String) -> String { t(name) }
    /// `Tr.f("%@ is low", name)` — translated format string, then arguments applied.
    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), arguments: args)
    }
}
