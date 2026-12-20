import SwiftUI
import SwiftData

// Same "wall of cards" fix applied to Progress/Nutrition — 8 uniform cards
// in one scroll split into today's inputs vs. Apple Health / AI insights.
private enum HealthSection: String, CaseIterable, Identifiable {
    case today = "Today's Log"
    case insights = "Insights"
    var id: String { rawValue }
}

struct HealthView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var vm = HealthViewModel()
    @State private var notesText: String = ""
    @State private var section: HealthSection = .today
    @State private var showHealthActivities = false

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
            ScrollView {
                VStack(spacing: 14) {

                    // Flare day toggle — frequently checked/toggled, stays
                    // visible above the section picker.
                    FlareDayToggle(vm: vm, appState: appState, modelContext: modelContext)

                    Picker("Section", selection: $section) {
                        ForEach(HealthSection.allCases) { s in
                            Text(Tr.t(s.rawValue)).tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.top, 4)

                    switch section {
                    case .today:
                        // HERO: Daily sliders — the two inputs most people
                        // touch every single day, always visible.
                        JointPainCard(vm: vm, appState: appState, modelContext: modelContext)
                        SleepTrackerCard(vm: vm, appState: appState, modelContext: modelContext)

                        // Group 1: Health tracking inputs
                        ProgressCollapsible(
                            title: Tr.t("Health tracking"),
                            icon: "list.clipboard.fill",
                            color: "2563EB"
                        ) {
                            SymptomLogCard()
                            MedicationsCard()
                            BloodPressureCard()
                            OutdoorTimeCard()
                            HealthActivitiesCard(onOpen: { showHealthActivities = true })
                        }

                        // Group 2: Risk & observations
                        ProgressCollapsible(
                            title: Tr.t("Risk & observations"),
                            icon: "exclamationmark.shield.fill",
                            color: "B45309"
                        ) {
                            FlareRiskFactorsCard()
                            SorenessCorrelationCard()
                                .requiresPro()
                            NotesCard(vm: vm, notesText: $notesText, modelContext: modelContext)
                        }

                    case .insights:
                        AppleHealthCard(vm: vm)
                        SleepStagesCard()
                        MindfulMinutesCard()
                        WeeklyHealthGoalsCard(modelContext: modelContext)
                        SupplementAdviceCard(vm: vm, apiKey: appState.anthropicAPIKey, condition: ProfileStore.current(context: modelContext)?.chronicCondition ?? .rheumatoidArthritis)
                            .requiresPro()
                    }

                    Spacer().frame(height: 40)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .frame(width: geo.size.width)
            }
            }
            .navigationTitle("Health")
            .navigationBarTitleDisplayMode(.large)
        }
        .onAppear {
            vm.load(context: modelContext)
            notesText = vm.todaysLog?.notes ?? ""
            Task {
                await vm.loadHealthKitData()
            }
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            vm.load(context: modelContext)
            Task { await vm.loadHealthKitData() }
        }
        .sheet(isPresented: $showHealthActivities) {
            HealthActivitiesView()
        }
    }
}

// MARK: - Apple Health Card

struct AppleHealthCard: View {
    var vm: HealthViewModel

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "heart.fill")
                    .foregroundColor(Pulse.vitals)
                Text("Apple Health")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if vm.healthKitAuthorized {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundColor(Pulse.positive)
                        .font(.pulse(.caption))
                }
            }

            if !vm.healthKitAuthorized {
                Text("Turn on Apple Health to see your sleep, heart rate and steps here.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.vertical, 10)
            } else {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    HealthMetricCard(
                        icon: "moon.fill",
                        label: Tr.t("Sleep"),
                        value: vm.applHealthSleepHours.map { String(format: "%.1fh", $0) } ?? "—",
                        color: Pulse.ai
                    )
                    HealthMetricCard(
                        icon: "heart.fill",
                        label: Tr.t("Resting HR"),
                        value: vm.applHealthRestingHR.map { "\($0)" } ?? "—",
                        color: Pulse.vitals
                    )
                    HealthMetricCard(
                        icon: "waveform.path.ecg",
                        label: Tr.t("HRV"),
                        value: vm.applHealthHRV.map { String(format: "%.0f ms", $0) } ?? "—",
                        color: Pulse.hydration
                    )
                    HealthMetricCard(
                        icon: "figure.walk",
                        label: Tr.t("Steps"),
                        value: vm.applHealthSteps.map { "\($0)" } ?? "—",
                        color: Pulse.positive
                    )
                    HealthMetricCard(
                        icon: "speaker.wave.2.fill",
                        label: Tr.t("Avg Noise"),
                        value: vm.applHealthAvgNoiseDb.map { "\(Int($0))dB" } ?? "—",
                        color: (vm.applHealthAvgNoiseDb ?? 0) >= 70 ? Pulse.warning : Color(hex: "6B7280")
                    )
                }
            }
        }
        .payaCard(padding: 14)
    }
}

struct HealthMetricCard: View {
    var icon: String
    var label: String
    var value: String
    var color: Color

    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 2) {
                Text(value)
                    .font(.pulse(size: 15, weight: .bold))
                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            Spacer()
        }
        .padding(10)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Flare Day

struct FlareDayToggle: View {
    var vm: HealthViewModel
    var appState: AppState
    var modelContext: ModelContext

    var body: some View {
        Button {
            let newVal = !(vm.todaysLog?.isFlareDay ?? false)
            vm.updateFlareDay(newVal, context: modelContext, appState: appState)
            Haptics.medium()
        } label: {
            HStack(spacing: 12) {
                Image(systemName: appState.isFlareDay
                      ? "exclamationmark.triangle.fill"
                      : "checkmark.shield.fill")
                    .font(.title3)
                    .foregroundColor(appState.isFlareDay
                        ? Pulse.warning
                        : Pulse.positive)
                VStack(alignment: .leading, spacing: 2) {
                    Text(appState.isFlareDay ? Tr.t("Flare day") : Tr.t("No flare"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text(appState.isFlareDay
                         ? Tr.t("Weights reduced 25% · Tap to clear")
                         : Tr.t("Tap if you feel a flare coming on"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
            }
            .padding(14)
            .background(appState.isFlareDay
                ? Pulse.warning.opacity(0.1)
                : Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 14))
        }
    }
}

// MARK: - Joint Pain

struct JointPainCard: View {
    var vm: HealthViewModel
    var appState: AppState
    var modelContext: ModelContext

    @State private var painLevel: Double = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Joint pain")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text("\(Int(painLevel))/10")
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.text(on: painColor))
            }
            Slider(value: $painLevel, in: 0...10, step: 1) { editing in
                if !editing {
                    vm.updatePainLevel(Int(painLevel), context: modelContext, appState: appState)
                }
            }
            .tint(painColor)
            if painLevel >= 4 {
                Text("A flare may be more likely today. Check Home for the update.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 14)
        .onAppear {
            painLevel = Double(vm.todaysLog?.jointPainLevel ?? 0)
        }
    }

    var painColor: Color {
        switch painLevel {
        case 0...3:  return Pulse.positive
        case 4...6:  return Pulse.warning
        default:     return Pulse.critical
        }
    }
}

// MARK: - Sleep

struct SleepTrackerCard: View {
    var vm: HealthViewModel
    var appState: AppState
    var modelContext: ModelContext

    @State private var sleepHours: Double = 7.0
    @State private var editing = false
    /// Health already has last night's sleep: show it read-only, steppers only on Edit.
    private var fromHealth: Bool { vm.applHealthSleepHours != nil }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "moon.zzz.fill")
                    .foregroundColor(Pulse.ai)
                Text("Sleep last night")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text(verbatim: String(format: "%.1fh", sleepHours))
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
            }
            if fromHealth && !editing {
                Button { editing = true } label: {
                    Label(Tr.t("Apple Watch · edit"), systemImage: "applewatch")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        .frame(minHeight: 44, alignment: .leading)
                }.buttonStyle(.plain)
            } else {
            // Plain steppers instead of the oversized system slider thumb.
            HStack(spacing: 12) {
                sleepStep(systemName: "minus", delta: -0.5)
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Pulse.ai.opacity(0.18))
                        Capsule().fill(Pulse.ai)
                            .frame(width: geo.size.width * CGFloat((sleepHours - 3) / 7))
                    }
                }
                .frame(height: 8)
                sleepStep(systemName: "plus", delta: 0.5)
            }
            }
        }
        .payaCard(padding: 14)
        .onAppear {
            sleepHours = vm.applHealthSleepHours ?? vm.todaysLog?.sleepHours ?? 7.0
        }
    }

    private func sleepStep(systemName: String, delta: Double) -> some View {
        Button {
            let next = min(10, max(3, sleepHours + delta))
            guard next != sleepHours else { return }
            sleepHours = next
            Haptics.light()
            vm.updateSleepHours(next, context: modelContext, appState: appState)
        } label: {
            Image(systemName: systemName)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                .frame(width: 44, height: 44)
                .background(Circle().fill(Pulse.ai.opacity(0.18)))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Tr.t(delta < 0 ? Tr.t("Less sleep") : Tr.t("More sleep")))
    }
}

// MARK: - Water Intake
// Syncs with the watch app — logging from either side updates both.

struct WaterIntakeCard: View {
    var modelContext: ModelContext

    @State private var waterMl: Int = 0
    @State private var caffeineMg: Double = 0
    @State private var selectedDrink: DrinkType = .water

    private var progress: Double {
        min(1.0, Double(waterMl) / Double(WaterStore.dailyTargetMl))
    }
    private var liters: String {
        String(format: "%.1fL", Double(waterMl) / 1000.0)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "drop.fill")
                    .foregroundColor(Pulse.recovery)
                Text("Liquid")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text("\(liters) / \(String(format: "%.1fL", Double(WaterStore.dailyTargetMl) / 1000.0))")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Pulse.recovery.opacity(0.15))
                    Capsule()
                        .fill(Pulse.recovery)
                        .frame(width: geo.size.width * progress)
                        .animation(.spring(response: 0.4), value: progress)
                }
            }
            .frame(height: 8)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(DrinkType.allCases) { type in
                        Button {
                            withAnimation(.spring(response: 0.25)) { selectedDrink = type }
                        } label: {
                            VStack(spacing: 3) {
                                ZStack {
                                    Circle()
                                        .fill(selectedDrink == type
                                              ? Color(hex: type.colorHex).opacity(0.18)
                                              : Pulse.surfaceElevatedFallback)
                                        .frame(width: 36, height: 36)
                                    Image(systemName: type.icon)
                                        .font(.pulse(.caption))
                                        .foregroundColor(selectedDrink == type ? Color(hex: type.colorHex) : .secondary)
                                }
                                Text(type.displayName)
                                    .font(.pulse(size: 13, weight: selectedDrink == type ? .bold : .medium))
                                    .foregroundColor(selectedDrink == type ? .primary : .secondary)
                                    .lineLimit(1)
                            }
                            .frame(width: 48)
                        }
                        .buttonStyle(PulsePress())
                    }
                }
            }

            // Component preview
            if !selectedDrink.components.isEmpty {
                HStack(spacing: 8) {
                    ForEach(selectedDrink.components, id: \.label) { comp in
                        HStack(spacing: 3) {
                            Image(systemName: comp.icon)
                                .font(.pulse(.caption))
                                .foregroundColor(Color(hex: comp.hex))
                            Text("\(comp.value)")
                                .font(.pulse(.caption))
                        }
                    }
                    Spacer()
                    Text("per 250ml")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }

            HStack(spacing: 8) {
                let amounts = selectedDrink == .espresso ? [30, 60, 90] : [100, 250, 500]
                let btnColor = Color(hex: selectedDrink.colorHex)
                ForEach(amounts, id: \.self) { amount in
                    Button {
                        add(amount)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "plus.circle.fill")
                                .font(.pulse(.caption))
                            Text("\(amount)ml")
                        }
                        .font(.pulse(.caption))
                        .foregroundColor(btnColor)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(btnColor.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            if caffeineMg >= 50 {
                Text(Tr.f("About %lldmg of caffeine today. It may change how you sleep tonight.", Int(caffeineMg)))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 14)
        .onAppear {
            waterMl = WaterStore.todayTotal(context: modelContext)
            caffeineMg = WaterStore.todayCaffeineMg(context: modelContext)
        }
    }

    private func add(_ ml: Int) {
        waterMl = WaterStore.addWater(ml, drinkType: selectedDrink, context: modelContext)
        caffeineMg = WaterStore.todayCaffeineMg(context: modelContext)
        WatchSessionManager.shared.pushWaterTotal(waterMl)
        Haptics.light()
    }
}

// MARK: - Energy

struct EnergyLevelCard: View {
    var vm: HealthViewModel
    var appState: AppState
    var modelContext: ModelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Energy level")
                .font(.pulse(size: 15, weight: .semibold))
            HStack(spacing: 8) {
                ForEach(1...3, id: \.self) { level in
                    Button {
                        vm.updateEnergyLevel(level, context: modelContext, appState: appState)
                        Haptics.light()
                    } label: {
                        Text(appState.energyLabel(level))
                            .font(.pulse(size: 15, weight: .semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(vm.todaysLog?.energyLevel == level
                                ? appState.energyColor(level)
                                : Pulse.surfaceElevatedFallback)
                            .foregroundColor(vm.todaysLog?.energyLevel == level
                                ? .white
                                : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Notes

struct NotesCard: View {
    var vm: HealthViewModel
    @Binding var notesText: String
    var modelContext: ModelContext

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Notes")
                .font(.pulse(size: 15, weight: .semibold))
            TextField(text: $notesText,
                      prompt: Text(verbatim: Tr.t("Symptoms, thoughts, observations")).foregroundColor(Pulse.textSecondary),
                      axis: .vertical) {
                Text("Notes")
            }
                .font(.pulse(size: 15, weight: .medium))
                .foregroundColor(Pulse.textPrimary)
                .lineLimit(3...6)
                .padding(10)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.white.opacity(0.14), lineWidth: 1))
                .onChange(of: notesText) { _, val in
                    vm.updateNotes(val, context: modelContext)
                }
        }
        .payaCard(padding: 14)
    }
}

// MARK: - Supplement AI Advice

struct SupplementAdviceCard: View {
    var vm: HealthViewModel
    var apiKey: String
    var condition: ChronicCondition

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: AIService.shared.providerIcon)
                    .foregroundColor(Pulse.ai)
                Text("Health advice")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text(AIService.shared.providerName)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(Capsule())
            }
            if let advice = vm.supplementAdvice {
                Text(advice)
                    .font(.pulse(.bodySm))
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                Text("Get AI advice based on today's pain, sleep, and energy.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            Button {
                Task {
                    await vm.fetchSupplementAdvice(apiKey: apiKey, condition: condition)
                }
            } label: {
                HStack {
                    if vm.isFetchingAI {
                        ProgressView().tint(Pulse.onFill)
                    } else {
                        Image(systemName: "sparkles")
                        Text(vm.supplementAdvice == nil ? Tr.t("Get advice") : Tr.t("New advice"))
                    }
                }
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(Pulse.ai)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
            .disabled(vm.isFetchingAI)

            Text("Not medical advice. Consult your doctor.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .frame(maxWidth: .infinity, alignment: .center)
        }
        .payaCard(padding: 14)
    }
}
