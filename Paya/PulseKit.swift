import SwiftUI
import SwiftData

// MARK: - Paya design kit (the reference look: tinted glass cards, big rings, caps labels, glow)

extension View {
    /// The one card style for the whole app: tinted gradient fill, light top edge, soft shadow.
    func pulseCard(tint: Color = Pulse.recovery, radius: CGFloat = 24, padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(
                ZStack {
                    // The soft shadow sits on the plain card shape only (not on the text inside it): much cheaper to draw.
                    RoundedRectangle(cornerRadius: radius, style: .continuous).fill(Pulse.surfaceFallback)
                        .shadow(color: tint.opacity(0.10), radius: 16, x: 0, y: 8)
                    RoundedRectangle(cornerRadius: radius, style: .continuous)
                        .fill(LinearGradient(colors: [tint.opacity(0.16), tint.opacity(0.03)],
                                             startPoint: .topLeading, endPoint: .bottomTrailing))
                }
            )
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .stroke(LinearGradient(colors: [tint.opacity(0.35), Pulse.ink.opacity(0.04)],
                                           startPoint: .top, endPoint: .bottom), lineWidth: 1)
            )
    }
}

/// Small caps label with optional chevron, like "SLEEP >" in the reference screens.
struct PulseCapsLabel: View {
    let title: String
    var icon: String? = nil
    var tint: Color = Pulse.textSecondary
    var chevron: Bool = false
    var body: some View {
        HStack(spacing: 6) {
            if let icon { Image(systemName: icon).font(.pulse(.label)) }
            Text(verbatim: title).font(.pulse(.label)).textCase(.uppercase).tracking(0.5)
            if chevron { Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .semibold)) }
        }
        .foregroundColor(Pulse.text(on: tint))
    }
}

/// Icon + word state chip: colour is never the only signal (10_DECISIONS C rule 1).
/// Usage: `PulseStateChip(state: Pulse.state(.recovery, 72))`
struct PulseStateChip: View {
    let state: PulseState
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: state.icon).font(.pulse(.micro))
            Text(verbatim: state.label).font(.pulse(.micro))
        }
        .foregroundColor(state.textColor)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(state.label)
    }
}

/// Soft coloured glow behind a screen's top. Use as the first layer of a tab background.
struct PulseTabGlow: View {
    let tint: Color
    var body: some View {
        ZStack(alignment: .top) {
            Pulse.canvasFallback.ignoresSafeArea()
            Ellipse()
                .fill(tint.opacity(0.22))
                .frame(width: 420, height: 320)
                .blur(radius: 90)
                .offset(y: -150)
                .allowsHitTesting(false)
        }
    }
}

/// One ring with a big number inside and a caps label under it.
struct PulseScoreRing: View {
    let value: Int?          // nil = no data
    let label: String
    let caption: String
    let tint: Color
    var size: CGFloat = 92
    /// False = the ring still fills, but the 0-100 number is replaced by an icon. The caption word says the state.
    var showNumber = true
    var centerIcon = "bolt.heart"

    var body: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle().fill(tint.opacity(0.10)).frame(width: size, height: size)
                Circle().stroke(tint.opacity(0.18), lineWidth: 9).frame(width: size - 6, height: size - 6)
                if let value {
                    Circle().trim(from: 0, to: CGFloat(min(max(value, 0), 100)) / 100)
                        .stroke(tint, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                        .frame(width: size - 6, height: size - 6)
                        .rotationEffect(.degrees(-90))
                        .shadow(color: tint.opacity(0.5), radius: 6)
                    if showNumber {
                        Text("\(value)").font(.pulse(size: max(13, size * 0.32), weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary).monospacedDigit()
                    } else {
                        Image(systemName: centerIcon).font(.pulse(size: max(13, size * 0.30), weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                    }
                } else {
                    Text("–").font(.pulse(size: max(13, size * 0.32), weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .frame(width: size, height: size)
            Text(verbatim: label).font(.pulse(.label)).textCase(.uppercase).tracking(0.5)
                .foregroundColor(Pulse.text(on: tint))
            Text(verbatim: caption).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(showNumber ? "\(label) \(value.map(String.init) ?? "no data")" : "\(label), \(caption)")
    }
}

/// HOME HERO: Recovery, Sleep and Effort side by side, the way the reference apps open.
struct TodayRingsHero: View {
    let readiness: Int?
    let band: String
    var onRecovery: () -> Void = {}
    @Environment(\.modelContext) private var modelContext
    @State private var strain: StrainEngine.Result?
    @State private var sleepScore: Int?
    @State private var sleepText = ""

    var body: some View {
        VStack(spacing: 16) {
            HStack(alignment: .top, spacing: 4) {
                Button(action: onRecovery) {
                    PulseScoreRing(value: readiness, label: Tr.t("Recovery"),
                                   caption: readiness.map { Pulse.state(.recovery, Double($0)).label } ?? Tr.t("No data yet"),
                                   tint: readiness.map { Pulse.scoreTint(.recovery, Double($0)) } ?? Pulse.recovery, size: 104)
                }.buttonStyle(PulsePress())
                PulseScoreRing(value: sleepScore, label: Tr.t("Sleep"),
                               caption: sleepScore == nil ? Tr.t("No data yet") : sleepText,
                               tint: Pulse.ai, size: 104)
                PulseScoreRing(value: strain?.score, label: Tr.t("Effort"),
                               caption: strain.map { Tr.f("Aim %lld–%lld", $0.low, $0.high) } ?? Tr.t("No data yet"),
                               tint: Pulse.energy, size: 104)
            }
            if let strain {
                HStack(spacing: 8) {
                    Image(systemName: strain.decision == .hard ? "flame.fill" : (strain.decision == .light ? "figure.walk" : "moon.zzz.fill"))
                        .foregroundColor(Pulse.recovery)
                    Text(verbatim: strain.reason)
                        .font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Pulse.ink.opacity(0.05))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
        }
        .pulseCard(tint: Pulse.recovery, radius: 28, padding: 18)
        .onAppear(perform: load)
    }

    private func load() {
        let since = Calendar.current.date(byAdding: .day, value: -1, to: Date()) ?? Date()
        let sessions = (try? modelContext.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.date >= since }))) ?? []
        strain = StrainEngine.today(sessions: sessions, readiness: readiness)
        let s = BiometricStore.shared.today
        let total = s?.sleepHours ?? 0
        if total > 0 {
            // One shared sleep formula (10_DECISIONS B.1): Pulse.sleepScore in PulseSemantics.swift.
            var deepPct: Double? = nil
            var remPct: Double? = nil
            if let deep = s?.sleepDeep, let rem = s?.sleepREM {
                deepPct = deep / total * 100
                remPct = rem / total * 100
            }
            sleepScore = Pulse.sleepScore(hours: total, deepPct: deepPct, remPct: remPct)
            let m = Int((total * 60).rounded())
            sleepText = "\(m / 60)h \(m % 60)m"
        }
    }
}

/// A tinted tile: caps label, big number, small unit/goal line, optional ring. Used in 2-column grids.
struct PulseVitalTile: View {
    let title: String
    let icon: String
    let value: String
    let unit: String
    let detail: String
    let tint: Color
    var progress: Double? = nil
    var action: () -> Void = {}

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    PulseCapsLabel(title: title, icon: icon, tint: tint)
                    Spacer(minLength: 0)
                }
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 4) {
                            Text(verbatim: value).font(.pulse(size: 30, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary).monospacedDigit()
                                .lineLimit(1).minimumScaleFactor(0.6)
                            Text(verbatim: unit).font(.pulse(.caption)).foregroundColor(Pulse.text(on: tint))
                        }
                        Text(verbatim: detail).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    Spacer(minLength: 0)
                    if let progress {
                        ZStack {
                            Circle().stroke(Pulse.ink.opacity(0.10), lineWidth: 6)
                            Circle().trim(from: 0, to: CGFloat(min(max(progress, 0), 1)))
                                .stroke(tint, style: StrokeStyle(lineWidth: 6, lineCap: .round))
                                .rotationEffect(.degrees(-90))
                        }
                        .frame(width: 40, height: 40)
                    }
                }
            }
            .pulseCard(tint: tint, radius: 22, padding: 14)
            .frame(minHeight: 44)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(title) \(value) \(unit), \(detail)")
    }
}
