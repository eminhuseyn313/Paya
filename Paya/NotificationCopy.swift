import Foundation
import UserNotifications

// MARK: - Backlog T4 A (Emin, Dec 24): every notification is a short title,
// one line and one button, in plain words. No medical jargon on the lock screen
// ("flare risk" becomes "take it easy today"). Turkish/Russian were dropped by
// Emin, so they get the English line.

nonisolated enum NCopy {
    /// Same rule as Tr / DeepL10n (paya_language, else the phone). Callable from any thread,
    /// because notifications are built off the main actor too.
    private static var isAzerbaijani: Bool {
        let set = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = set == "system" ? (Locale.preferredLanguages.first ?? "en") : set
        return code.hasPrefix("az")
    }
    static func t(_ en: String, _ az: String) -> String { isAzerbaijani ? az : en }
    static func f(_ en: String, _ az: String, _ args: CVarArg...) -> String { String(format: t(en, az), arguments: args) }

    /// One line that fits the lock screen: the first sentence, cut at about 90 characters.
    static func oneLine(_ s: String, max: Int = 90) -> String {
        var line = s.trimmingCharacters(in: .whitespacesAndNewlines)
        // "Risk: high — Your body needs rest" → keep the part that says what to do.
        if let r = line.range(of: " — ") {
            let after = String(line[r.upperBound...]).trimmingCharacters(in: .whitespaces)
            if !after.isEmpty { line = after }
        }
        if let dot = line.firstIndex(where: { $0 == "." || $0 == "!" || $0 == "?" }), line.distance(from: line.startIndex, to: dot) > 12 {
            line = String(line[...dot])
        }
        if line.count > max { line = String(line.prefix(max - 1)).trimmingCharacters(in: .whitespaces) + "…" }
        return line
    }

    // One button per notification.
    static let startCategory = "paya_start"   // "Başla": opens the workout
    static let viewCategory = "paya_view"     // "Bax": opens the screen
    static let doneCategory = "paya_done"     // "Etdim": closes it, nothing else

    static var categories: [UNNotificationCategory] {
        [UNNotificationCategory(identifier: startCategory,
                                actions: [UNNotificationAction(identifier: "paya_start_open", title: t("Start", "Başla"), options: [.foreground])],
                                intentIdentifiers: [], options: []),
         UNNotificationCategory(identifier: viewCategory,
                                actions: [UNNotificationAction(identifier: "paya_view_open", title: t("View", "Bax"), options: [.foreground])],
                                intentIdentifiers: [], options: []),
         UNNotificationCategory(identifier: doneCategory,
                                actions: [UNNotificationAction(identifier: "paya_done_ok", title: t("Done", "Etdim"), options: [])],
                                intentIdentifiers: [], options: [])]
    }
}
