import SwiftUI
import SwiftData

// MARK: - Sağlamlıq E · Rəng (approved prototype)
// Hero tinted by today's verdict: big Hazırlıq ring + word + "call · Niyə?", then three rings
// Yuxu · Bərpa · Stress. Vitals in one row, check-in, today's advice line, rows, one disclaimer.

enum HealthE {
    /// Verdict colour: green ≥75, amber 50–74, red <50 (same zones as the score word).
    static func zone(_ score: Int) -> (Color, Color) {
        if score >= 75 { return (Color(hex: "4ADE80"), Color(hex: "22C55E")) }
        if score >= 50 { return (Color(hex: "FBBF24"), Color(hex: "F59E0B")) }
        return (Color(hex: "F87171"), Color(hex: "EF4444"))
    }
}

/// Gradient ring with a glow and a number in the middle.
struct HealthGlowRing: View {
    let progress: Double
    let c1: Color
    let c2: Color
    let size: CGFloat
    let label: String
    var lineWidth: CGFloat = 10

    var body: some View {
        ZStack {
            Circle().stroke(Pulse.track, lineWidth: lineWidth)
            Circle().trim(from: 0, to: max(0.02, min(1, progress)))
                .stroke(LinearGradient(colors: [c1, c2], startPoint: .topLeading, endPoint: .bottomTrailing),
                        style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .shadow(color: c1.opacity(0.35), radius: 8)
            Text(verbatim: label)
                .font(.pulse(size: size > 130 ? 44 : size > 90 ? 28 : 18, weight: .heavy, design: .rounded))
                .monospacedDigit().foregroundColor(Pulse.textPrimary)
                .minimumScaleFactor(0.6).lineLimit(1)
                .padding(lineWidth + 4)
        }
        .frame(width: size, height: size)
    }
}

/// The hero card: Hazırlıq + three rings. Each part opens its own sheet.
struct HealthHeroCard: View {
    let score: Int
    let word: String
    let callWord: String
    let sleepScore: Int?
    let sleepText: String?
    let recovery: Int?
    let stress: Int?
    let onWhy: () -> Void
    let onSleep: () -> Void
    let onRecovery: () -> Void
    let onStress: () -> Void
    /// QA Dec 31: false when readiness has no real input: the ring shows "—", not the 72/75 base.
    var hasData: Bool = true

    var body: some View {
        let z = HealthE.zone(score)
        VStack(spacing: 16) {
            Button { Haptics.light(); onWhy() } label: {
                VStack(spacing: 6) {
                    HealthGlowRing(progress: hasData ? Double(score) / 100 : 0, c1: z.0, c2: z.1, size: 170, label: hasData ? "\(score)" : "—")
                    Text(verbatim: word).font(.pulse(size: 24, weight: .heavy, design: .rounded)).foregroundColor(z.0)
                    Text(verbatim: "\(callWord) · \(Tr.t("Why?"))").font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Tr.f("Readiness %lld", score)))

            HStack(spacing: 8) {
                small(sleepScore.map { Double($0) / 100 } ?? 0, Color(hex: "C4B5FD"), Color(hex: "7C3AED"),
                      sleepScore.map { "\($0)" } ?? "—", Tr.t("Sleep"), sleepText, onSleep)
                small(recovery.map { Double($0) / 100 } ?? 0, Color(hex: "5EEAD4"), Color(hex: "0EA5E9"),
                      recovery.map { "\($0)" } ?? "—", Tr.t("Recovery"), nil, onRecovery)
                small(stress.map { Double($0) / 100 } ?? 0, Color(hex: "FDE68A"), Color(hex: "F59E0B"),
                      stress.map { "\($0)" } ?? "—", Tr.t("Stress"), stress.map { StressEngine.plainWord($0) }, onStress)
            }
        }
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(RadialGradient(colors: [z.0.opacity(0.25), HS.card], center: .top, startRadius: 10, endRadius: 360))
        )
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).stroke(Pulse.ink.opacity(0.06), lineWidth: 1))
    }

    private func small(_ p: Double, _ c1: Color, _ c2: Color, _ label: String, _ title: String, _ sub: String?,
                       _ action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            VStack(spacing: 6) {
                HealthGlowRing(progress: p, c1: c1, c2: c2, size: 62, label: label, lineWidth: 8)
                Text(verbatim: title).font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                if let sub {
                    Text(verbatim: sub).font(.pulse(size: 13)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 120)
            .background(RoundedRectangle(cornerRadius: 18).fill(Pulse.ink.opacity(0.05)))
        }
        .buttonStyle(.plain)
    }
}

/// "Ürək · Tənəffüs · Oksigen · Adi 3 / 3" in one row. Tap opens all vitals.
struct HealthVitalsRow: View {
    let usual: Int
    let total: Int
    let action: () -> Void

    var body: some View {
        let ok = total > 0 && usual == total
        let tint = total == 0 ? Pulse.textTertiary : (ok ? Pulse.positive : Pulse.warning)
        Button { Haptics.select(); action() } label: {
            HStack {
                item("heart.fill", Tr.t("Heart"), tint)
                Spacer()
                item("wind", Tr.t("Breathing"), tint)
                Spacer()
                item("waveform.path.ecg", Tr.t("Oxygen"), tint)
                Spacer()
                VStack(spacing: 2) {
                    Text(verbatim: total == 0 ? "—" : (ok ? Tr.t("Usual") : Tr.t("Check")))
                        .font(.pulse(size: 16, weight: .bold)).foregroundColor(tint)
                    Text(verbatim: "\(usual) / \(total)").font(.pulse(size: 13)).monospacedDigit().foregroundColor(Pulse.textSecondary)
                }
            }
            .padding(.horizontal, 18).frame(minHeight: 72)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Pulse.surfaceFallback))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    private func item(_ icon: String, _ title: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).font(.pulse(size: 18, weight: .semibold)).foregroundColor(tint)
            Text(verbatim: title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
    }
}

/// "Bugünkü məsləhət", Dec 30 (Emin 7A "Bu günün hökmü", Oura): the verdict in big words, two real reasons,
/// and today's workout one tap away. ↻ and ••• stay, apart, in the top corner. A tap on the card body opens the
/// full advice text, so today's sentence is kept.
struct HealthAdviceRow<MenuItems: View>: View {
    let line: String
    let onOpen: () -> Void
    let onRefresh: () -> Void
    @ViewBuilder let menu: () -> MenuItems

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var day: DaySnapshot? = nil
    @State private var minutes = 0
    @State private var thumb: ExerciseDefinition? = nil

    private enum Kind { case train, light, rest }

    private var kind: Kind {
        switch appState.todayState.call {
        case .push, .asPlanned: return .train
        case .easy: return .light
        case .rest: return .rest
        }
    }
    private var verdict: String {
        switch kind {
        case .train: return NCopy.t("Train fully", "Tam məşq et")
        case .light: return NCopy.t("Train light", "Yüngül məşq et")
        case .rest: return NCopy.t("Rest today", "Bu gün istirahət et")
        }
    }
    private var color: Color {
        switch kind {
        case .train: return Pulse.positive
        case .light: return Pulse.warning
        case .rest: return Pulse.critical
        }
    }
    private var bg: Color {
        switch kind {
        case .train: return Color.adaptive(dark: "132A1D", light: "E3F5EA")
        case .light: return Color.adaptive(dark: "2E2614", light: "FBF0DA")
        case .rest: return Color.adaptive(dark: "2E1717", light: "FBE3E3")
        }
    }

    /// Up to two facts behind the verdict, only from real data.
    private var reasons: [(good: Bool, text: String)] {
        let st = appState.todayState
        var out: [(Bool, String)] = []
        if st.readiness != nil {
            let good = st.readiness == .primed || st.readiness == .steady
            out.append((good, NCopy.f("Readiness %lld", "Hazırlıq %lld", st.score)))
        }
        if appState.flareEngineEnabled {
            out.append((!st.flare, st.flare ? NCopy.t("Flare risk", "Kəskinləşmə riski") : NCopy.t("No flare", "Kəskinləşmə yoxdur")))
        }
        if st.stressHigh { out.insert((false, NCopy.t("Stress high", "Stress yüksək")), at: 0) }
        if st.deloadDue { out.append((false, NCopy.t("Light week due", "Yüngül həftə vaxtı"))) }
        return Array(out.prefix(2)).map { (good: $0.0, text: $0.1) }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 14) {
                Text(Tr.t("Today's advice")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button { Haptics.light(); onRefresh() } label: {
                    Image(systemName: "arrow.triangle.2.circlepath").font(.pulse(size: 18))
                        .foregroundColor(Pulse.textSecondary).frame(width: 44, height: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Tr.t("Refresh")))
                Menu { menu() } label: {
                    Image(systemName: "ellipsis").font(.pulse(size: 18))
                        .foregroundColor(Pulse.textSecondary).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text(Tr.t("More")))
            }
            Button { onOpen() } label: {
                VStack(alignment: .leading, spacing: 10) {
                    Text(verbatim: verdict).font(.pulse(size: 24, weight: .heavy)).foregroundColor(color)
                        .lineLimit(1).minimumScaleFactor(0.8)
                    if !reasons.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(Array(reasons.enumerated()), id: \.offset) { _, r in
                                HStack(spacing: 5) {
                                    Image(systemName: r.good ? "checkmark" : "exclamationmark.triangle.fill")
                                        .font(.pulse(size: 12, weight: .bold))
                                        .foregroundColor(r.good ? Pulse.positive : Pulse.warning)
                                    Text(verbatim: r.text).font(.pulse(size: 13, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary).lineLimit(1)
                                }
                                .padding(.horizontal, 10).frame(height: 28)
                                .background(Capsule().fill(Pulse.surfaceElevatedFallback))
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(verbatim: line))
            Rectangle().fill(Color.adaptive(dark: "22362A", light: "D7E6DB")).frame(height: 1)
            Button { Haptics.light(); appState.requestedTab = 1 } label: {
                HStack(spacing: 10) {
                    if let day {
                        let lib = thumb.flatMap { ExerciseLibraryMatcher.match(name: $0.name) }
                        CachedAsyncImage(url: lib?.thumbnailURL ?? lib?.imageURLs.first, contentMode: .fill,
                                         targetSize: CGSize(width: 60, height: 60),
                                         localAssetName: lib?.localIllustrationAssetName)
                            .frame(width: 30, height: 30)
                            .background(Pulse.ink.opacity(0.06))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        Text(verbatim: DayText.name(day.name) + (minutes > 0 ? " · " + NCopy.f("%lld min", "%lld dəq", minutes) : ""))
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(1)
                    } else {
                        Image(systemName: "moon.zzz.fill").font(.pulse(size: 15)).foregroundColor(Pulse.aiText)
                            .frame(width: 30, height: 30)
                        Text(verbatim: NCopy.t("Rest day", "İstirahət günü"))
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(RoundedRectangle(cornerRadius: 20, style: .continuous)
            .fill(LinearGradient(colors: [bg, Pulse.surfaceFallback], startPoint: UnitPoint(x: 0.2, y: 0), endPoint: UnitPoint(x: 0.8, y: 1))))
        .task(id: appState.dataRefreshTrigger) {
            ExerciseDatabase.shared.loadIfNeeded()
            day = TrainingDayStore.today(context: modelContext)
            if let d = day {
                let moves = Array(CustomSessionStore.effectiveExercises(forCode: d.code, context: modelContext).prefix(8))
                minutes = Int(Double(moves.reduce(0) { $0 + $1.sets }) * 2.5)
                thumb = moves.first
            }
        }
    }
}
