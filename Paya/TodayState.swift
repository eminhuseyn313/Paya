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

    enum Verdict { case rest, easy, go }

    var verdict: Verdict {
        if flare { return .rest }
        if restDay { return .easy }
        return .go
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
        return a.level != .low || forecast?.trajectory == .worsening
    }
}

extension AppState {
    /// Publish today's verdict. Does nothing when nothing changed (no extra redraws).
    func publishToday(flare: Bool? = nil, restDay: Bool? = nil, trainedToday: Bool? = nil) {
        var s = todayState
        if let flare { s.flare = flare }
        if let restDay { s.restDay = restDay }
        if let trainedToday { s.trainedToday = trainedToday }
        if s != todayState { todayState = s }
    }
}
