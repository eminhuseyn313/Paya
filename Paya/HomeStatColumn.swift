import SwiftUI

/// Dec 30 (Emin, Home pick B: "Bədən solda, rəqəmlər sağda"): today's numbers in one column beside the body,
/// so Hazırlıq, Yuxu, Məşq, Zülal, Su and Addım are all seen without scrolling (Bevel / Apple Fitness style).
/// Same taps as the old five rings: Water adds 250 ml on tap, details on long press.
struct HomeStat: Identifiable {
    let id: String
    let icon: String
    let title: String
    let value: String
    var sub: String? = nil
    /// Dec 30 ("Bər…", "bu həf…" were cut): a word that doesn't fit beside the number goes on its own line.
    var subBelow: Bool = false
    let progress: Double
    let tint: Color
    var learning: Bool = false   // Noop D1 learning ring (readiness only)
    let action: () -> Void
    var longPress: (() -> Void)? = nil
}

struct HomeStatColumn: View {
    let stats: [HomeStat]

    var body: some View {
        VStack(spacing: 6) {
            ForEach(stats) { s in
                Button { s.action(); Haptics.light() } label: { row(s) }
                    .buttonStyle(PulsePress())
                    .contextMenu {
                        if let more = s.longPress {
                            Button { more() } label: { Label(Tr.t("Details"), systemImage: "info.circle") }
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: s.title + ", " + s.value + (s.sub.map { " " + $0 } ?? "")))
                    .accessibilityActions {
                        if let more = s.longPress { Button(Tr.t("Details")) { more() } }
                    }
            }
        }
    }

    @ViewBuilder
    private func ring(_ s: HomeStat) -> some View {
        let r = ZStack {
            Circle().stroke(s.tint.opacity(0.18), lineWidth: 3.5)
            Circle().trim(from: 0, to: max(0.02, min(1, s.progress)))
                .stroke(s.tint, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Image(systemName: s.icon).font(.pulse(size: 12, weight: .semibold)).foregroundColor(s.tint)
        }
        .frame(width: 30, height: 30)
        if s.learning {
            r.noopLearningRing([.hrv, .restingHR, .sleepHours], size: 30, toggleOnTap: false)
        } else {
            r
        }
    }

    private func row(_ s: HomeStat) -> some View {
        HStack(spacing: 8) {
            ring(s)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: s.title)
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.85)
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(verbatim: s.value)
                        .font(.pulse(size: 17, weight: .heavy, design: .rounded)).monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .layoutPriority(1)
                    if let sub = s.sub, !s.subBelow {
                        Text(verbatim: sub)
                            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(s.tint)
                            .lineLimit(1).minimumScaleFactor(0.75)
                    }
                }
                if let sub = s.sub, s.subBelow {
                    // QA Dec 31: two lines, so "Connect Health or check in" (no readiness data) is not cut.
                    Text(verbatim: sub)
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(s.tint)
                        .lineLimit(2).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 52, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.ink.opacity(0.05)))
        .contentShape(Rectangle())
    }
}

/// Dec 30 (Emin, "Plus düymələri: Bir düymə"): one "+ Əlavə et" for every quick add on Home
/// (exercises for a workout without sets, meal, water, weight, feeling, own body picture).
struct HomeAddAction: Identifiable {
    let id: String
    let icon: String
    let title: String
    let run: () -> Void
}
