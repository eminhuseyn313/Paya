import Foundation

#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - Daily consultant on the iPhone itself (Apple Intelligence)
//
// No server, no Google, no sign-in, no monthly limit, and nothing leaves the phone, so no
// consent is needed. Needs iOS 26+ on an iPhone with Apple Intelligence turned on.
// The reply must be JSON in the same shape the server returns, so the same tolerant parser
// (DailyCoachMessage.fromServerJSON) reads it. If the model fails, the rule-based note stays.
// Honest limit: the on-device model is small and may not write Azerbaijani well.

@MainActor
enum OnDeviceCoach {

    static var isAvailable: Bool { AIService.shared.isAppleIntelligenceAvailable }

    /// Short text for the status line / test sheet when it is not available.
    static var unavailableReason: String {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            switch SystemLanguageModel.default.availability {
            case .available: return ""
            case .unavailable(let why):
                switch why {
                case .deviceNotEligible: return Tr.t("This iPhone does not support Apple Intelligence.")
                case .appleIntelligenceNotEnabled: return Tr.t("Turn on Apple Intelligence in iPhone Settings.")
                case .modelNotReady: return Tr.t("Apple Intelligence is still getting ready. Try again later.")
                @unknown default: return Tr.t("Apple Intelligence is not available.")
                }
            }
        }
        #endif
        return Tr.t("Needs iOS 26 or newer.")
    }

    /// The app language the card should write in (en / az / tr).
    static var currentLanguage: String {
        let raw = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        var code = ["en", "az", "tr"].contains(raw) ? raw : (Locale.current.language.languageCode?.identifier ?? "en")
        if !["en", "az", "tr"].contains(code) { code = "en" }
        return code
    }

    /// Apple's small model only writes well in languages Apple supports. Azerbaijani is not one of them,
    /// so in Azerbaijani the card uses the built-in Azerbaijani notes (or the cloud coach) instead.
    static func supports(language: String) -> Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) { return SystemLanguageModel.default.supportsLocale(Locale(identifier: language)) }
        #endif
        return false
    }

    /// True when Apple Intelligence is ready AND can write in the app language.
    static var isUsable: Bool { isAvailable && supports(language: currentLanguage) }

    private static let languageName: [String: String] = ["en": "English", "az": "Azerbaijani", "tr": "Turkish"]

    private static func system(language: String) -> String {
        let lang = languageName[language] ?? "English"
        return """
        You are a small team of careful wellness coaches: a nutritionist, a strength coach, a sleep and recovery coach, \
        a wellness note that always defers to the person's own doctor, and a habit coach. \
        You only get rounded numbers about one person. Use ONLY those numbers. Never diagnose, never give medical advice, \
        never mention pills or doses. Be warm, short, plain and positive. Never lead with a negative number. \
        Never use the words: lapse, danger, optimal, immediately, overreaching, risk, safe. \
        If a number is missing, say nothing about it. Write in \(lang).
        """
    }

    private static func json(_ o: [String: Any]) -> String {
        guard let d = try? JSONSerialization.data(withJSONObject: o, options: [.sortedKeys]),
              let s = String(data: d, encoding: .utf8) else { return "{}" }
        return s
    }

    /// Returns JSON text for DailyCoachMessage.fromServerJSON, or nil.
    static func daily(_ summary: DailyCoachSummary) async -> String? {
        let prompt = """
        Here are the rounded numbers (JSON): \(json(summary.payload(task: "daily")))

        Reply with ONLY one JSON object, no other text, with exactly these keys:
        {"headline": "max 8 words",
         "team_summary": "one sentence: what to do today, max 20 words",
         "wins": ["one short real win from the numbers"],
         "panel": [
           {"role": "nutritionist", "note": "max 25 words"},
           {"role": "strength coach", "note": "max 25 words"},
           {"role": "sleep and recovery coach", "note": "max 25 words"},
           {"role": "wellness note", "note": "max 25 words, remind them their own doctor has the final say"},
           {"role": "habit coach", "note": "max 25 words"}],
         "question_for_tomorrow": "one short question"}
        """
        return await respond(system: system(language: summary.language), prompt: prompt)
    }

    /// Returns JSON text for DailyCoachMessage.answerFromServerJSON, or nil.
    static func answer(_ q: DailyCoachQuestion, _ summary: DailyCoachSummary) async -> String? {
        let prompt = """
        Here are the rounded numbers (JSON): \(json(summary.payload(task: "followup", question: q.rawValue)))

        The person asks: "\(q.title)"
        Reply with ONLY one JSON object: {"answer": "max 40 words, plain, specific to the numbers"}
        """
        return await respond(system: system(language: summary.language), prompt: prompt)
    }

    private static func respond(system: String, prompt: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *), isAvailable {
            do {
                let session = LanguageModelSession(instructions: system)
                let r = try await session.respond(to: prompt)
                return r.content
            } catch {
                AIService.shared.lastError = error.localizedDescription
                return nil
            }
        }
        #endif
        return nil
    }
}
