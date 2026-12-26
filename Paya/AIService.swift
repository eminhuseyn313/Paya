import Foundation
import SwiftUI

#if canImport(FoundationModels)
import FoundationModels
#endif

// MARK: - AI Service
// Unified interface for AI features. Apple Intelligence on the phone first, always (iOS 26+,
// Apple Intelligence on). Claude API only as a last fallback with the person's own key + consent.

@MainActor
@Observable
class AIService {

    static let shared = AIService()

    var lastError: String? = nil

    // MARK: - Capability check

    var isAppleIntelligenceAvailable: Bool {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            let model = SystemLanguageModel.default
            return model.availability == .available
        }
        #endif
        return false
    }

    var providerName: String {
        isAppleIntelligenceAvailable ? "Apple Intelligence" : "Claude"
    }

    var providerIcon: String {
        isAppleIntelligenceAvailable ? "brain" : "sparkles"
    }

    // MARK: - Generate

    /// Routes to the best available AI provider.
    /// - Parameters:
    ///   - system: System prompt / personality
    ///   - userMessage: The user's question
    ///   - apiKey: Claude API key
    ///   - requiresReasoning: Set true for tasks that must correctly
    ///     synthesize several structured facts into a coherent, specific
    ///     recommendation (e.g. "these 3 lifts stalled, this muscle is
    ///     under-volume, a deload is due — write a coaching note that
    ///     references the actual numbers"). Apple's on-device
    ///     SystemLanguageModel (~3B params) is built and documented for
    ///     lightweight text transformation — summarizing, rewriting tone,
    ///     proofreading — not open-ended multi-fact reasoning, and visibly
    ///     produces vaguer or occasionally incorrect output on that class of
    ///     task. When true and a Claude key is configured, Claude is tried
    ///     first and on-device is only the fallback if no key exists —
    ///     inverting the normal on-device-first preference for the tasks
    ///     where correctness matters more than the (real) privacy/cost
    ///     benefit of staying on-device.
    /// - Returns: Generated text or nil on failure
    /// Whether the user has consented to sending data to external AI APIs.
    /// Checked before every external call. On-device Apple Intelligence
    /// bypasses this — data never leaves the device.
    var externalAIAllowed: Bool {
        guard FeatureFlags.externalAI else { return false }  // v1: no external AI regardless of stored consent
        return UserDefaults.standard.bool(forKey: "hasConsentedToExternalAI")
    }

    func generate(
        system: String,
        userMessage: String,
        apiKey: String,
        requiresReasoning: Bool = false
    ) async -> String? {
        // Dec 25 (Emin: "For all parts need ai api, use apple ml ai to replace"): Apple Intelligence on the
        // phone is always tried first, for every task (requiresReasoning no longer sends to Claude first).
        // The cloud is used only as a last fallback, and only when the person typed their OWN Claude key in
        // Settings AND allowed external AI. With no key (everyone by default) nothing ever leaves the phone.
        // In a language Apple's model can't write (Azerbaijani) the model is not asked: callers show their
        // built-in text in that language.
        let lang = OnDeviceCoach.currentLanguage
        if isAppleIntelligenceAvailable, OnDeviceCoach.canWrite(lang) {
            // Dec 26: in Azerbaijani the phone model answers in English (it can't write Azerbaijani yet).
            let english = OnDeviceCoach.outputLanguage(lang) != lang
            if let result = await generateWithAppleIntelligence(
                system: english ? system + "\n\nWrite the whole answer in English." : system,
                userMessage: userMessage
            ), OnDeviceCoach.looksRight(result, language: lang) {
                return result
            }
        }

        // No own Claude key (the normal case): say the real on-device reason, in the app language.
        guard !apiKey.isEmpty else {
            lastError = !isAppleIntelligenceAvailable ? OnDeviceCoach.unavailableReason
                : !OnDeviceCoach.canWrite(lang) ? OnDeviceCoach.languageNotSupportedMessage
                : OnDeviceCoach.cannotWriteMessage
            return nil
        }

        // Fall back to Claude API (the person's own key) — requires explicit consent
        guard externalAIAllowed else {
            lastError = Tr.t("AI data sharing is not enabled. Turn on \"Allow External AI\" in Settings to use cloud-based AI features.")
            return nil
        }

        return await generateWithClaude(
            system: system,
            userMessage: userMessage,
            apiKey: apiKey
        )
    }

    // MARK: - Apple Intelligence

    private func generateWithAppleIntelligence(
        system: String,
        userMessage: String
    ) async -> String? {
        #if canImport(FoundationModels)
        if #available(iOS 26.0, *) {
            do {
                let session = LanguageModelSession(instructions: system)
                let response = try await session.respond(to: userMessage)
                return response.content
            } catch {
                lastError = Tr.f("Apple Intelligence error: %@", error.localizedDescription)
                return nil
            }
        }
        #endif
        return nil
    }

    // MARK: - Claude API

    private func generateWithClaude(
        system: String,
        userMessage: String,
        apiKey: String
    ) async -> String? {
        let body: [String: Any] = [
            "model": "claude-sonnet-4-20250514",
            "max_tokens": 1000,
            "system": system,
            "messages": [["role": "user", "content": userMessage]]
        ]

        guard let url = URL(string: "https://api.anthropic.com/v1/messages"),
              let bodyData = try? JSONSerialization.data(withJSONObject: body) else {
            lastError = Tr.t("Couldn't build the request.")
            return nil
        }

        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.setValue("2023-06-01", forHTTPHeaderField: "anthropic-version")
        request.httpBody = bodyData

        do {
            let (data, response) = try await URLSession.shared.data(for: request)

            if let http = response as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
                let apiMessage = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                    .flatMap { $0["error"] as? [String: Any] }
                    .flatMap { $0["message"] as? String }
                switch http.statusCode {
                case 401:
                    lastError = Tr.t("That Claude API key was rejected — check it in Settings.")
                case 429:
                    lastError = Tr.t("Claude API rate limit hit — try again in a moment.")
                default:
                    lastError = apiMessage ?? Tr.f("Claude API returned an error (%lld).", http.statusCode)
                }
                return nil
            }

            guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let content = json["content"] as? [[String: Any]],
                  let text = content.first?["text"] as? String else {
                lastError = Tr.t("Got an unexpected response shape back from Claude.")
                return nil
            }
            return text
        } catch {
            lastError = Tr.f("Network error: %@", error.localizedDescription)
            return nil
        }
    }
}
