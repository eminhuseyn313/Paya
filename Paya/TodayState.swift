import Foundation

/// ONE verdict for today, read by every card that gives advice (Home flare card, Home coach
/// card, Health tab narrative, the "train anyway" line). Before this, each of them decided on
/// its own, so Home could say "ready for a good day" next to a flare card that said "rest".
///
/// Whoever loads fresh signals calls `AppState.publishToday(...)`. Cards only read.
struct TodayState: Equatable {
    var flare = false          // flare risk is elevated or the forecast is worsening
    var restDay = false        // no session planned today
    var trainedToday = false
    var readiness: Readiness? = nil   // from ReadinessEngine band
    var stressHigh = false            // ONE stress engine (StressEngine)
    var deloadDue = false
    var deloadActive = false

    enum Readiness: Equatable { case primed, steady, caution, recover }

    /// The one call for today. Fixed priority: flare > recover > high stress > low readiness
    /// > lighter week > nothing planned > push / as planned. Every card that advises reads this.
    enum Call: String, CaseIterable { case push, asPlanned, easy, rest
        var word: String {
            switch self {
            case .push: return Tr.t("Go for it")
            case .asPlanned: return Tr.t("Train as planned")
            case .easy: return Tr.t("Easy day")
            case .rest: return Tr.t("Rest")
            }
        }
        var icon: String {
            switch self {
            case .push: return "bolt.fill"
            case .asPlanned: return "checkmark.circle.fill"
            case .easy: return "figure.walk"
            case .rest: return "moon.zzz.fill"
            }
        }
        var sentence: String {
            switch self {
            case .push: return Tr.t("You are well recovered. A good day to add a rep or a little weight.")
            case .asPlanned: return Tr.t("Nothing is holding you back. Train as planned.")
            case .easy: return Tr.t("Keep it light today: shorter, easier, or a walk.")
            case .rest: return Tr.t("Rest today. A walk or stretching is plenty.")
            }
        }
    }

    /// Rest only because today isn't a planned training day; the body itself is fine (Dec 30).
    var isPlannedRestOnly: Bool {
        call == .rest && !flare && readiness != .recover
    }

    var call: Call {
        if flare { return .rest }
        if readiness == .recover { return .rest }
        if stressHigh || readiness == .caution || deloadActive { return .easy }
        if restDay { return trainedToday ? .asPlanned : .rest }
        if readiness == .primed { return .push }
        return .asPlanned
    }

    /// Hazırlıq 0-100, computed from the same inputs as `call` so the number and the verdict can never disagree.
    /// Zones: 75-100 ready, 50-74 careful, 0-49 recovery day. Flare caps at 40.
    var score: Int {
        var base: Int
        switch readiness {
        case .primed?: base = 88
        case .steady?: base = 76
        case .caution?: base = 58
        case .recover?: base = 38
        case nil: base = 72
        }
        if stressHigh { base -= 8 }
        if deloadActive { base -= 6 } else if deloadDue { base -= 3 }
        switch call {
        // Dec 30 (Emin: "illogicality in the recovery indicator"): a rest day on the calendar dropped the
        // number to 40 although the body was fine. The plan's rest day changes the advice, not the number.
        case .rest where isPlannedRestOnly: break
        case .rest: base = min(base, flare ? 40 : 46)
        case .easy: base = min(max(base, 50), 74)
        case .asPlanned, .push: base = max(base, 75)
        }
        return max(0, min(100, base))
    }

    /// QA Dec 31: true only when a real input fed today's readiness: a check-in, a Health reading or
    /// training history (ReadinessEngine returns nil with none of them), or a flare body signal.
    /// Without it `score` is only the neutral 72/75 base, so screens show "—" and `noDataLine`.
    var hasReadinessData: Bool { readiness != nil || flare }

    /// QA Dec 31: the readiness number as text, or "—" when there is no real input.
    var scoreText: String { hasReadinessData ? "\(score)" : "—" }

    /// QA Dec 31: the short line shown in place of a readiness number with no data.
    static var noDataLine: String { Tr.t("Connect Health or check in") }

    /// Word for the score zone.
    var scoreWord: String { Self.word(for: score) }

    /// QA Dec 31: the zone word for any 0-100 readiness number, so the Watch gets the same word as Home.
    static func word(for score: Int) -> String {
        switch score {
        case 75...: return Tr.t("Ready")
        case 50...: return Tr.t("Careful")
        default: return Tr.t("Recovery day")
        }
    }

    /// The 2-4 inputs that drove the call, in plain words.
    var reasons: [String] {
        var r: [String] = []
        if flare { r.append(Tr.t("Flare risk is raised")) }
        switch readiness {
        case .recover: r.append(Tr.t("Recovery is low"))
        case .caution: r.append(Tr.t("Recovery is a little low"))
        case .primed: r.append(Tr.t("Recovery is high"))
        default: break
        }
        if stressHigh { r.append(Tr.t("Body stress is high")) }
        if deloadActive { r.append(Tr.t("It is your lighter week")) }
        else if deloadDue { r.append(Tr.t("A lighter week is due soon")) }
        if restDay { r.append(Tr.t("No session planned today")) }
        if r.isEmpty { r.append(Tr.t("Sleep, stress and plan all look fine")) }
        return Array(r.prefix(4))
    }

    enum Verdict { case rest, easy, go }

    var verdict: Verdict {
        switch call {
        case .rest: return .rest
        case .easy: return .easy
        default: return .go
        }
    }

    /// One short plan line. Shown instead of "No session planned" + a separate "Train anyway" button.
    var planLine: String {
        switch verdict {
        case .rest: return Tr.t("Plan: take it easy today. Walk or stretch only.")
        case .easy: return Tr.t("Plan: rest day. Train lightly if you want.")
        case .go:   return Tr.t("Plan: training day.")
        }
    }

    /// The single rule for "is this a flare day". Home and Health both call it.
    static func isFlare(assessment: FlareRiskAssessment?,
                        forecast: FlareForecastEngine.Forecast?,
                        enabled: Bool) -> Bool {
        guard enabled, let a = assessment else { return false }
        // Dec 30 (Emin: "Recovery indicator seems illogical"): Hazırlıq 40 + "rest today" on a gym day after
        // 8:45 sleep. The old rule called any non-low risk, or just a worsening trend, a flare; air quality,
        // noise, pressure or pollen alone could do it. Now a flare needs a body signal (heart, HRV, sleep,
        // pain, temperature, breathing) AND an elevated level, or reported joint pain. Weather alone never.
        let bodySignals = a.factors.filter { bodyIcons.contains($0.icon) }
        guard !bodySignals.isEmpty else { return false }
        if a.level == .elevated || a.level == .high { return true }
        let painReported = a.factors.contains { $0.icon == "figure.walk.motion" && $0.severity >= 2 }
        return a.level == .moderate && (painReported || forecast?.trajectory == .worsening && bodySignals.count >= 2)
    }

    /// Flare factors that come from the body itself (not weather, air, noise or the training log).
    static let bodyIcons: Set<String> = ["heart.fill", "waveform.path.ecg", "moon.zzz.fill", "figure.walk.motion",
                                         "chart.line.uptrend.xyaxis", "lungs.fill", "thermometer.medium"]
}

extension AppState {
    /// Publish today's verdict. Does nothing when nothing changed (no extra redraws).
    func publishToday(flare: Bool? = nil, restDay: Bool? = nil, trainedToday: Bool? = nil,
                      readiness: TodayState.Readiness?? = nil, stressHigh: Bool? = nil,
                      deloadDue: Bool? = nil, deloadActive: Bool? = nil) {
        // A load is building the whole verdict at once (applyFreshToday): don't move the number in steps meanwhile.
        // ONE writer (Owner Dec 25: 70 jumped to 40). Once today has a verdict, only a full rebuild
        // (applyFreshToday) may change it. Health/Stress/Home used to nudge single inputs from partial data.
        if isTodayLoading || hasFreshToday { return }
        var s = todayState
        if let readiness { s.readiness = readiness }
        if let stressHigh { s.stressHigh = stressHigh }
        if let deloadDue { s.deloadDue = deloadDue }
        if let deloadActive { s.deloadActive = deloadActive }
        if let flare { s.flare = flare }
        if let restDay { s.restDay = restDay }
        if let trainedToday { s.trainedToday = trainedToday }
        if s != todayState {
            todayState = s
            if hasFreshToday { TodayStateCache.save(s) }
        }
    }
}

/// Maps the readiness engine band to the shared state.
extension TodayState.Readiness {
    init(band: ReadinessEngine.Band) {
        switch band {
        case .primed: self = .primed
        case .steady: self = .steady
        case .caution: self = .caution
        case .recover: self = .recover
        }
    }
}

#if DEBUG
extension TodayState {
    /// DEBUG self-check, run once at launch: every input combination gives exactly one call,
    /// and the priority order (flare > recover > stress/caution/lighter week > no plan > go) holds.
    static func debugVerify() {
        func s(_ f: Bool, _ r: Readiness?, _ st: Bool, _ dl: Bool, _ rest: Bool) -> Call {
            var t = TodayState(); t.flare = f; t.readiness = r; t.stressHigh = st; t.deloadActive = dl; t.restDay = rest; return t.call
        }
        assert(s(true, .primed, false, false, false) == .rest, "flare must win")
        assert(s(false, .recover, false, false, false) == .rest)
        assert(s(false, .steady, true, false, false) == .easy)
        assert(s(false, .caution, false, false, false) == .easy)
        assert(s(false, .steady, false, true, false) == .easy)
        assert(s(false, .steady, false, false, true) == .rest)
        assert(s(false, .primed, false, false, false) == .push)
        assert(s(false, .steady, false, false, false) == .asPlanned)
        assert(s(false, nil, false, false, false) == .asPlanned)
    }
}
#endif
