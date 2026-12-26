import Foundation
#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - On-device helper (Apple Intelligence), optional
//
// The rule-based parser in FoodQuickLogic.swift reads "2 eggs and toast" with no AI at all.
// When it cannot read part of the sentence (for example a long sentence in another language,
// or "a bowl of that creamy tomato pasta"), Apple's on-device language model can REWRITE the
// sentence into simple lines ("2 egg", "1 slice bread"). The rewritten lines go through the
// same rule-based parser, so the numbers always come from the food list, never from the model.
//
// - Runs on the phone. Nothing is sent anywhere. No account, no key, no quota.
// - Needs iOS 26 and a phone with Apple Intelligence turned on. Otherwise this returns nil
//   and Quick Add just shows the foods it could read plus a "type calories" fallback.
enum OnDeviceFoodRewriter {

    static var isAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            if case .available = SystemLanguageModel.default.availability { return true }
        }
        #endif
        return false
    }

    /// Returns simple lines like "2 egg", one food per line, or nil when the model is not available.
    static func rewrite(_ text: String) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            guard case .available = SystemLanguageModel.default.availability else { return nil }
            let session = LanguageModelSession(instructions: """
            You turn a short description of food someone ate into a plain list. \
            Write one food per line in this exact form: <number> <unit> <food name in English>. \
            Units you may use: g, ml, cup, tbsp, tsp, slice, piece, handful, bowl, glass. \
            If the amount is not said, write 1. Use common English food names (for example egg, bread, rice, chicken breast). \
            Do not add foods that were not mentioned. Output only the lines.
            """)
            do {
                let response = try await session.respond(to: text)
                return response.content
            } catch {
                return nil
            }
        }
        #endif
        return nil
    }
}
