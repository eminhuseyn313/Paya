import SwiftUI

// Dec 30 (Emin, Watch screenshots: "the journey to reach any part of the feature ... is too hard",
// picks "Saat naviqasiyası: A · Ana səhifə + siyahı", "Düymə ölçüsü: A · Tam en").
// One home: Hazırlıq ring + one full-width start button + the next dose, then a short list.
// Every screen of the old 14-page pager is still here, at most 2 taps away. Nothing removed.

enum WatchDest: Hashable {
    case workout, today, readiness, rings, meds, water, pain
    case tools, breathe, hrv, checkIn, intervals, alarm, cardio, standUp
}

struct WatchHomeView: View {
    @Binding var path: [WatchDest]
    @State private var wc = WatchConnectivityManager.shared
    @State private var offline = OfflineSessionManager.shared

    /// The phone's Hazırlıq while it is from the last 24 hours.
    private var score: Int? {
        guard let s = wc.phoneReadinessScore, let ts = wc.phoneReadinessTimestamp,
              Date().timeIntervalSince(ts) < 24 * 3600 else { return nil }
        return s
    }
    private var nextDose: WatchConnectivityManager.WatchMed? { wc.meds.first { !$0.taken } }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Button { path.append(.readiness) } label: { ring }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(score.map { "\(SW.t("Readiness", "Hazırlıq")) \($0)" } ?? SW.t("Readiness", "Hazırlıq")))

                Button { path.append(.workout) } label: {
                    Label(offline.hasPlan ? SW.t("Start: ", "Başla: ") + offline.dayName : SW.t("Start workout", "Məşqə başla"),
                          systemImage: "play.fill")
                }
                .buttonStyle(.payaWatch(WatchPulse.energy))

                if let dose = nextDose {
                    Button { path.append(.meds) } label: {
                        HStack(spacing: 6) {
                            Image(systemName: "pills.fill").foregroundColor(WatchPulse.positive)
                            Text(verbatim: dose.name).lineLimit(1)
                            Spacer(minLength: 2)
                            Text(verbatim: "\(wc.meds.filter(\.taken).count)/\(wc.meds.count)")
                                .foregroundColor(WatchPulse.textTertiary).monospacedDigit()
                        }
                        .font(.pulse(size: 14, weight: .semibold))
                        .padding(.horizontal, 10)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPulse.surface))
                    }
                    .buttonStyle(.plain)
                }

                row(.today, "sun.max.fill", WatchPulse.warning, SW.t("Today", "Bu gün"))
                if !wc.meds.isEmpty {
                    row(.meds, "pills.fill", WatchPulse.positive, SW.t("Supplements", "Qida əlavələri"),
                        "\(wc.meds.filter(\.taken).count)/\(wc.meds.count)")
                }
                row(.water, "drop.fill", WatchPulse.hydration, SW.t("Water", "Su"))
                row(.pain, "square.and.pencil", WatchPulse.vitals, SW.t("Quick log", "Tez qeyd"))   // Jan 2 2027: it opens weight and meals
                row(.rings, "circle.circle", WatchPulse.ai, SW.t("Rings", "Halqalar"))
                row(.tools, "square.grid.2x2.fill", WatchPulse.recovery, SW.t("Tools", "Alətlər"), "7")
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle(Text(verbatim: "Paya"))
    }

    private var ring: some View {
        let st = WatchState.recovery(Double(score ?? 0))
        return VStack(spacing: 2) {
            ZStack {
                Circle().stroke(WatchPulse.surface, lineWidth: 8)
                Circle().trim(from: 0, to: Double(score ?? 0) / 100)
                    .stroke(st.color, style: StrokeStyle(lineWidth: 8, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                VStack(spacing: 0) {
                    Text(verbatim: score.map(String.init) ?? "–")
                        .font(.pulse(size: 30, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor(WatchPulse.textPrimary)
                    Text(verbatim: score == nil ? SW.t("Readiness", "Hazırlıq") : st.label)
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(st.textColor)
                        .lineLimit(1).minimumScaleFactor(0.7)
                }
            }
            .frame(width: 96, height: 96)
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ d: WatchDest, _ icon: String, _ tint: Color, _ title: String, _ value: String? = nil) -> some View {
        Button { path.append(d) } label: { WatchRow(icon: icon, tint: tint, title: title, value: value) }
            .buttonStyle(.plain)
    }
}

/// One list row: icon, one-line title, small value. 44 pt tall.
struct WatchRow: View {
    let icon: String
    let tint: Color
    let title: String
    var value: String? = nil

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(tint).frame(width: 22)
            Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(WatchPulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.75)
            Spacer(minLength: 2)
            if let value {
                Text(verbatim: value).font(.pulse(size: 13, weight: .semibold)).foregroundColor(WatchPulse.textTertiary)
                    .monospacedDigit()
            }
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, minHeight: 44)
        .background(RoundedRectangle(cornerRadius: 14).fill(WatchPulse.surface))
        .contentShape(Rectangle())
    }
}

/// Alətlər: the seven less-used screens, one tap each.
struct WatchToolsView: View {
    @Binding var path: [WatchDest]

    var body: some View {
        ScrollView {
            VStack(spacing: 6) {
                tool(.breathe, "wind", WatchPulse.hydration, SW.t("Breathe", "Nəfəs"))
                tool(.hrv, "waveform.path.ecg", WatchPulse.recovery, SW.t("HRV check", "HRV yoxla"))
                tool(.checkIn, "checklist", WatchPulse.positive, SW.t("Morning check-in", "Səhər yoxlaması"))
                tool(.intervals, "timer", WatchPulse.energy, SW.t("Intervals", "İntervallar"))
                tool(.alarm, "alarm.fill", WatchPulse.warning, SW.t("Smart alarm", "Ağıllı zəngli saat"))
                tool(.cardio, "figure.rower", WatchPulse.ai, SW.t("Counter", "Sayğac"))
                tool(.standUp, "figure.stand", WatchPulse.vitals, SW.t("Stand-up test", "Ayağa qalx testi"))
            }
            .padding(.horizontal, 4)
        }
        .navigationTitle(Text(verbatim: SW.t("Tools", "Alətlər")))
    }

    private func tool(_ d: WatchDest, _ icon: String, _ tint: Color, _ title: String) -> some View {
        Button { path.append(d) } label: { WatchRow(icon: icon, tint: tint, title: title) }
            .buttonStyle(.plain)
    }
}
