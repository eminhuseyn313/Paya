import AppIntents
import SwiftUI

// MARK: - Backlog wave 5 · 1B: lock screen effort chip (widget side)
// Identical intent declaration to Paya/Wave5Effort.swift so Button(intent:) compiles here;
// it runs in the app's process.

extension Notification.Name {
    static let payaLockCorrectEffort = Notification.Name("payaLockCorrectEffort")
}

struct CorrectEffortIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Correct set effort"
    static var isDiscoverable: Bool = false
    init() {}
    func perform() async throws -> some IntentResult {
        await MainActor.run { NotificationCenter.default.post(name: .payaLockCorrectEffort, object: nil) }
        return .result()
    }
}

/// During rest: "Hard · HR 168" and one button to correct it. Hidden when there is no read.
struct EffortLockChip: View {
    let state: PayaSessionActivityAttributes.ContentState

    private static let words: [String: [String: String]] = [
        "easy": ["az": "Asan", "tr": "Kolay", "ru": "Легко", "en": "Easy"],
        "ok": ["az": "Orta", "tr": "Orta", "ru": "Средне", "en": "OK"],
        "hard": ["az": "Ağır", "tr": "Zor", "ru": "Тяжело", "en": "Hard"],
        "HR": ["az": "nəbz", "tr": "nabız", "ru": "пульс", "en": "HR"],
        "It was easy": ["az": "Asan idi", "tr": "Kolaydı", "ru": "Было легко", "en": "It was easy"],
        "It was hard": ["az": "Ağır idi", "tr": "Zordu", "ru": "Было тяжело", "en": "It was hard"],
        "you fixed it": ["az": "sən düzəltdin", "tr": "düzelttin", "ru": "исправлено", "en": "you fixed it"],
    ]
    private func t(_ k: String) -> String { Self.words[k]?[LAText.lang] ?? Self.words[k]?["en"] ?? k }

    var body: some View {
        if let raw = state.effortRaw {
            let corrected = raw.hasSuffix("*")
            let level = raw.replacingOccurrences(of: "*", with: "")
            let color: Color = level == "hard" ? Color(red: 0.97, green: 0.44, blue: 0.44)
                : level == "ok" ? Color(red: 0.98, green: 0.75, blue: 0.14) : Color(red: 0.29, green: 0.87, blue: 0.5)
            HStack(spacing: 8) {
                Text(verbatim: t(level) + (corrected ? " · " + t("you fixed it") : state.effortBPM.map { " · \(t("HR")) \($0)" } ?? ""))
                    .font(.system(size: 13, weight: .bold))
                    .foregroundColor(color)
                    .padding(.horizontal, 8).padding(.vertical, 3)
                    .background(color.opacity(0.16), in: Capsule())
                    .lineLimit(1)
                Spacer(minLength: 0)
                if !corrected {
                    Button(intent: CorrectEffortIntent()) {
                        Text(verbatim: level == "easy" ? t("It was hard") : t("It was easy"))
                            .font(.system(size: 13, weight: .semibold))
                            .frame(minHeight: 26)
                    }
                    .buttonStyle(.bordered).tint(.white)
                }
            }
        }
    }
}
