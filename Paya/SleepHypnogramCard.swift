import SwiftUI
import Charts

// MARK: - Sleep stages and past nights
//
// One calm card: a hypnogram (stage over time) for the night you pick, stage
// totals in plain words, efficiency, and a picker to browse the last 30 nights.
// One violet colour family, no red (a short awake spell is normal, not an alarm).
// Data: SleepStagesStore (HealthKit sleepAnalysis). Estimate, not medical.

struct SleepHypnogramCard: View {
    @State private var store = SleepStagesStore.shared
    @State private var selectedID: Date? = nil
    @State private var isOpen = false

    // MARK: Colours (violet family only)

    private func color(for stage: SleepStage) -> Color {
        switch stage {
        case .awake: return Pulse.aiText.opacity(0.40)
        case .rem:   return Pulse.aiText
        case .core:  return Pulse.ai
        case .deep:  return Color(hex: "5A48D6")
        }
    }

    // MARK: Selection

    private var nights: [SleepNight] { store.nights }

    private var selectedIndex: Int? {
        guard !nights.isEmpty else { return nil }
        if let id = selectedID, let i = nights.firstIndex(where: { $0.id == id }) { return i }
        return 0
    }

    private var selectedNight: SleepNight? {
        guard let i = selectedIndex else { return nil }
        return nights[i]
    }

    private func select(index: Int) {
        guard nights.indices.contains(index) else { return }
        Haptics.select()
        withAnimation(Pulse.Motion.micro) { selectedID = nights[index].id }
    }

    // MARK: Formatting

    private func duration(_ seconds: TimeInterval) -> String {
        let total = max(0, Int((seconds / 60).rounded()))
        let h = total / 60
        let m = total % 60
        if h == 0 { return Tr.f("%lldm", m) }
        if m == 0 { return Tr.f("%lldh", h) }
        return Tr.f("%lldh %lldm", h, m)
    }

    private func dayTitle(_ date: Date) -> String {
        let cal = Calendar.current
        if cal.isDateInToday(date) { return Tr.t("Last night") }
        if cal.isDateInYesterday(date) { return Tr.t("Night before") }
        return date.formatted(.dateTime.weekday(.wide).day().month(.abbreviated))
    }

    private func chipTitle(_ date: Date) -> String {
        date.formatted(.dateTime.weekday(.abbreviated).day())
    }

    // MARK: Body

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header

            if isOpen {
                if store.isLoading && !store.hasLoaded {
                    SwiftUI.ProgressView().padding(.vertical, 8)
                } else if let night = selectedNight {
                    picker
                    if night.hasStages {
                        chart(for: night)
                        stageRows(for: night)
                    } else {
                        Text(Tr.t("This night has no stages. Wear your Apple Watch to bed to see them."))
                            .font(.pulse(.bodySm))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    summaryRows(for: night)
                    Text(Tr.t("Estimate, not medical."))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textTertiary)
                } else {
                    emptyState
                }
            }
        }
        .payaCard(padding: 14)
        .task {
            await store.load(daysBack: 30)
        }
    }

    // MARK: Header (tap to open / close)

    private var header: some View {
        Button {
            Haptics.light()
            withAnimation(Pulse.Motion.standard) { isOpen.toggle() }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "chart.bar.xaxis")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.ai)
                    .frame(width: 28, height: 28)
                    .background(Pulse.ai.opacity(0.12))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(Tr.t("Sleep stages"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(verbatim: collapsedSummary)
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                }
                Spacer()
                Image(systemName: isOpen ? "chevron.up" : "chevron.down")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }

    private var collapsedSummary: String {
        if let n = selectedNight {
            return Tr.f("%@ · %@ asleep", dayTitle(n.wakeDay), duration(n.asleepSeconds))
        }
        if store.hasLoaded { return Tr.t("Wear your Apple Watch to bed to see stages") }
        return ""
    }

    // MARK: Picker

    private var picker: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                navButton(icon: "chevron.left",
                          label: Tr.t("Earlier night"),
                          enabled: (selectedIndex ?? 0) < nights.count - 1) {
                    if let i = selectedIndex { select(index: i + 1) }
                }
                Spacer(minLength: 0)
                Text(verbatim: selectedNight.map { dayTitle($0.wakeDay) } ?? "")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                navButton(icon: "chevron.right",
                          label: Tr.t("Later night"),
                          enabled: (selectedIndex ?? 0) > 0) {
                    if let i = selectedIndex { select(index: i - 1) }
                }
            }

            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        // Oldest on the left, newest on the right.
                        ForEach(nights.reversed()) { n in
                            dateChip(n)
                                .id(n.id)
                        }
                    }
                    .padding(.horizontal, 2)
                }
                .onAppear {
                    if let id = selectedNight?.id { proxy.scrollTo(id, anchor: .trailing) }
                }
                .onChange(of: selectedID) { _, new in
                    guard let id = new else { return }
                    withAnimation(Pulse.Motion.micro) { proxy.scrollTo(id, anchor: .center) }
                }
            }
        }
    }

    private func navButton(icon: String, label: String, enabled: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(enabled ? Pulse.aiText : Pulse.textDisabled)
                .frame(width: 44, height: 44)
                .background(Pulse.ai.opacity(enabled ? 0.14 : 0.06))
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .accessibilityLabel(label)
    }

    private func dateChip(_ n: SleepNight) -> some View {
        let isSel = n.id == selectedNight?.id
        return Button {
            Haptics.select()
            withAnimation(Pulse.Motion.micro) { selectedID = n.id }
        } label: {
            Text(verbatim: chipTitle(n.wakeDay))
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(isSel ? Pulse.onFill : Pulse.textSecondary)
                .padding(.horizontal, 14)
                .frame(minWidth: 44, minHeight: 44)
                .background(Capsule().fill(isSel ? Pulse.aiText : Pulse.ai.opacity(0.12)))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(dayTitle(n.wakeDay))
        .accessibilityAddTraits(isSel ? .isSelected : [])
    }

    // MARK: Hypnogram

    private func chart(for night: SleepNight) -> some View {
        let order = SleepStage.chartOrder.map { $0.label }
        return Chart(night.segments) { seg in
            RectangleMark(
                xStart: .value("Start", seg.start),
                xEnd: .value("End", seg.end),
                y: .value("Stage", seg.stage.label),
                height: .ratio(0.78)
            )
            .foregroundStyle(color(for: seg.stage))
            .cornerRadius(3)
        }
        .chartYScale(domain: order)
        .chartXScale(domain: night.bedStart...night.bedEnd)
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine().foregroundStyle(Pulse.textDisabled.opacity(0.3))
                AxisValueLabel(format: .dateTime.hour().minute())
                    .font(.pulse(size: 13))
                    .foregroundStyle(Pulse.textSecondary)
            }
        }
        .chartYAxis {
            AxisMarks(values: order) { _ in
                AxisValueLabel()
                    .font(.pulse(size: 13))
                    .foregroundStyle(Pulse.textSecondary)
            }
        }
        .frame(height: 190)
        .accessibilityLabel(Tr.f("Sleep stages chart, %@", dayTitle(night.wakeDay)))
    }

    // MARK: Rows

    private func stageRows(for night: SleepNight) -> some View {
        // Deep first: it is the stage people care about most.
        let order: [SleepStage] = [.deep, .core, .rem, .awake]
        return VStack(spacing: 0) {
            ForEach(order, id: \.rawValue) { st in
                HStack(spacing: 10) {
                    Circle().fill(color(for: st)).frame(width: 12, height: 12)
                    Text(verbatim: st.label)
                        .font(.pulse(.body))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(verbatim: duration(night.seconds(st)))
                        .font(.pulse(.body))
                        .foregroundColor(Pulse.textPrimary)
                        .monospacedDigit()
                }
                .frame(minHeight: 36)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func summaryRows(for night: SleepNight) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(Tr.t("Asleep"))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: duration(night.asleepSeconds))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .monospacedDigit()
            }
            .frame(minHeight: 28)
            if let eff = night.efficiency {
                Text(Tr.f("Efficiency %lld%%: the share of your time in bed that you were asleep.", Int((eff * 100).rounded())))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: Empty state

    private var emptyState: some View {
        HStack(spacing: 10) {
            Image(systemName: "applewatch")
                .foregroundColor(Pulse.ai)
            Text(Tr.t("Wear your Apple Watch to bed to see stages"))
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 4)
    }
}
