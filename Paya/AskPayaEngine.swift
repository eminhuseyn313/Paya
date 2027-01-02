import Foundation
import SwiftData

// MARK: - Ask Paya
//
// Phase 4 of the correlation roadmap: a conversational surface over the
// user's own data. Every other engine in this app answers a fixed question
// ("what's my flare risk," "what's my readiness") — this lets the user ask
// their OWN question ("why do I feel worse on Mondays?") and get an answer
// grounded in their real history, not a generic wellness-app response.
//
// Routes through the existing AIService (Apple Intelligence on-device first,
// Claude fallback with consent) rather than adding a third AI integration —
// the app already has an established, consent-gated path for exactly this
// kind of request.
//
// The context assembled below is deliberately compact (a handful of
// already-computed summaries, not raw log dumps) — an LLM reasons better
// over a short, curated brief than a wall of undifferentiated rows, and it
// keeps what leaves the device to the minimum needed to answer well.

enum AskPayaEngine {

    struct ChatMessage: Identifiable, Equatable {
        let id = UUID()
        let isUser: Bool
        let text: String
    }

    static func ask(
        question: String,
        history: [ChatMessage],
        context: ModelContext,
        appState: AppState
    ) async -> String? {
        let lang = replyLanguage()
        // Questions like "which exercise am I missing?" are answered straight from the program
        // check: instant, always about the user's own numbers, in the app language.
        if let direct = missingAnswer(question: question, context: context, appState: appState, lang: lang.code) {
            return direct
        }
        let brief = await buildContext(context: context, appState: appState)

        // Jan 2 2027 (expert review): the chronic-condition part went to everyone. Only with condition tracking on.
        let conditionPart = ConditionGate.isOnNow ? ", and (if relevant) their chronic condition" : ""
        let system = """
        Always reply in \(lang.name). You are Paya's in-app health assistant. You answer questions about \
        the user's OWN tracked data — training, recovery, nutrition\(conditionPart) — using only the brief below. Be \
        concise (2-4 sentences unless the question needs more), reference the \
        actual numbers you were given rather than speaking in generalities, \
        and say plainly when the data doesn't cover what they're asking \
        instead of guessing. You are not a doctor — never diagnose, and for \
        anything that sounds like a medical emergency or a question only a \
        clinician should answer, say so directly and stop there. This is \
        pattern-spotting from the user's own history, not medical advice.

        TODAY'S BRIEF:
        \(brief)
        """

        // Fold recent turns into the user message — AIService.generate is a
        // single-shot call, not a stateful conversation, so prior turns are
        // passed as transcript rather than relying on server-side history.
        var transcript = ""
        for msg in history.suffix(6) {
            transcript += "\(msg.isUser ? "User" : "Paya"): \(msg.text)\n"
        }
        let userMessage = transcript.isEmpty ? question : "\(transcript)User: \(question)"

        let result = await AIService.shared.generate(
            system: system,
            userMessage: userMessage,
            apiKey: appState.anthropicAPIKey,
            requiresReasoning: true
        )
        if let result {
            if OnDeviceCoach.looksRight(result, language: OnDeviceCoach.currentLanguage) { return result }
            // The small model answered in English: do not show it.
            return Tr.t("I can't answer free questions in this language yet. Ask \"what am I missing?\" or use the buttons on Today's feedback.")
        }
        // Dec 25 (QA): in Azerbaijani Apple's model is not asked (it can't write it); point to the built-in answers.
        if !OnDeviceCoach.canWrite(OnDeviceCoach.currentLanguage) {
            return Tr.t("I can't answer free questions in this language yet. Ask \"what am I missing?\" or use the buttons on Today's feedback.")
        }
        return AIService.shared.lastError
    }

    // MARK: - Context

    private static func buildContext(context: ModelContext, appState: AppState) async -> String {
        var lines: [String] = []
        let profile = appState.profile

        lines.append("Profile: \(profile.name.isEmpty ? "the user" : profile.name), goal \(TrainingGoal(rawValue: profile.goalRaw)?.displayName ?? profile.goalRaw).")

        let store = BiometricStore.shared
        await store.refreshIfStale(daysBack: 30, maxAge: 120)
        if let readiness = ReadinessEngine.compute(store: store, context: context) {
            let driverText = readiness.drivers.prefix(3)
                .map { "\($0.label) \(Int($0.score))" }
                .joined(separator: ", ")
            lines.append("Readiness today: \(readiness.score)/100 (\(readiness.band.rawValue)). Drivers: \(driverText.isEmpty ? "not enough data yet" : driverText).")
        }

        let pid = ActiveProfile.id
        let healthDescriptor = FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        let healthLogs = (try? context.fetch(healthDescriptor)) ?? []
        let chronicWindowStart = Calendar.current.date(byAdding: .day, value: -28, to: .now) ?? .now
        let chronicSessionDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= chronicWindowStart }
        )
        let chronicSessions = (try? context.fetch(chronicSessionDescriptor)) ?? []

        if appState.flareEngineEnabled {
            let assessment = FlareDetectionEngine.shared.assess(biometrics: store, healthLogs: healthLogs, recentSessions: chronicSessions)
            lines.append("Flare risk today: \(assessment.level.displayName) (\(assessment.score)/100).")
            if let forecast = FlareForecastEngine.forecast(biometrics: store, todayAssessment: assessment) {
                lines.append("24-48h flare forecast: \(forecast.trajectory.rawValue). \(forecast.summary)")
            }
            let recentFlareDays = healthLogs.prefix(30).filter(\.isFlareDay).count
            lines.append("Flare days in the last 30 tracked: \(recentFlareDays).")
        }

        let last14 = Array(healthLogs.prefix(14))
        if !last14.isEmpty {
            let avgSleep = last14.map(\.sleepHours).filter { $0 > 0 }
            let avgPain = last14.map { Double($0.jointPainLevel) }
            if !avgSleep.isEmpty {
                lines.append(String(format: "Avg sleep (last %d days): %.1fh.", avgSleep.count, avgSleep.reduce(0, +) / Double(avgSleep.count)))
            }
            if !avgPain.isEmpty, ConditionGate.isOnNow {   // Jan 2 2027: joint pain only with condition tracking
                lines.append(String(format: "Avg joint pain (last %d days): %.1f/10.", avgPain.count, avgPain.reduce(0, +) / Double(avgPain.count)))
            }
        }

        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let sessionDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= weekAgo && $0.isCompleted }
        )
        let recentSessions = (try? context.fetch(sessionDescriptor)) ?? []
        lines.append("Training sessions this week: \(recentSessions.count).")

        // Training balance: sets per muscle in the last 7 days, and the program check.
        let allSessionsDescriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.isCompleted == true }
        )
        let allDone = (try? context.fetch(allSessionsDescriptor)) ?? []
        let volumes = VolumeLandmarkEngine.weeklyVolume(sessions: allDone)
        if volumes.isEmpty {
            lines.append("Sets per muscle in the last 7 days: none logged.")
        } else {
            lines.append("Sets per muscle in the last 7 days: " + volumes.map { "\($0.muscleGroup) \($0.sets)" }.joined(separator: ", ") + ".")
        }
        if let profile = ProfileStore.current(context: context) {
            let gaps = ProgramGapEngine.analyze(context: context, profile: profile)
            if gaps.isEmpty {
                lines.append("Program check: every tracked muscle group is in its growth range.")
            } else {
                lines.append("Program gaps (muscle: sets per week now, suggested exercise, add to day): " + gaps.prefix(5).map {
                    "\($0.muscleGroup): \($0.currentSets) sets, \($0.recommendedExercise.name), \($0.targetDayName)"
                }.joined(separator: "; ") + ".")
            }
        }
        let recent = allDone.sorted { $0.date > $1.date }.prefix(3)
        if !recent.isEmpty {
            lines.append("Last sessions: " + recent.map { $0.date.formatted(.dateTime.month().day()) }.joined(separator: ", ") + ".")
        }

        let experiments = ExperimentStore.active(context: context)
        for exp in experiments {
            if let cmp = ExperimentEngine.compare(metric: exp.metric, startDate: exp.startDate, healthLogs: healthLogs), cmp.isReady {
                lines.append("Active experiment \"\(exp.title)\" (since \(exp.startDate.formatted(.dateTime.month().day()))): \(cmp.summary)")
            }
        }

        return lines.joined(separator: "\n")
    }

    // MARK: - Language + instant answers

    private static func replyLanguage() -> (code: String, name: String) {
        let raw = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        var code = ["en", "az"].contains(raw) ? raw : (Locale.current.language.languageCode?.identifier ?? "en")
        if !["en", "az"].contains(code) { code = "en" }
        let names = ["en": "English", "az": "Azerbaijani", "tr": "Turkish", "ru": "Russian"]
        return (code, names[code] ?? "English")
    }

    private static let missingWords = ["lack", "miss", "gap", "neglect", "balance", "weak", "forgot",
                                       "əksik", "əskik", "çatış", "çatmır", "unut", "tarazl",
                                       "eksik", "denge", "ihmal", "yetersiz", "недостаё", "не хватает", "пропуст"]

    /// "Which exercise / muscle am I missing?" answered from ProgramGapEngine. Nil when the question is something else.
    private static func missingAnswer(question: String, context: ModelContext, appState: AppState, lang: String) -> String? {
        let q = question.lowercased()
        guard missingWords.contains(where: { q.contains($0) }) else { return nil }
        guard let profile = ProfileStore.current(context: context) else { return nil }
        let gaps = ProgramGapEngine.analyze(context: context, profile: profile)
        let top = gaps.sorted { ($0.currentSets, $0.currentSets - $0.targetSets) < ($1.currentSets, $1.currentSets - $1.targetSets) }.prefix(3)
        func t(_ en: String, _ az: String, _ tr: String) -> String { lang == "az" ? az : (lang == "tr" ? tr : en) }
        if top.isEmpty {
            return t("Good news: every muscle group you track is getting enough sets for steady growth. Nothing is missing right now.",
                     "Yaxşı xəbər: izlədiyin bütün əzələ qrupları sabit böyümə üçün kifayət qədər set alır. Hazırda əskik heç nə yoxdur.",
                     "İyi haber: takip ettiğin tüm kas grupları sabit gelişim için yeterli set alıyor. Şu an eksik bir şey yok.")
        }
        var out = t("Here is what your last 7 days are missing:", "Son 7 günündə əksik olanlar:", "Son 7 günde eksik olanlar:")
        for g in top {
            let line = t("• \(g.muscleGroup): \(g.currentSets) sets (aim for about \(g.targetSets)). Try \(g.recommendedExercise.name) on \(g.targetDayName).",
                         "• \(g.muscleGroup): \(g.currentSets) set (hədəf təxminən \(g.targetSets)). \(g.targetDayName) günündə \(g.recommendedExercise.name) sına.",
                         "• \(g.muscleGroup): \(g.currentSets) set (hedef yaklaşık \(g.targetSets)). \(g.targetDayName) gününde \(g.recommendedExercise.name) dene.")
            out += "\n" + line
        }
        out += "\n\n" + t("Open the Train tab and tap a day to add it with one tap. This is a starting point, not medical advice.",
                          "Bir toxunuşla əlavə etmək üçün Məşq bölməsində günü aç. Bu başlanğıc nöqtəsidir, tibbi məsləhət deyil.",
                          "Tek dokunuşla eklemek için Antrenman sekmesinde günü aç. Bu bir başlangıç noktasıdır, tıbbi tavsiye değildir.")
        return out
    }
}
