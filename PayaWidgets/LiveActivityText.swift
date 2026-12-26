import Foundation

// MARK: - Live Activity words (backlog wave 1, item 2)
// The widget target has no string catalog, so the lock screen showed "Log set", "REST"
// and "reps" in English. The app copies its language setting to the app group
// (LockScreenLanguage.share()); this reads it, falling back to the phone's language.

enum LAText {
    private static let table: [String: [String: String]] = [
        "Log set":   ["az": "Seti yaz",   "tr": "Seti kaydet",  "ru": "Записать подход", "en": "Log set"],
        "Rest":      ["az": "İstirahət",  "tr": "Dinlenme",     "ru": "Отдых",           "en": "Rest"],
        "Next":      ["az": "Növbəti",    "tr": "Sıradaki",     "ru": "Далее",           "en": "Next"],
        "Skip":      ["az": "Keç",        "tr": "Geç",          "ru": "Пропустить",      "en": "Skip"],
        "+15 s":     ["az": "+15 san",    "tr": "+15 sn",       "ru": "+15 с",           "en": "+15 s"],
        "reps":      ["az": "təkrar",     "tr": "tekrar",       "ru": "повт.",           "en": "reps"],
        "kg":        ["az": "kq",         "tr": "kg",           "ru": "кг",              "en": "kg"],
        "lb":        ["az": "lb",         "tr": "lb",           "ru": "фнт",             "en": "lb"],
        "Weight down": ["az": "Çəkini azalt", "tr": "Ağırlığı azalt", "ru": "Меньше вес", "en": "Weight down"],
        "Weight up":   ["az": "Çəkini artır", "tr": "Ağırlığı artır", "ru": "Больше вес", "en": "Weight up"],
        "Reps down":   ["az": "Təkrarı azalt", "tr": "Tekrarı azalt", "ru": "Меньше повторов", "en": "Reps down"],
        "Reps up":     ["az": "Təkrarı artır", "tr": "Tekrarı artır", "ru": "Больше повторов", "en": "Reps up"],
    ]

    static var lang: String {
        let saved = UserDefaults(suiteName: "group.Paya.Paya.shared")?.string(forKey: "paya_language") ?? "system"
        let code = saved == "system" ? (Locale.preferredLanguages.first ?? "en") : saved
        return code.hasPrefix("az") ? "az" : "en"   // Dec 25: only az and en
    }

    static func t(_ key: String) -> String {
        table[key]?[lang] ?? table[key]?["en"] ?? key
    }
}
