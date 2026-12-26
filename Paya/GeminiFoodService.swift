import Foundation

// MARK: - Gemini Food Service
//
// Free-form food description → estimated protein/calories, via Google's
// Gemini API (generous free tier — gemini-2.0-flash — so this doesn't need
// the paid Claude path the rest of the app's AI features fall back to).
//
// Voice input specifically uses Gemini's audio transcription (see
// transcribe(audioData:apiKey:) below), NOT Apple's on-device
// SFSpeechRecognizer — that framework has a fixed, Apple-controlled list of
// supported languages that excludes Azerbaijani (and others), so no app-side
// fix can make it recognize speech in those languages. Gemini has no such
// restriction.

enum GeminiFoodService {

    struct Estimate {
        let foodName: String
        let proteinG: Double
        let calories: Double
        let confidence: String
        let fatG: Double?
        let carbsG: Double?
        let fiberG: Double?
        let sugarG: Double?
        let sodiumMg: Double?
        let magnesiumMg: Double?
        let zincMg: Double?
        let ironMg: Double?
        let calciumMg: Double?
        let vitaminDMcg: Double?
        let potassiumMg: Double?
        let vitaminCMg: Double?

        func scaled(by fraction: Double) -> Estimate {
            Estimate(
                foodName: foodName,
                proteinG: proteinG * fraction,
                calories: calories * fraction,
                confidence: confidence,
                fatG: fatG.map { $0 * fraction },
                carbsG: carbsG.map { $0 * fraction },
                fiberG: fiberG.map { $0 * fraction },
                sugarG: sugarG.map { $0 * fraction },
                sodiumMg: sodiumMg.map { $0 * fraction },
                magnesiumMg: magnesiumMg.map { $0 * fraction },
                zincMg: zincMg.map { $0 * fraction },
                ironMg: ironMg.map { $0 * fraction },
                calciumMg: calciumMg.map { $0 * fraction },
                vitaminDMcg: vitaminDMcg.map { $0 * fraction },
                potassiumMg: potassiumMg.map { $0 * fraction },
                vitaminCMg: vitaminCMg.map { $0 * fraction }
            )
        }
    }

    enum ServiceError: LocalizedError {
        case noAPIKey
        case noConsent
        /// Google said the free allowance is used up (HTTP 429), on both models we try.
        case quotaExhausted
        /// Paya's own daily cap on AI food calls (protects a free Gemini allowance).
        case dailyLimit
        case requestFailed(String)
        case unparseable

        var errorDescription: String? {
            switch self {
            case .noAPIKey: return Tr.t("Add a free Gemini API key in Settings to use this.")
            case .noConsent: return Tr.t("Enable \"Allow External AI\" in Settings before using cloud-based food estimation.")
            case .quotaExhausted: return Tr.t("The free AI allowance is used up for now. Quick Add still works and costs nothing: type what you ate.")
            case .dailyLimit: return Tr.t("You have used today's AI food estimates. Quick Add is free: type what you ate.")
            case .requestFailed(let detail): return Tr.f("Gemini request failed: %@", detail)
            case .unparseable: return Tr.t("Couldn't read a food estimate from the response — try rephrasing.")
            }
        }
    }

    /// Guard: user must consent before any data leaves the device.
    private static func requireConsent() throws {
        guard UserDefaults.standard.bool(forKey: "hasConsentedToExternalAI") else {
            throw ServiceError.noConsent
        }
    }

    // MARK: Cost control (free Gemini allowance is small)
    //  1. same text asked before -> answered from the phone, no call
    //  2. Paya's own cap of 10 AI food calls per day
    //  3. on HTTP 429 try the lighter "flash-lite" model once (it has its own allowance)
    //  4. still 429 -> calm message that points to free Quick Add

    static let dailyCap = 10
    private static var dayKey: String { "paya_ai_food_calls_" + String(Int(Date().timeIntervalSince1970 / 86_400)) }

    static var dailyLimitReached: Bool { UserDefaults.standard.integer(forKey: dayKey) >= dailyCap }

    private static func recordUse() {
        let k = dayKey
        UserDefaults.standard.set(UserDefaults.standard.integer(forKey: k) + 1, forKey: k)
    }

    private enum AnswerCache {
        static let key = "paya_ai_food_answers_v1"
        static func norm(_ text: String) -> String { TextFold.words(text).joined(separator: " ") }
        static func get(_ text: String) -> Data? {
            let all = UserDefaults.standard.dictionary(forKey: key) as? [String: Data]
            return all?[norm(text)]
        }
        static func set(_ text: String, _ data: Data) {
            var all = (UserDefaults.standard.dictionary(forKey: key) as? [String: Data]) ?? [:]
            if all.count >= 30, let first = all.keys.first { all[first] = nil }
            all[norm(text)] = data
            UserDefaults.standard.set(all, forKey: key)
        }
    }

    // Google periodically retires dated model snapshots from the free tier;
    // "-latest" aliases keep resolving to whatever the current free-tier
    // model is instead of silently losing quota when a dated snapshot ages
    // out.
    private static let endpoint = "https://generativelanguage.googleapis.com/v1beta/models/gemini-flash-latest:generateContent"

    static func estimate(description: String, apiKey: String) async throws -> Estimate {
        try requireConsent()
        guard !apiKey.isEmpty else { throw ServiceError.noAPIKey }
        guard !description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw ServiceError.unparseable
        }
        if let cached = AnswerCache.get(description), let est = try? parseEstimate(from: cached) { return est }
        guard !dailyLimitReached else { throw ServiceError.dailyLimit }

        let system = """
        You are a nutrition estimation assistant. Given a free-text food description \
        (which may be informal, spoken, or missing exact quantities), estimate its \
        nutrition content. The description may be in ANY language, not just English — \
        including regional/local dishes (e.g. Azerbaijani, Turkish, Central Asian, or \
        any other regional cuisine). Use your knowledge of that cuisine's typical \
        ingredients and preparation to estimate accurately; do not default to a generic \
        Western-food guess just because the name is unfamiliar or non-English. Return \
        foodName in the same language/script the user described it in (transliterate \
        only if needed for readability), not translated to English. \
        Use standard nutrition-database values and common portion-size assumptions when \
        the description is vague (state that assumption in the confidence field). \
        Estimate all macronutrients and micronutrients listed below where you can do so \
        with reasonable confidence — omit (null) any you can't estimate reliably rather \
        than guessing. Respond with ONLY a JSON object, no other text, in exactly this shape: \
        {"foodName": "short name", "proteinG": number, "calories": number, \
        "fatG": number or null, "carbsG": number or null, "fiberG": number or null, \
        "sugarG": number or null, "sodiumMg": number or null, \
        "magnesiumMg": number or null, "zincMg": number or null, "ironMg": number or null, \
        "calciumMg": number or null, "vitaminDMcg": number or null, "potassiumMg": number or null, \
        "vitaminCMg": number or null, \
        "confidence": "one short sentence noting any assumption made"}
        """

        guard let url = URL(string: endpoint) else {
            throw ServiceError.requestFailed("bad URL")
        }

        let body: [String: Any] = [
            "contents": [
                ["role": "user", "parts": [["text": description]]]
            ],
            "systemInstruction": ["parts": [["text": system]]],
            "generationConfig": ["temperature": 0.2, "responseMimeType": "application/json"]
        ]

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")   // S-17: key in header, not URL
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await performWithRetry(request)
        try Self.checkResponse(response, data: data)
        let result = try parseEstimate(from: data)
        AnswerCache.set(description, data)
        recordUse()
        return result
    }

    /// Same estimate, from a photo of the plate instead of a typed
    /// description — barcode/label scanning only works for packaged food;
    /// this covers home cooking, restaurant plates, anything with no label
    /// at all. Gemini's multimodal input takes the image inline as base64,
    /// same endpoint as the text path.
    static func estimateFromImage(_ imageData: Data, apiKey: String, userComment: String? = nil) async throws -> Estimate {
        try requireConsent()
        guard !apiKey.isEmpty else { throw ServiceError.noAPIKey }
        guard !dailyLimitReached else { throw ServiceError.dailyLimit }

        let system = """
        You are a nutrition estimation assistant. Given a photo of a plate or \
        container of food, identify what's on it — including regional/local dishes from \
        any cuisine, not only common Western foods — and estimate its total nutrition \
        content. Use your knowledge of that cuisine's typical ingredients and \
        preparation rather than defaulting to a generic guess if the dish looks \
        unfamiliar. Use standard nutrition-database values \
        and reasonable portion-size assumptions from what's visible (state \
        that assumption in the confidence field). If multiple items are on \
        the plate, estimate the combined total. Estimate all macronutrients and \
        micronutrients listed below where you can do so with reasonable confidence — \
        omit (null) any you can't estimate reliably rather than guessing. \
        Respond with ONLY a JSON object, no other text, in exactly this shape: \
        {"foodName": "short name", "proteinG": number, "calories": number, \
        "fatG": number or null, "carbsG": number or null, "fiberG": number or null, \
        "sugarG": number or null, "sodiumMg": number or null, \
        "magnesiumMg": number or null, "zincMg": number or null, "ironMg": number or null, \
        "calciumMg": number or null, "vitaminDMcg": number or null, "potassiumMg": number or null, \
        "vitaminCMg": number or null, \
        "confidence": "one short sentence noting any assumption made"}
        """

        guard let url = URL(string: endpoint) else {
            throw ServiceError.requestFailed("bad URL")
        }

        let base64Image = imageData.base64EncodedString()
        var parts: [[String: Any]] = [
            ["inline_data": ["mime_type": "image/jpeg", "data": base64Image]]
        ]
        if let comment = userComment, !comment.isEmpty {
            parts.append(["text": "User note: \(comment)"])
        }
        let body: [String: Any] = [
            "contents": [
                ["role": "user", "parts": parts]
            ],
            "systemInstruction": ["parts": [["text": system]]],
            "generationConfig": ["temperature": 0.2, "responseMimeType": "application/json"]
        ]

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")   // S-17: key in header, not URL
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await performWithRetry(request)
        try Self.checkResponse(response, data: data)
        let result = try parseEstimate(from: data)
        recordUse()
        return result
    }

    /// Transcribes a short recorded audio clip in whatever language was
    /// spoken — including languages Apple's on-device SFSpeechRecognizer
    /// doesn't support at all (Azerbaijani among them). Returns plain text,
    /// which the caller drops into the same description field a typed
    /// entry would use, so the rest of the food-estimate flow is unchanged.
    static func transcribe(audioData: Data, apiKey: String) async throws -> String {
        try requireConsent()
        guard !apiKey.isEmpty else { throw ServiceError.noAPIKey }

        let system = """
        Transcribe the spoken audio exactly, in whatever language is spoken — do not \
        translate it. Respond with ONLY the transcribed text, nothing else: no quotes, \
        no commentary, no language labels.
        """

        guard let url = URL(string: endpoint) else {
            throw ServiceError.requestFailed("bad URL")
        }

        let base64Audio = audioData.base64EncodedString()
        let body: [String: Any] = [
            "contents": [
                ["role": "user", "parts": [
                    ["inline_data": ["mime_type": "audio/mp4", "data": base64Audio]]
                ]]
            ],
            "systemInstruction": ["parts": [["text": system]]],
            "generationConfig": ["temperature": 0.0]
        ]

        var request = URLRequest(url: url)
        request.setValue(apiKey, forHTTPHeaderField: "x-goog-api-key")   // S-17: key in header, not URL
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try? JSONSerialization.data(withJSONObject: body)

        let (data, response) = try await performWithRetry(request)
        try Self.checkResponse(response, data: data)

        guard
            let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let candidates = top["candidates"] as? [[String: Any]],
            let content = candidates.first?["content"] as? [String: Any],
            let parts = content["parts"] as? [[String: Any]],
            let text = parts.first?["text"] as? String
        else {
            throw ServiceError.unparseable
        }
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Gemini's free-tier flash model returns 503 ("model overloaded")
    /// fairly often under normal load — it's a transient capacity signal,
    /// not a real failure, and Google's own docs recommend retrying with
    /// backoff. Without this every 503 surfaced straight to the user as a
    /// dead end ("Gemini request failed: HTTP 503...") even though a retry
    /// a second later would usually have gone through fine.
    private static func performWithRetry(_ request: URLRequest, maxAttempts: Int = 4) async throws -> (Data, URLResponse) {
        var lastError: Error?
        for attempt in 0..<maxAttempts {
            do {
                let (data, response) = try await URLSession.shared.data(for: request)
                let status = (response as? HTTPURLResponse)?.statusCode ?? 200
                if status == 429, let lite = liteFallback(for: request) {
                    // The free allowance of this model is used up. The lighter model has its own allowance.
                    let (d2, r2) = try await URLSession.shared.data(for: lite)
                    return (d2, r2)
                }
                if status == 503, attempt < maxAttempts - 1 {
                    let backoff = pow(2.0, Double(attempt)) // 1s, 2s, 4s
                    try? await Task.sleep(nanoseconds: UInt64(backoff * 1_000_000_000))
                    continue
                }
                return (data, response)
            } catch {
                lastError = error
                if attempt < maxAttempts - 1 {
                    try? await Task.sleep(nanoseconds: UInt64(pow(2.0, Double(attempt)) * 1_000_000_000))
                    continue
                }
            }
        }
        throw ServiceError.requestFailed(lastError?.localizedDescription ?? Tr.t("unknown network error"))
    }

    private static func liteFallback(for request: URLRequest) -> URLRequest? {
        guard let url = request.url, url.absoluteString.contains("gemini-flash-latest"),
              let lite = URL(string: url.absoluteString.replacingOccurrences(of: "gemini-flash-latest", with: "gemini-flash-lite-latest")) else { return nil }
        var copy = request
        copy.url = lite
        return copy
    }

    private static func checkResponse(_ response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse, (200...299).contains(http.statusCode) else {
            let status = (response as? HTTPURLResponse)?.statusCode ?? 0
            let serverDetail = (try? JSONSerialization.jsonObject(with: data) as? [String: Any])
                .flatMap { $0["error"] as? [String: Any] }
                .flatMap { $0["message"] as? String }

            if status == 400 || status == 403 {
                throw ServiceError.requestFailed("invalid API key (HTTP \(status))" + (serverDetail.map { " — \($0)" } ?? ""))
            }
            if status == 429 {
                throw ServiceError.quotaExhausted
            }
            throw ServiceError.requestFailed("HTTP \(status)" + (serverDetail.map { " — \($0)" } ?? ""))
        }
    }

    private static func parseEstimate(from data: Data) throws -> Estimate {
        guard
            let top = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let candidates = top["candidates"] as? [[String: Any]],
            let content = candidates.first?["content"] as? [String: Any],
            let parts = content["parts"] as? [[String: Any]],
            let text = parts.first?["text"] as? String,
            let textData = text.data(using: .utf8),
            let parsed = try? JSONSerialization.jsonObject(with: textData) as? [String: Any],
            let foodName = parsed["foodName"] as? String,
            let protein = parsed["proteinG"] as? Double,
            let calories = parsed["calories"] as? Double
        else {
            throw ServiceError.unparseable
        }

        return Estimate(
            foodName: foodName,
            proteinG: protein,
            calories: calories,
            confidence: parsed["confidence"] as? String ?? "",
            fatG: parsed["fatG"] as? Double,
            carbsG: parsed["carbsG"] as? Double,
            fiberG: parsed["fiberG"] as? Double,
            sugarG: parsed["sugarG"] as? Double,
            sodiumMg: parsed["sodiumMg"] as? Double,
            magnesiumMg: parsed["magnesiumMg"] as? Double,
            zincMg: parsed["zincMg"] as? Double,
            ironMg: parsed["ironMg"] as? Double,
            calciumMg: parsed["calciumMg"] as? Double,
            vitaminDMcg: parsed["vitaminDMcg"] as? Double,
            potassiumMg: parsed["potassiumMg"] as? Double,
            vitaminCMg: parsed["vitaminCMg"] as? Double
        )
    }
}
