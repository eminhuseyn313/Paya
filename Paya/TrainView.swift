import SwiftUI
import SwiftData
import Combine

struct TrainView: View {

    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    @State private var vm: TrainViewModel? = nil
    @State private var showDiscardConfirm = false
    @State private var showCompleteSheet = false
    @State private var showReflectionSheet = false
    @State private var showCelebration = false
    @State private var showFlareToggle = false
    @State private var showLibrary = false
    @State private var showSessionEditor = false
    @State private var showDaysManager = false
    @State private var showProgramPicker = false
    @State private var sessionDurationTicker: Int = 0
    @State private var showTrainingCoach = false
    @State private var coachProfile: PersonProfile? = nil
    @State private var showAddExerciseForToday = false
    @State private var showMobilityCheckIn = false
    @State private var hasTodaysMobilityCheckIn = false
    @State private var section: TrainSection = .workout
    @State private var showPlanSheet = false
    @State private var expandedExerciseIds: Set<String> = []


    let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        NavigationStack {
            ScrollViewReader { scrollProxy in
            ScrollView {
                if let vm = vm {
                    VStack(spacing: 14) {

                        // Active session live header
                        if vm.isSessionActive {
                            SessionLiveHeader(vm: vm, ticker: sessionDurationTicker)
                        }

                        // Rest timer — the most critical mid-session feature
                        if RestTimerManager.shared.isActive {
                            RestTimerBar(manager: RestTimerManager.shared)
                                .id("restTimer")
                        }

                        // Live comparison vs last session
                        if vm.isSessionActive {
                            SessionComparisonBanner(vm: vm, ticker: sessionDurationTicker)
                        }

                        // Pre-session context (hidden during active session to reduce noise)
                        if !vm.isSessionActive {
                            // Deload alert — only shows during deload weeks
                            DeloadCard(onChanged: {
                                Task {
                                    await vm.loadRecoveryContext(
                                        context: modelContext,
                                        appState: appState
                                    )
                                }
                            })
                        }

                        if !vm.isSessionActive {
                            Picker("", selection: $section) {
                                ForEach(TrainSection.allCases) { Text($0.rawValue).tag($0) }
                            }
                            .pickerStyle(.segmented)
                        }

                        if section == .history && !vm.isSessionActive {
                            SessionHistoryCardV2()
                        } else {

                        DayPickerBar(vm: vm, modelContext: modelContext)

                        if !vm.isSessionActive {
                            // Unified day header with inline recovery + quick-switch
                            DayHeaderCard(
                                vm: vm,
                                adjustment: vm.currentAdjustment,
                                hrvPeriodization: vm.hrvPeriodization,
                                showQuickSwitch: {
                                    if let adj = vm.currentAdjustment {
                                        return (adj.severity == .caution || adj.severity == .deload)
                                            && vm.fullExerciseCountBeforeQuickMode == nil
                                    }
                                    return false
                                }(),
                                onQuickSwitch: { vm.applyQuickSessionMode() },
                                isFlareDay: appState.flareEngineEnabled && appState.isFlareDay,
                                flareText: appState.flareWarningText
                            )

                            // One labelled home for everything that is not "do today's workout"
                            PlanAndCoachRow(
                                needsMobility: !hasTodaysMobilityCheckIn,
                                onOpen: { showPlanSheet = true }
                            )
                        } else if appState.flareEngineEnabled && appState.isFlareDay {
                            FlareNotice(text: appState.flareWarningText)
                        }

                        if vm.orderedExercises.isEmpty {
                            EmptyDayCard(
                                dayName: vm.selectedDay.name,
                                dayColor: vm.selectedDay.color,
                                onCompose: { showSessionEditor = true }
                            )
                        }

                        if vm.isSessionActive {
                            Button {
                                showAddExerciseForToday = true
                            } label: {
                                Label("Add exercise for today", systemImage: "plus.circle.fill")
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundColor(vm.selectedDay.color)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 14)
                                    .background(vm.selectedDay.color.opacity(0.08))
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                                    .overlay(
                                        RoundedRectangle(cornerRadius: 14)
                                            .stroke(vm.selectedDay.color.opacity(0.25), lineWidth: 1)
                                    )
                            }
                        }

                        ForEach(Array(vm.orderedExercises.enumerated()), id: \.element.id) { index, exercise in
                            if let state = vm.exerciseStates[exercise.id] {
                                if vm.isSessionActive || expandedExerciseIds.contains(exercise.id) {
                                    ExerciseCardView(
                                        vm: vm,
                                        exercise: exercise,
                                        state: state,
                                        exerciseNumber: index + 1,
                                        totalExercises: vm.orderedExercises.count
                                    )
                                    .overlay(alignment: .topTrailing) {
                                        if !vm.isSessionActive {
                                            Button {
                                                withAnimation(.easeInOut(duration: 0.2)) { _ = expandedExerciseIds.remove(exercise.id) }
                                            } label: {
                                                Image(systemName: "chevron.up.circle.fill")
                                                    .font(.title3)
                                                    .foregroundColor(Pulse.textTertiary)
                                                    .frame(width: 44, height: 44)
                                            }
                                            .accessibilityLabel("Collapse")
                                        }
                                    }
                                } else {
                                    SlimExerciseRow(
                                        number: index + 1,
                                        exercise: exercise,
                                        color: vm.selectedDay.color
                                    ) {
                                        Haptics.light()
                                        withAnimation(.easeInOut(duration: 0.2)) { _ = expandedExerciseIds.insert(exercise.id) }
                                    }
                                }
                            }
                        }

                        Spacer().frame(height: 12)
                        }   // end workout section
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .frame(maxWidth: .infinity)
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .padding(.top, 100)
                }
            }
            .onChange(of: RestTimerManager.shared.isActive) { _, isActive in
                if isActive {
                    withAnimation(.easeOut(duration: 0.3)) {
                        scrollProxy.scrollTo("restTimer", anchor: .top)
                    }
                }
            }
            }
            .navigationTitle("Train")
            .navigationBarTitleDisplayMode(.large)
            .safeAreaInset(edge: .bottom) {
                if let vm = vm, !vm.orderedExercises.isEmpty, (section == .workout || vm.isSessionActive) {
                    BottomActionBar(
                        vm: vm,
                        onStart: {
                            vm.isSimpleMode = false
                            vm.startSession(appState: appState)
                            Haptics.medium()
                        },
                        onStartSimple: {
                            vm.isSimpleMode = true
                            vm.startSession(appState: appState)
                            Haptics.medium()
                        },
                        onDiscard: { showDiscardConfirm = true },
                        onComplete: { showCompleteSheet = true }
                    )
                }
            }
            .toolbar {
                // A single labeled "Manage" menu replaces 4 unlabeled icon
                // buttons. Research basis: NN/g finds icons alone rarely
                // communicate meaning ("it's really rare for icons to stand
                // on their own"), and a 179-participant NN/g usability study
                // found icon-only navigation had the lowest usage (44%) and
                // slowest time-to-navigate of all sites tested. Material
                // Design's guidance for several disparate actions with no
                // single obvious entry point is to consolidate them into one
                // labeled menu/list rather than a row of icons. The flare
                // toggle stays separate and icon-only since its two states
                // are already visually distinct (fill + color change), not
                // dependent on glyph recognition alone.
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Button {
                            showProgramPicker = true
                        } label: {
                            Label("Choose a Program", systemImage: "list.clipboard")
                        }
                        .disabled(vm?.isSessionActive == true)

                        Button {
                            showDaysManager = true
                        } label: {
                            Label("Manage Training Days", systemImage: "calendar.badge.plus")
                        }
                        .disabled(vm?.isSessionActive == true)

                        Button {
                            showSessionEditor = true
                        } label: {
                            Label("Customize Today's Exercises", systemImage: "slider.horizontal.3")
                        }
                        .disabled(vm?.isSessionActive == true)

                        Button {
                            showLibrary = true
                        } label: {
                            Label("Exercise Library", systemImage: "books.vertical")
                        }
                    } label: {
                        Label("Manage", systemImage: "ellipsis.circle")
                            .labelStyle(.titleAndIcon)
                            .foregroundColor(Pulse.textTertiary)
                    }
                    .accessibilityLabel("Manage training")
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if appState.flareEngineEnabled {
                        Button {
                            showFlareToggle = true
                        } label: {
                            Image(systemName: appState.isFlareDay
                                  ? "exclamationmark.triangle.fill"
                                  : "exclamationmark.triangle")
                                .foregroundColor(appState.isFlareDay
                                    ? Pulse.warning
                                    : .secondary)
                        }
                        .accessibilityLabel(appState.isFlareDay ? Tr.t("Flare day is on") : Tr.t("Toggle flare day"))
                    }
                }
            }
            .alert("Discard this session?", isPresented: $showDiscardConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Discard", role: .destructive) {
                    vm?.discardSession(appState: appState)
                    Haptics.warning()
                }
            } message: {
                Text("All logged sets for this session will be lost.")
            }
            .sheet(isPresented: $showCompleteSheet) {
                if let vm = vm {
                    CompleteSessionSheet(
                        vm: vm,
                        onConfirm: {
                            vm.completeSession(context: modelContext)
                            showCompleteSheet = false
                            Haptics.success()
                            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                                showCelebration = true
                            }
                        },
                        onCancel: { showCompleteSheet = false }
                    )
                }
            }
            .sheet(isPresented: $showReflectionSheet) {
                if let session = vm?.completedSession {
                    ReflectionSheet(session: session)
                }
            }
            .fullScreenCover(isPresented: $showCelebration) {
                if let session = vm?.completedSession {
                    SessionCelebrationView(session: session) {
                        showCelebration = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                            showReflectionSheet = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showLibrary) {
                ExerciseLibraryView()
            }
            .sheet(isPresented: $showPlanSheet) {
                if let vm = vm {
                    NavigationStack {
                        ScrollView {
                            PreSessionContextSection(
                                vm: vm,
                                hasMobilityCheckIn: hasTodaysMobilityCheckIn,
                                coachProfile: coachProfile,
                                onMobilityOpen: { showPlanSheet = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showMobilityCheckIn = true } },
                                onCoachOpen: { showPlanSheet = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showTrainingCoach = true } },
                                onRebuilt: { vm.reloadDays(context: modelContext) }
                            )
                            .padding(16)
                        }
                        .background(Pulse.canvasFallback.ignoresSafeArea())
                        .navigationTitle("Plan & Coach")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showPlanSheet = false } } }
                    }
                    .presentationDetents([.large])
                }
            }
            .sheet(isPresented: $showSessionEditor) {
                if let vm = vm {
                    SessionComposerView(
                        dayCode: vm.selectedDay.code,
                        dayName: vm.selectedDay.name,
                        dayColor: vm.selectedDay.color,
                        onSave: {
                            vm.buildExerciseStates(context: modelContext)
                            vm.loadPreviousSession(context: modelContext)
                            Haptics.success()
                        }
                    )
                }
            }
            .sheet(isPresented: $showDaysManager) {
                SessionDaysManagerView(onSave: {
                    vm?.reloadDays(context: modelContext)
                })
            }
            .sheet(isPresented: $showMobilityCheckIn) {
                MobilityCheckInSheet(onSaved: { hasTodaysMobilityCheckIn = true })
            }
            .sheet(isPresented: $showProgramPicker) {
                ProgramTemplatePickerView(onInstalled: {
                    vm?.reloadDays(context: modelContext)
                })
            }
            .sheet(isPresented: $showTrainingCoach) {
                if let coachProfile {
                    TrainingCoachView(profile: coachProfile, onProgramRebuilt: {
                        vm?.reloadDays(context: modelContext)
                    })
                }
            }
            .sheet(isPresented: $showAddExerciseForToday) {
                LibraryPickerSheet { picked in
                    vm?.addExerciseForToday(picked, context: modelContext)
                }
            }
            .confirmationDialog(
                "Flare day",
                isPresented: $showFlareToggle,
                titleVisibility: .visible
            ) {
                Button(appState.isFlareDay ? Tr.t("Turn off flare day") : Tr.t("Turn on flare day")) {
                    appState.isFlareDay.toggle()
                    vm?.updateFlareDay(appState.isFlareDay)
                    Haptics.medium()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Flare day reduces suggested weights by 25% and marks the session for pattern learning.")
            }
        }
        .onAppear {
            if vm == nil {
                let newVM = TrainViewModel(appState: appState)
                newVM.configure(context: modelContext)
                vm = newVM
            }
            if coachProfile == nil {
                coachProfile = ProfileStore.current(context: modelContext)
            }
            hasTodaysMobilityCheckIn = MobilityStore.todaysCheckIn(context: modelContext) != nil
            let viewModel = vm
            WatchSessionManager.shared.onSetLogged = { [weak viewModel] weightKg, reps in
                viewModel?.logSetFromWatch(weightKg: weightKg, reps: reps)
            }
            WatchSessionManager.shared.onSelectExerciseRequested = { [weak viewModel] id in viewModel?.focusExercise(exerciseId: id) }
            WatchSessionManager.shared.onSkipRestRequested = {
                RestTimerManager.shared.skip()
            }
            WatchSessionManager.shared.onEndSessionRequested = { [weak viewModel] in
                guard let viewModel, viewModel.isSessionActive else { return }
                viewModel.completeSession(context: modelContext)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showCelebration = true
                }
            }
            Task {
                await vm?.loadRecoveryContext(
                    context: modelContext,
                    appState: appState
                )
            }
        }
        .onReceive(timer) { _ in
            sessionDurationTicker += 1
        }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            vm?.reloadDays(context: modelContext)
            Task {
                await vm?.loadRecoveryContext(
                    context: modelContext,
                    appState: appState
                )
            }
        }
    }
}

// MARK: - Day Picker

struct DayPickerBar: View {
    var vm: TrainViewModel
    var modelContext: ModelContext

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(vm.availableDays, id: \.code) { day in
                    let isSelected = vm.selectedDay.code == day.code
                    Button {
                        withAnimation(.spring(response: 0.3)) {
                            vm.switchDay(to: day, context: modelContext)
                        }
                        Haptics.light()
                    } label: {
                        VStack(spacing: 3) {
                            Image(systemName: "figure.strengthtraining.traditional")
                                .font(.headline.bold())
                            Text(verbatim: DayText.name(day.name))
                                .font(.pulse(.micro))
                                .lineLimit(1)
                        }
                        .frame(width: 60, height: 50)
                        .background(isSelected ? day.color : Pulse.surfaceFallback)
                        .foregroundColor(isSelected ? Pulse.onFill : Pulse.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
            }
        }
    }
}

// MARK: - Day Header Card

struct DayHeaderCard: View {
    var vm: TrainViewModel
    var adjustment: RecoveryAdjuster.Adjustment? = nil
    /// Recovery tint: never red for a wellness state (deload shows calm blue).
    private var adjTint: Color { (adjustment?.severity == .deload) ? Pulse.hydration : (adjustment?.severity.color ?? Pulse.positive) }
    var hrvPeriodization: HRVAutoPeriodizerEngine.SessionModification? = nil
    var showQuickSwitch: Bool = false
    var onQuickSwitch: (() -> Void)? = nil
    var isFlareDay: Bool = false
    var flareText: String = ""

    private var focusMode: FocusModeManager { .shared }

    @State private var recoveryExpanded = false

    var estimatedMinutes: Int {
        let totalSets = vm.orderedExercises.reduce(0) { $0 + $1.sets }
        return Int(Double(totalSets) * 2.5)
    }

    private var totalSets: Int {
        vm.orderedExercises.reduce(0) { $0 + $1.sets }
    }

    private var muscleGroups: [String] {
        let groups = vm.orderedExercises.map(\.muscleGroup)
        var seen = Set<String>()
        return groups.filter { seen.insert($0).inserted }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Title + stats row
            HStack(spacing: 14) {
                RoundedRectangle(cornerRadius: 3)
                    .fill(vm.selectedDay.color)
                    .frame(width: 5, height: 44)

                VStack(alignment: .leading, spacing: 3) {
                    Text(vm.selectedDay.name)
                        .font(.title3.bold())
                    Text(vm.selectedDay.focus)
                        .font(.pulse(.caption))
                        .foregroundColor(vm.selectedDay.color)
                }

                Spacer()

                if !vm.orderedExercises.isEmpty {
                    HStack(spacing: 12) {
                        VStack(spacing: 1) {
                            Text("\(vm.orderedExercises.count)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Text("exercises")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        VStack(spacing: 1) {
                            Text("\(totalSets)")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Text("sets")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        VStack(spacing: 1) {
                            Text("~\(estimatedMinutes)m")
                                .font(.subheadline.weight(.bold))
                                .monospacedDigit()
                            Text("est. time")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }
            }

            // Muscle group chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(muscleGroups, id: \.self) { group in
                        Text(group)
                            .font(.pulse(.micro))
                            .foregroundColor(vm.selectedDay.color)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(vm.selectedDay.color.opacity(0.1))
                            .clipShape(Capsule())
                    }

                    if focusMode.isEnabled {
                        HStack(spacing: 4) {
                            Image(systemName: "moon.fill")
                                .font(.pulse(.caption))
                            Text("Focus")
                                .font(.pulse(.micro))
                        }
                        .foregroundColor(Pulse.aiText)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(Pulse.ai.opacity(0.1))
                        .clipShape(Capsule())
                    }
                }
            }

            // Flare day warning — inline
            if isFlareDay && !flareText.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                    Text(flareText)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.warning)
                        .lineLimit(1)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.warning.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            // Recovery adjustment — inline, expandable
            if let adjustment {
                VStack(spacing: 0) {
                    Button {
                        withAnimation(.spring(response: 0.25)) { recoveryExpanded.toggle() }
                        Haptics.light()
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: adjustment.severity.icon)
                                .font(.pulse(.caption))
                                .foregroundColor(adjTint)
                            Text(adjustment.multiplier > 1.0 ? Tr.t("Ready") : adjustment.severity.label)
                                .font(.pulse(.caption))
                            Text(adjustment.signedPercentLabel)
                                .font(.pulse(.caption))
                                .foregroundColor(adjTint)
                            Spacer()
                            Text("\(adjustment.reasons.count) signal\(adjustment.reasons.count == 1 ? "" : "s")")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                            Image(systemName: recoveryExpanded ? "chevron.up" : "chevron.down")
                                .font(.pulse(.micro))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                    .buttonStyle(PulsePress())

                    if recoveryExpanded {
                        VStack(alignment: .leading, spacing: 6) {
                            ForEach(adjustment.reasons) { reason in
                                HStack(spacing: 8) {
                                    Image(systemName: reason.icon)
                                        .font(.pulse(.caption))
                                        .foregroundColor(adjTint)
                                        .frame(width: 16)
                                    Text(reason.text)
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textPrimary)
                                }
                            }
                        }
                        .padding(.top, 8)
                    }
                }
                .padding(10)
                .background(adjTint.opacity(0.06))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(
                    RoundedRectangle(cornerRadius: 10)
                        .stroke(adjTint.opacity(0.2), lineWidth: 1)
                )

                // ANS zone badge — HRV-guided periodization status
                // (Plews et al. 2024, Flatt & Howells 2019)
                if let hrv = hrvPeriodization, hrv.isAdjusted {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            Image(systemName: ansZoneIcon(hrv.zone))
                                .font(.pulse(.caption))
                                .foregroundColor(ansZoneColor(hrv.zone))
                            Text("ANS: \(ansZoneLabel(hrv.zone))")
                                .font(.pulse(.caption))
                                .foregroundColor(ansZoneColor(hrv.zone))
                            Spacer()
                            Text("\(hrv.dataPoints)d data")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                        Text(hrv.explanation)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)

                        if hrv.swapExplosiveForTempo {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.triangle.2.circlepath")
                                    .font(.pulse(.caption))
                                Text("Explosive movements → controlled tempo")
                                    .font(.pulse(.caption))
                            }
                            .foregroundColor(Pulse.warning)
                        }

                        if hrv.intensityPushAvailable {
                            HStack(spacing: 5) {
                                Image(systemName: "arrow.up.circle.fill")
                                    .font(.pulse(.caption))
                                Text("Intensity push unlocked — go heavier if you want")
                                    .font(.pulse(.caption))
                            }
                            .foregroundColor(Pulse.positive)
                        }
                    }
                    .padding(10)
                    .background(ansZoneColor(hrv.zone).opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(
                        RoundedRectangle(cornerRadius: 10)
                            .stroke(ansZoneColor(hrv.zone).opacity(0.2), lineWidth: 1)
                    )
                }

                // Quick session switch — compact inline
                if showQuickSwitch, let onQuickSwitch {
                    Button(action: onQuickSwitch) {
                        HStack(spacing: 8) {
                            Image(systemName: "bolt.fill")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.ai)
                            Text("Switch to 20-min compounds-only session")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.aiText)
                            Spacer()
                            Text("Switch")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.onFill)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(Pulse.ai)
                                .clipShape(Capsule())
                        }
                    }
                    .buttonStyle(PulsePress())
                    .padding(10)
                    .background(Pulse.ai.opacity(0.06))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .payaCard(padding: 14)
    }

    // ANS zone display helpers
    private func ansZoneColor(_ zone: HRVAutoPeriodizerEngine.ANSZone) -> Color {
        switch zone {
        case .suppressed:  return Pulse.warning
        case .normal:      return Pulse.positive
        case .potentiated: return Pulse.ai
        }
    }

    private func ansZoneIcon(_ zone: HRVAutoPeriodizerEngine.ANSZone) -> String {
        switch zone {
        case .suppressed:  return "waveform.path.ecg"
        case .normal:      return "heart.fill"
        case .potentiated: return "bolt.heart.fill"
        }
    }

    private func ansZoneLabel(_ zone: HRVAutoPeriodizerEngine.ANSZone) -> String {
        switch zone {
        case .suppressed:  return Tr.t("Below your usual")
        case .normal:      return "Normal"
        case .potentiated: return "Potentiated"
        }
    }
}

// MARK: - Session Live Header (during active session)

struct SessionLiveHeader: View {
    @Environment(AppState.self) private var appState
    var vm: TrainViewModel
    var ticker: Int

    private var totalSets: Int {
        vm.orderedExercises.reduce(0) { $0 + $1.sets }
    }

    private var progress: Double {
        guard totalSets > 0 else { return 0 }
        return Double(vm.totalCompletedSets) / Double(totalSets)
    }

    private var totalVolumeKg: Double {
        vm.orderedExercises.reduce(0.0) { total, ex in
            guard let state = vm.exerciseStates[ex.id] else { return total }
            let mult = ex.volumeWeightMultiplier
            return total + state.sets.filter { $0.isCompleted }.reduce(0.0) { $0 + $1.weightKg * mult * Double($1.reps) }
        }
    }

    private var totalVolume: Double {
        appState.profile.prefersLbs ? totalVolumeKg * 2.20462 : totalVolumeKg
    }

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                // Duration + pause
                HStack(spacing: 8) {
                    if vm.isSessionPaused {
                        Image(systemName: "pause.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.nutrition)
                    } else {
                        Circle()
                            .fill(Pulse.positive)
                            .frame(width: 8, height: 8)
                            .modifier(PulseModifier())
                    }
                    let _ = ticker
                    Text(vm.sessionDurationFormatted)
                        .font(.pulse(size: 24, weight: .bold).monospacedDigit())
                        .foregroundColor(vm.isSessionPaused ? Pulse.textSecondary : Pulse.textPrimary)

                    Button {
                        if vm.isSessionPaused {
                            vm.resumeSession()
                        } else {
                            vm.pauseSession()
                        }
                    } label: {
                        Image(systemName: vm.isSessionPaused ? "play.fill" : "pause.fill")
                            .font(.pulse(.caption))
                            .foregroundColor(vm.isSessionPaused ? Pulse.positive : Pulse.textSecondary)
                            .frame(width: 44, height: 44)
                            .background(
                                (vm.isSessionPaused ? Pulse.positive : Color.secondary)
                                    .opacity(0.12)
                            )
                            .clipShape(Circle())
                    }
                }

                Spacer()

                // Stats row
                HStack(spacing: 16) {
                    SessionLiveStat(
                        icon: "checkmark.circle.fill",
                        value: "\(vm.totalCompletedSets)/\(totalSets)",
                        label: "sets",
                        color: Pulse.positive
                    )
                    VStack(alignment: .leading, spacing: 0) {
                        HStack(spacing: 4) {
                            Image(systemName: "scalemass.fill")
                                .font(.pulse(.caption))
                                .foregroundColor(vm.selectedDayColor)
                            Text(String(format: "%.0f", totalVolume))
                                .font(.pulse(size: 14, weight: .bold).monospacedDigit())
                        }
                        if vm.previousSessionVolume > 0 {
                            let prevDisplay = appState.profile.prefersLbs ? vm.previousSessionVolume * 2.20462 : vm.previousSessionVolume
                            let delta = totalVolume - prevDisplay
                            let pct = (delta / prevDisplay) * 100
                            Text(delta >= 0
                                 ? String(format: "+%.0f%%", pct)
                                 : String(format: "%.0f%%", pct))
                                .font(.pulse(.micro))
                                .foregroundColor(delta >= 0 ? Pulse.positive : Pulse.textSecondary)
                        } else {
                            Text(appState.profile.prefersLbs ? "lbs" : "kg")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                        }
                    }
                }

                LiveHRPill()
            }

            // ETA + progress bar
            HStack {
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        RoundedRectangle(cornerRadius: 3)
                            .fill(vm.selectedDay.color.opacity(0.12))
                        RoundedRectangle(cornerRadius: 3)
                            .fill(
                                LinearGradient(
                                    colors: [vm.selectedDay.color, Pulse.positive],
                                    startPoint: .leading, endPoint: .trailing
                                )
                            )
                            .frame(width: geo.size.width * progress)
                            .animation(.spring(response: 0.4), value: progress)
                    }
                }
                .frame(height: 6)

                if let eta = vm.estimatedTimeRemaining {
                    let _ = ticker
                    Text(eta)
                        .font(.pulse(.micro))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize()
                }
            }
        }
        .padding(14)
        .background(vm.selectedDay.color.opacity(0.05))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(vm.selectedDay.color.opacity(0.15), lineWidth: 1)
        )
    }
}

private struct SessionLiveStat: View {
    let icon: String
    let value: String
    let label: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(color)
            VStack(alignment: .leading, spacing: 0) {
                Text(value)
                    .font(.pulse(size: 14, weight: .bold).monospacedDigit())
                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
    }
}

// MARK: - Sticky Bottom Action Bar

struct BottomActionBar: View {
    var vm: TrainViewModel
    var onStart: () -> Void
    var onStartSimple: () -> Void
    var onDiscard: () -> Void
    var onComplete: () -> Void

    var totalSets: Int {
        vm.orderedExercises.reduce(0) { $0 + $1.sets }
    }

    var progress: Double {
        guard totalSets > 0 else { return 0 }
        return Double(vm.totalCompletedSets) / Double(totalSets)
    }

    private var totalVolume: Double {
        vm.orderedExercises.reduce(0.0) { total, ex in
            guard let state = vm.exerciseStates[ex.id] else { return total }
            let mult = ex.volumeWeightMultiplier
            return total + state.sets.filter { $0.isCompleted }.reduce(0.0) { $0 + $1.weightKg * mult * Double($1.reps) }
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            if vm.isSessionActive {
                GeometryReader { geo in
                    Rectangle()
                        .fill(
                            LinearGradient(
                                colors: [vm.selectedDay.color, Pulse.positive],
                                startPoint: .leading, endPoint: .trailing
                            )
                        )
                        .frame(width: geo.size.width * progress)
                        .animation(.spring(response: 0.4), value: progress)
                }
                .frame(height: 3)
                .background(Pulse.positive.opacity(0.1))
            }

            HStack(spacing: 12) {
                if vm.isSessionActive {

                    HStack(spacing: 6) {
                        Circle()
                            .fill(Pulse.positive)
                            .frame(width: 7, height: 7)
                            .modifier(PulseModifier())
                        Text("\(vm.totalCompletedSets)/\(totalSets) sets")
                            .font(.pulse(size: 13, weight: .semibold))
                            .monospacedDigit()
                            .foregroundColor(Pulse.textTertiary)
                        if vm.isSimpleMode {
                            Text("· Simple")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.aiText)
                        }
                    }

                    Spacer()

                    Button(action: onDiscard) {
                        Image(systemName: "xmark")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(.red)
                            .frame(width: 44, height: 44)
                            .background(Color.red.opacity(0.08))
                            .clipShape(Circle())
                    }

                    Button(action: onComplete) {
                        HStack(spacing: 6) {
                            Image(systemName: vm.allExercisesComplete ? "checkmark.circle.fill" : "flag.checkered")
                                .font(.pulse(size: 13))
                            Text(vm.allExercisesComplete ? "Complete" : "Finish")
                        }
                        .font(.subheadline.weight(.bold))
                        .foregroundColor(Pulse.onFill)
                        .padding(.horizontal, 20)
                        .frame(height: 44)
                        .background(Pulse.positive)
                        .clipShape(Capsule())
                        .shadow(
                            color: vm.allExercisesComplete ? Pulse.positive.opacity(0.5) : .clear,
                            radius: vm.allExercisesComplete ? 8 : 0,
                            y: 2
                        )
                    }

                } else {

                    VStack(spacing: 8) {
                        Button(action: onStart) {
                            HStack(spacing: 8) {
                                Image(systemName: "play.fill")
                                Text("Start \(vm.selectedDay.name)")
                                    .font(.headline.weight(.bold))
                            }
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity)
                            .frame(height: 50)
                            .background(vm.selectedDay.color)
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                            .shadow(color: vm.selectedDay.color.opacity(0.35), radius: 8, y: 3)
                        }

                        Button(action: onStartSimple) {
                            HStack(spacing: 6) {
                                Image(systemName: "bolt.fill")
                                    .font(.pulse(.caption))
                                Text("Simple mode — just check off exercises")
                                    .font(.pulse(.caption))
                            }
                            .foregroundColor(Pulse.aiText)
                            .frame(maxWidth: .infinity)
                            .frame(height: 44)
                            .background(Pulse.ai.opacity(0.08))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 10)
            .padding(.bottom, 6)
        }
        .background(.ultraThinMaterial)
    }
}

struct PulseModifier: ViewModifier {
    @State private var isPulsing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    func body(content: Content) -> some View {
        content
            .scaleEffect(isPulsing && !reduceMotion ? 1.3 : 1.0)
            .opacity(isPulsing && !reduceMotion ? 0.7 : 1.0)
            .animation(reduceMotion ? nil : Animation.easeInOut(duration: 1.0).repeatForever(autoreverses: true), value: isPulsing)
            .onAppear { if !reduceMotion { isPulsing = true } }
    }
}

// MARK: - Empty Day Card

struct EmptyDayCard: View {
    let dayName: String
    let dayColor: Color
    let onCompose: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.stack.3d.up.slash")
                .font(.pulse(size: 40))
                .foregroundColor(Pulse.textTertiary)
            Text("\(dayName) has no exercises yet")
                .font(.headline)
            Text("Add exercises from the library to build this day.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            Button(action: onCompose) {
                HStack {
                    Image(systemName: "plus.circle.fill")
                    Text("Build this day")
                        .font(.subheadline.weight(.semibold))
                }
                .foregroundColor(Pulse.onFill)
                .padding(.horizontal, 24)
                .padding(.vertical, 12)
                .background(dayColor)
                .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 30)
        .payaCard(padding: 16)
    }
}

// MARK: - Complete Session Sheet

struct CompleteSessionSheet: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext
    var vm: TrainViewModel
    var onConfirm: () -> Void
    var onCancel: () -> Void

    var hr: LiveHRManager = .shared

    /// HealthKit-backed series (the watch records continuously; the phone timer stops when
    /// locked), falling back to the in-app buffer. Re-resolved in `.task` below.
    private var hrSeries: HRSeriesBuilder.Series { vm.currentHRSeries }

    var strainReport: SessionStrainCalculator.StrainReport {
        let series = hrSeries
        return SessionStrainCalculator.computeStrain(
            hrSamples: series.samples,
            intervalSeconds: series.intervalSeconds,
            maxHR: hr.maxHR,
            restingHR: vm.recoveryContext.restingHR ?? 60
        )
    }
    var hasHRData: Bool { !hrSeries.isEmpty }

    /// Minutes into the session at which each working set was logged (for the HR timeline markers).
    /// Assumes HR sampling began with the session; sets restored after an app restart have no timestamp.
    private var setMarkerMinutes: [Double] {
        // Relative to the first heart-rate reading so markers line up with the chart's x-axis.
        guard let start = hrSeries.isEmpty ? vm.sessionStartTime : hrSeries.start else { return [] }
        return vm.exerciseStates.values
            .flatMap(\.sets)
            .compactMap { $0.isCompleted && !$0.isWarmup ? $0.completedAt : nil }
            .map { $0.timeIntervalSince(start) / 60.0 }
            .filter { $0 >= 0 }
            .sorted()
    }

    private var prCount: Int {
        vm.orderedExercises.reduce(0) { count, ex in
            guard let state = vm.exerciseStates[ex.id],
                  ex.measurement.showsWeightField,
                  let prev = vm.previousSessionData[ex.id] else { return count }
            let prevE1RM = prev.weightKg * (1 + Double(prev.reps) / 30.0)
            return count + state.sets.filter { s in
                guard s.isCompleted, s.weightKg > 0 else { return false }
                let e1rm = s.weightKg * (1 + Double(s.reps) / 30.0)
                return e1rm > prevE1RM
            }.count
        }
    }

    private var volumeDelta: Double? {
        guard vm.previousSessionVolume > 0 else { return nil }
        return ((vm.totalSessionVolume - vm.previousSessionVolume) / vm.previousSessionVolume) * 100
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()

                ScrollView {
                    VStack(spacing: 20) {

                        // Hero celebration
                        PulseSuccessCheck(
                            size: 100,
                            color: Pulse.positive,
                            showBurst: prCount > 0
                        )
                        .padding(.top, 20)

                        VStack(spacing: 4) {
                            Text("Session Complete")
                                .font(.pulse(size: 24, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                            Text(Tr.t(vm.selectedDay.name))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(vm.selectedDay.color)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }

                        // Plain-language verdict first; the raw numbers follow below.
                        SessionVerdictCard(vm: vm, strain: hasHRData ? strainReport : nil)
                            .padding(.horizontal, 16)

                        // Stats row
                        HStack(spacing: 10) {
                            SummaryStatPill(
                                icon: "timer",
                                value: vm.sessionDurationFormatted,
                                label: Tr.t("Duration"),
                                color: Pulse.hydration
                            )
                            SummaryStatPill(
                                icon: "checkmark.circle.fill",
                                value: "\(vm.totalCompletedSets)",
                                label: Tr.t("Sets done"),
                                color: Pulse.positive
                            )
                            SummaryStatPill(
                                icon: "scalemass.fill",
                                value: String(format: "%.0f", appState.profile.prefersLbs ? vm.totalSessionVolume * 2.20462 : vm.totalSessionVolume),
                                label: Tr.f("%@ volume", Tr.t(appState.profile.prefersLbs ? "lbs" : "kg")),
                                color: vm.selectedDay.color
                            )
                        }
                        .padding(.horizontal, 16)

                        // PR + volume delta badges
                        if prCount > 0 || volumeDelta != nil {
                            HStack(spacing: 12) {
                                if prCount > 0 {
                                    PulsePRBadge(count: prCount)
                                }
                                if let delta = volumeDelta {
                                    PulseVolumeDelta(delta: delta)
                                    CardInfoButton(
                                        title: SessionVerdictEngine.explanation(for: .volume).title,
                                        explanation: SessionVerdictEngine.explanation(for: .volume).body
                                    )
                                }
                            }
                        }

                        if hasHRData {
                            SessionStrainCard(report: strainReport)
                                .padding(.horizontal, 16)

                            HRTimelineChart(
                                samples: hrSeries.samples,
                                intervalSeconds: hrSeries.intervalSeconds,
                                maxHR: hr.maxHR,
                                setMarkers: setMarkerMinutes,
                                coverage: hrSeries.coverage
                            )
                            .padding(.horizontal, 16)
                        }

                        // Per-exercise summary
                        ExerciseSummaryList(vm: vm)
                            .padding(.horizontal, 16)

                        VStack(spacing: 10) {
                            Button(action: onConfirm) {
                                Text("Complete & Save")
                                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                                    .foregroundColor(Pulse.onFill)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 16)
                                    .background(Pulse.positive)
                                    .clipShape(RoundedRectangle(cornerRadius: 14))
                            }
                            .buttonStyle(PulsePrimaryPress())

                            Button(action: onCancel) {
                                Text("Not yet — keep training")
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Pulse.textTertiary)
                                    .frame(maxWidth: .infinity)
                                    .padding(.vertical, 12)
                            }
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 12)

                        Spacer().frame(height: 30)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
        }
        .task { await vm.refreshResolvedHR() }
        .presentationDetents([.large])
        .presentationBackground(Pulse.canvasFallback)
        .preferredColorScheme(.dark)
    }
}

struct SummaryStatPill: View {
    var icon: String
    var value: String
    var label: String
    var color: Color

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(size: 18))
                .foregroundColor(color)
            Text(value)
                .font(.pulse(size: 17, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .contentTransition(.numericText())
            Text(Tr.t(label))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12)
        .background(
            RoundedRectangle(cornerRadius: Pulse.Radius.md)
                .fill(Pulse.surfaceFallback)
                .overlay(
                    RoundedRectangle(cornerRadius: Pulse.Radius.md)
                        .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
                )
        )
    }
}

// MARK: - Exercise Summary (Completion Sheet)

struct ExerciseSummaryList: View {

    @Environment(AppState.self) private var appState
    var vm: TrainViewModel

    private var useLbs: Bool { appState.profile.prefersLbs }

    private var performedOrder: [ExerciseDefinition] {
        let ordered = vm.orderedExercises
        return ordered.enumerated().sorted { a, b in
            let ta = vm.exerciseStates[a.element.id]?.firstCompletedAt ?? .distantFuture
            let tb = vm.exerciseStates[b.element.id]?.firstCompletedAt ?? .distantFuture
            return ta == tb ? a.offset < b.offset : ta < tb
        }.map(\.element)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("EXERCISE BREAKDOWN")
                .font(.pulse(.micro))
                .foregroundColor(Pulse.textTertiary)
                .tracking(1.2)

            // Listed in the order performed (first completed set), not program order.
            ForEach(performedOrder, id: \.id) { exercise in
                if let state = vm.exerciseStates[exercise.id] {
                    let completedSets = state.sets.filter(\.isCompleted).sorted { $0.setNumber < $1.setNumber }
                    if !completedSets.isEmpty {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(exercise.name)
                                    .font(.pulse(.caption))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                                HStack(spacing: 6) {
                                    Text("\(completedSets.count) sets")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)

                                    let vol = completedSets.reduce(0.0) { $0 + $1.weightKg * Double($1.reps) }
                                    if vol > 0 {
                                        let displayVol = useLbs ? vol * 2.20462 : vol
                                        Text(String(format: "%.0f %@", displayVol, useLbs ? "lbs" : "kg"))
                                            .font(.pulse(.micro))
                                            .foregroundColor(vm.selectedDayColor)
                                    }

                                    let rpes = completedSets.filter { $0.rpe > 0 }.map(\.rpe)
                                    if !rpes.isEmpty {
                                        let avgRPE = Double(rpes.reduce(0, +)) / Double(rpes.count)
                                        Text(String(format: "RPE %.1f", avgRPE))
                                            .font(.pulse(.micro))
                                            .foregroundColor(avgRPE >= 7 ? Pulse.warning : Pulse.positive)
                                    }

                                    let drops = completedSets.filter { $0.setType == .dropSet }.count
                                    if drops > 0 {
                                        Text("\(drops) drop")
                                            .font(.pulse(.micro))
                                            .foregroundColor(Pulse.energyText)
                                    }

                                    let amraps = completedSets.filter { $0.setType == .amrap }.count
                                    if amraps > 0 {
                                        Text("\(amraps) AMRAP")
                                            .font(.pulse(.micro))
                                            .foregroundColor(Pulse.aiText)
                                    }
                                }
                            }
                            Spacer(minLength: 0)
                            Image(systemName: "checkmark.circle.fill")
                                .font(.pulse(size: 14))
                                .foregroundColor(Pulse.positive)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }
}

// MARK: - Flare Notice

struct FlareNotice: View {
    var text: String

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "flame.fill")
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.energyText)
            Text(text)
                .font(.pulse(size: 13, weight: .regular))
                .foregroundColor(Pulse.textPrimary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(Pulse.energy.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

struct PreSessionContextSection: View {
    var vm: TrainViewModel
    var hasMobilityCheckIn: Bool
    var coachProfile: PersonProfile?
    var onMobilityOpen: () -> Void
    var onCoachOpen: () -> Void
    var onRebuilt: () -> Void

    @State private var expanded = true

    private var contextCount: Int {
        var count = 0
        if !hasMobilityCheckIn { count += 1 }
        if coachProfile != nil { count += 1 }
        count += 1 // warmup
        count += 1 // effort budget
        return count
    }

    var body: some View {
        VStack(spacing: 10) {
            Button {
                withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "checklist")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Text("Prep & warmup")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Text("·")
                        .foregroundColor(Pulse.textTertiary)
                    Text("\(contextCount) items")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Spacer()
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.pulse(.micro))
                        .foregroundColor(Pulse.textTertiary)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Pulse.surfaceFallback)
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Color.white.opacity(0.06), lineWidth: 0.5)
                )
            }
            .buttonStyle(PulsePress())

            if expanded {
                if !hasMobilityCheckIn {
                    MobilityCheckInBanner(onOpen: onMobilityOpen)
                }

                if let coachProfile {
                    TrainingCoachCard(profile: coachProfile, onOpen: onCoachOpen)
                    TrainingBlockCard(profile: coachProfile, onRebuilt: onRebuilt)
                }

                EffortBudgetBar(vm: vm)

                WarmupCard(
                    routine: DynamicWarmup.routine(
                        dayName: vm.selectedDay.name,
                        exercises: vm.orderedExercises
                    ),
                    sessionColor: vm.selectedDay.color
                )

                // Percentage-based ramp-up sets for today's working weights
                SmartWarmUpCard(
                    exercises: vm.orderedExercises,
                    previousData: vm.previousSessionData
                )
            }
        }
    }
}


// MARK: - Hevy-style slim rows

/// One tidy line per exercise before a session starts: number, name, sets × reps and muscle.
/// Tapping opens the full card (weights, notes, form guide) — nothing is removed.
struct SlimExerciseRow: View {
    let number: Int
    let exercise: ExerciseDefinition
    let color: Color
    let onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text("\(number)")
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(color)
                    .frame(width: 30, height: 30)
                    .background(color.opacity(0.15))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: exercise.name)
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(.white)
                        .lineLimit(1)
                    Text(verbatim: "\(exercise.sets) × \(exercise.repRange.display) · \(exercise.muscleGroup)")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1)
                }
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 60)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(exercise.name)
    }
}

/// The single labelled entry to coach, block plan, mobility check-in, warm-ups and effort budget.
struct PlanAndCoachRow: View {
    let needsMobility: Bool
    let onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 10) {
                Image(systemName: "checklist")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.hydration)
                Text("Plan & Coach").font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                Spacer()
                if needsMobility {
                    Circle().fill(Pulse.warning).frame(width: 8, height: 8)
                }
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }
}
