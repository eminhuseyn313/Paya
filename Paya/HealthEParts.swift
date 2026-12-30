import SwiftUI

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

    var body: some View {
        let z = HealthE.zone(score)
        VStack(spacing: 16) {
            Button { Haptics.light(); onWhy() } label: {
                VStack(spacing: 6) {
                    HealthGlowRing(progress: Double(score) / 100, c1: z.0, c2: z.1, size: 170, label: "\(score)")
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

/// "Bugünkü rəy": one line that follows today's call, Yenilə and •••.
struct HealthAdviceRow<MenuItems: View>: View {
    let line: String
    let onOpen: () -> Void
    let onRefresh: () -> Void
    @ViewBuilder let menu: () -> MenuItems

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles").font(.pulse(size: 18, weight: .semibold)).foregroundColor(Color(hex: "FF7A45"))
            Button { onOpen() } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(Tr.t("Today's advice")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                    Text(verbatim: line).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(2).multilineTextAlignment(.leading)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            Button { Haptics.light(); onRefresh() } label: {
                Image(systemName: "arrow.triangle.2.circlepath").foregroundColor(Pulse.textSecondary).frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(Tr.t("Refresh")))
            Menu { menu() } label: {
                Image(systemName: "ellipsis").foregroundColor(Pulse.textSecondary).frame(width: 44, height: 44)
            }
            .accessibilityLabel(Text(Tr.t("More")))
        }
        .padding(.leading, 16).padding(.trailing, 6).padding(.vertical, 8)
        // Dec 30 (Emin's screenshot, red circle): the flat fill made this row look unboxed and stuck to the
        // Qida əlavələri card above. Same card surface as the cards around it now.
        .pulseSurface(padding: 0)
    }
}
