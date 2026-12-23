import SwiftUI

/// The single "what should I do today" card. Top of Health tab and Home.
/// Everything else on screen shows data; this is the only place that tells you what to do.
struct TodayVerdictCard: View {
    @Environment(AppState.self) private var appState
    @State private var showWhy = false
    @State private var showNote = false

    private var call: TodayState.Call { appState.todayState.call }

    private var tint: Color {
        switch call {
        case .push: return Pulse.positive
        case .asPlanned: return Pulse.ai
        case .easy: return Pulse.warning
        case .rest: return Pulse.vitals
        }
    }

    var body: some View {
        Button { showWhy = true } label: {
            HStack(alignment: .center, spacing: 14) {
                Image(systemName: call.icon)
                    .font(.pulse(size: 22, weight: .bold))
                    .foregroundColor(tint)
                    .frame(width: 44, height: 44)
                    .background(tint.opacity(0.16), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(Tr.t("TODAY")).font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textSecondary)
                    HStack(spacing: 8) {
                        Text(verbatim: call.word).font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        Text(verbatim: "\(appState.todayState.score)")
                            .font(.pulse(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(tint)
                            .padding(.horizontal, 10).frame(minHeight: 26)
                            .background(tint.opacity(0.16), in: Capsule())
                            .accessibilityLabel(Tr.f("Readiness %lld, %@", appState.todayState.score, appState.todayState.scoreWord))
                    }
                    Text(verbatim: appState.todayState.reasons.first ?? call.sentence)
                        .font(.pulse(size: 14)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(2)
                    Text(Tr.t("Why?")).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.aiText)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .pulseCard(tint: tint, radius: 24, padding: 16)
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Tr.f("Today: %@. %@", call.word, call.sentence))
        .sheet(isPresented: $showWhy) { why.presentationDetents([.medium, .large]).sheet(isPresented: $showNote) { MorningBriefView() } }
    }

    private var why: some View { TodayWhySheet(showNote: $showNote) }
}

/// Hazırlıq · Niyə: score + word, the call, four signals, what changes today, the AI note. Shared by
/// the Health hero and the Today card so both open exactly the same sheet.
struct TodayWhySheet: View {
    @Environment(AppState.self) private var appState
    @Binding var showNote: Bool
    private var call: TodayState.Call { appState.todayState.call }
    private var tint: Color {
        switch call {
        case .push: return Pulse.positive
        case .asPlanned: return Pulse.ai
        case .easy: return Pulse.warning
        case .rest: return Pulse.vitals
        }
    }
    var body: some View { whyBody }

    private var recoveryWord: (String, Bool) {
        switch appState.todayState.readiness {
        case .primed?: return (Tr.t("Excellent"), true)
        case .steady?: return (Tr.t("Good"), true)
        case .caution?: return (Tr.t("Lower than usual"), false)
        case .recover?: return (Tr.t("Low"), false)
        case nil: return (Tr.t("Still learning your normal"), true)
        }
    }

    private func signalRow(_ title: String, _ value: String, ok: Bool) -> some View {
        HStack {
            Text(verbatim: title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            Spacer()
            Text(verbatim: value)
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(ok ? Pulse.positive : Pulse.warning)
                .padding(.horizontal, 10).padding(.vertical, 4)
                .background((ok ? Pulse.positive : Pulse.warning).opacity(0.14))
                .clipShape(Capsule())
        }
        .frame(minHeight: 48)
    }

    private var whyBody: some View {
        VStack(alignment: .leading, spacing: 14) {
            SheetHeroRing(progress: Double(appState.todayState.score) / 100, tint: tint,
                          big: "\(appState.todayState.score)", word: appState.todayState.scoreWord)
            Text(Tr.f("Readiness %lld · %@", appState.todayState.score, appState.todayState.scoreWord)).font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
            Text(verbatim: call.sentence).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
            VStack(spacing: 0) {
                signalRow(Tr.t("Flare risk"), appState.todayState.flare ? Tr.t("Higher today") : Tr.t("No flare signs"), ok: !appState.todayState.flare)
                Divider().overlay(Color.white.opacity(0.06))
                signalRow(Tr.t("Recovery"), recoveryWord.0, ok: recoveryWord.1)
                Divider().overlay(Color.white.opacity(0.06))
                signalRow(Tr.t("Body stress"), appState.todayState.stressHigh ? Tr.t("High") : Tr.t("Usual"), ok: !appState.todayState.stressHigh)
                Divider().overlay(Color.white.opacity(0.06))
                signalRow(Tr.t("Training week"), appState.todayState.deloadDue ? Tr.t("Time for a lighter week") : Tr.t("On track"), ok: !appState.todayState.deloadDue)
            }
            .padding(.horizontal, 14)
            .pulseSurface(padding: 0)
            if !appState.todayState.reasons.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(Tr.t("What changes today")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    ForEach(Array(appState.todayState.reasons.prefix(3)), id: \.self) { r in
                        Label { Text(verbatim: r).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary).lineLimit(2) }
                            icon: { Image(systemName: "circle.fill").font(.system(size: 6)).foregroundColor(tint) }
                    }
                }
            }
            if DailyConsultant.shared.isOn {
                Button { showNote = true } label: {
                    Label(Tr.t("Today's AI note"), systemImage: "sparkles")
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.aiText)
                        .frame(maxWidth: .infinity, minHeight: 46, alignment: .leading)
                }.buttonStyle(.plain)
            }
            Text(Tr.t("Estimate, not medical advice."))
                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            Spacer()
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Pulse.canvasFallback.ignoresSafeArea())
    }
}

extension Pulse {
    /// Bottom space so the last card scrolls fully above the tab bar (bar is ~96 pt tall).
    /// One value for every tab; change it here only.
    static let tabBarClearance: CGFloat = 124
    /// Gap between cards on every main tab (was 24 on Home, mixed elsewhere).
    static let homeGap: CGFloat = 16
}

/// "7 h 48 min" (az: "7 s 48 dəq"), never "7.8h".
enum DurationText {
    static func hm(_ hours: Double) -> String {
        let total = Int((abs(hours) * 60).rounded())
        let h = total / 60, m = total % 60
        if h == 0 { return Tr.f("%lld min", m) }
        if m == 0 { return Tr.f("%lld h", h) }
        return Tr.f("%1$lld h %2$lld min", h, m)
    }
    static func minutes(_ mins: Double) -> String { hm(mins / 60) }
}

extension Date {
    /// 24-hour clock text ("08:30"), regardless of the phone's AM/PM setting.
    var clock24: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_GB")
        f.dateFormat = "HH:mm"
        return f.string(from: self)
    }
}
