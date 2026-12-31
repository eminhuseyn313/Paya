import SwiftUI
import SwiftData
import Combine

// MARK: - Pulse Train View
//
// Design personality: ACTIVE · ENERGETIC · IMMERSIVE
//
// This is the war room. When you're here, you're either preparing to train
// or mid-session. Every element serves the training moment.
//
// Pre-session: Hero day card with session preview, exercise list with visual numbering
// Active session: Full immersion — timer dominates, exercises become the world
//
// Benchmark: Nike Training Club (immersive workout), WHOOP (strain tracking),
// Strava (live activity), Peloton (session progress)
//
// Key differences from old TrainView:
// 1. Dark atmospheric canvas (Pulse system)
// 2. Hero day card replaces separated day picker + header
// 3. Exercise cards get glow accents matching day color
// 4. Active session uses full-width immersive header with ambient energy
// 5. Bottom bar gets Pulse styling
// 6. Pre-session context collapses into ambient info, not card dump

enum TrainSection: String, CaseIterable, Identifiable {
    case workout = "Workout"
    case program = "Program"
    case history = "History"
    var id: String { rawValue }
}

struct PulseTrainView: View {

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
    @State private var showProgramImport = false   // Noop D18
    @State private var showTrainingCoach = false
    @State private var coachProfile: PersonProfile? = nil
    @State private var showAddExerciseForToday = false
    /// Dec 30: "Add exercise" tapped in the exercise list; the picker opens after that list has closed.
    @State private var addAfterListCloses = false
    @State private var showEmptyWorkoutPicker = false   // Dec 30: "Boş məşq başla"
    @State private var showWarmupSheet = false          // Dec 30: one Qızınma sheet
    @State private var showFocusSettings = false        // Dec 30: app lock (B Fitness Focus, A Screen Time)
    @AppStorage("paya_fitness_focus_set") private var fitnessFocusSet = false
    private var focusSetUp: Bool { fitnessFocusSet || FocusModeManager.shared.isEnabled }
    @AppStorage("paya_live_music_bar") private var showMusicBar = false
    @State private var showMobilityCheckIn = false
    @State private var hasTodaysMobilityCheckIn = false
    @State private var hasAppeared = false
    @State private var showRetroactiveLog = false
    @State private var showTools = false
    @State private var showProgramCheckup = false
    @State private var showRoadmap = false
    @State private var showJourney = false
    @State private var section: TrainSection = .workout
    @State private var showPlanSheet = false
    @State private var expandedExerciseIds: Set<String> = []
    @State private var showAllExercises = false
    @State private var detailExerciseId: String? = nil
    @State private var showExercisesSheet = false
    @State private var showTidyDays = false
    @State private var showTidyToast = false
    @State private var hiddenExerciseIds: Set<String> = []
    /// Light/Full choice for today. nil = follow today's call (Light on easy and rest days).
    @State private var lightChoice: Bool? = nil
    /// Məşq C: Niyə sheet, full muscle view, ETA chip shows the clock.
    @State private var showTrainWhy = false
    @State private var showTrainMuscles = false
    @State private var showBodyLive = false   // Dec 30: Bədənim full screen
    @State private var showAdviceSheet = false   // Dec 31: recovery advice sheet (pick 1B)
    @State private var showFinishClock = false
    @State private var showVariantSheet = false   // Dec 30 · 2B
    @State private var showNotesSheet = false     // Dec 30 · 1A: Set hədəfi tile → Qeydlər
    /// Exercises left out of a running session by the Light/Full cap (fixed when the session starts).
    @State private var sessionExcluded: Set<String> = []

    private static let fullCap = 8
    private static let lightCap = 5
    private var isLight: Bool {
        lightChoice ?? (appState.todayState.call == .easy || appState.todayState.call == .rest)
    }
    private var exerciseCap: Int { isLight ? Self.lightCap : Self.fullCap }
    @State private var dockHeight: CGFloat = 0


    // MARK: - Live helpers

    private var liveActive: Bool { vm?.isSessionActive == true }

    /// Exercises still part of today. "Remove from today" (exercises sheet) hides an
    /// unstarted exercise here without touching the view model's program data.
    private func visibleExercises(_ vm: TrainViewModel) -> [ExerciseDefinition] {
        vm.isSessionActive
            ? vm.orderedExercises.filter { !hiddenExerciseIds.contains($0.id) && !sessionExcluded.contains($0.id) }
            : Array(vm.orderedExercises.prefix(exerciseCap))
    }

    private func activeExerciseId(_ vm: TrainViewModel, _ visible: [ExerciseDefinition]) -> String? {
        if let f = vm.focusedExerciseId, visible.contains(where: { $0.id == f }) { return f }
        return visible.first(where: { vm.exerciseStates[$0.id]?.allSetsCompleted != true })?.id ?? visible.first?.id
    }

    private func allVisibleDone(_ vm: TrainViewModel, _ visible: [ExerciseDefinition]) -> Bool {
        !visible.isEmpty && visible.allSatisfy { vm.exerciseStates[$0.id]?.allSetsCompleted == true }
    }

    private func finishTapped(_ vm: TrainViewModel) {
        let visible = visibleExercises(vm)
        // Everything is logged: finish in one tap instead of asking "are you sure?" first.
        // The confirmation sheet stays for sessions that still have unfinished sets.
        if allVisibleDone(vm, visible) {
            // QA Dec 31: celebrate only a workout that was really saved (0 sets = discarded, nothing saved).
            if vm.completeSession(context: modelContext) {
                Haptics.success()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showCelebration = true }
            }
        } else {
            showCompleteSheet = true
        }
    }

    private func removeFromToday(_ vm: TrainViewModel, _ ex: ExerciseDefinition) {
        // Real removal (today's list + saved program; refuses if a set is logged). The view-level
        // hide stays as a fallback so the row always disappears.
        vm.removeExerciseForToday(ex.id, context: modelContext)
        hiddenExerciseIds.insert(ex.id)
        if vm.focusedExerciseId == ex.id {
            let visible = visibleExercises(vm)
            if let next = visible.first(where: { vm.exerciseStates[$0.id]?.allSetsCompleted != true }) {
                vm.focusExercise(exerciseId: next.id)
            }
        }
    }

    /// Bring the current set to ~35% from the top of the area ABOVE the dock (the dock is a
    /// safeAreaInset of the scroll view, so "centre" is already dock-aware; 0.35 keeps the
    /// set clear of it while leaving the previous line visible).
    private func scrollToCurrentSet(_ proxy: ScrollViewProxy, _ vm: TrainViewModel, delay: Double) {
        guard vm.isSessionActive else { return }
        let visible = visibleExercises(vm)
        guard let id = activeExerciseId(vm, visible),
              let st = vm.exerciseStates[id],
              let next = st.sets.firstIndex(where: { !$0.isCompleted }) else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            withAnimation(.easeInOut(duration: 0.3)) {
                proxy.scrollTo("set_\(id)_\(next)", anchor: UnitPoint(x: 0.5, y: 0.35))
            }
        }
    }

    /// Split out of `body` (Dec 25): the whole tab took 15 s to type-check in one piece.
    @ViewBuilder
    private func trainScrollContent(vm: TrainViewModel, visible: [ExerciseDefinition], activeId: String?,
                                    scrollProxy: ScrollViewProxy, showDock: Bool) -> some View {
        VStack(spacing: 0) {   // Dec 30 spacing rule: gap only below views that show
                                        Group {

            // ━━━ Session Comparison ━━━
            // Mid-workout it only shows once you have BEATEN last time
            // (never a negative number).
            if vm.isSessionActive,
               vm.previousSessionVolume > 0,
               vm.totalSessionVolume > vm.previousSessionVolume,
               vm.exerciseStates.values.contains(where: { $0.allSetsCompleted }) {
                VolumeVsLastRow(vm: vm)
            }

            // Backlog W8 A: Apple Music mini player while training.
            // Dec 30 (Emin: "Apple Music should be complementary ... not mandatory and always there"):
            // shown only when switched on in the workout's ••• menu; the choice is remembered.
            if vm.isSessionActive && showMusicBar { WorkoutMusicBar() }

            if !vm.isSessionActive {
                Picker("Workout section", selection: $section) {
                    ForEach(TrainSection.allCases) { Text(Tr.t($0.rawValue)).tag($0) }
                }
                .pickerStyle(.segmented)
                .padding(.top, 6)
                .padding(.bottom, 2)
            }

            if section == .history && !vm.isSessionActive {
                // Məşq C · Tarixçə: gym workouts first, walks marked, Təkrarla.
                TrainHistoryPaneC(
                    canRepeat: { code in vm.availableDays.contains { $0.code == code } },
                    onRepeat: { code in
                        guard let day = vm.availableDays.first(where: { $0.code == code }) else { return }
                        withAnimation(Pulse.Motion.standard) {
                            vm.switchDay(to: day, context: modelContext)
                            section = .workout
                        }
                        Haptics.light()
                    },
                    onLogPast: { showRetroactiveLog = true }
                )
            } else if section == .program && !vm.isSessionActive {
                programSection(vm: vm)
            } else {

            // ━━━ Pre-Session: Day Hero ━━━
            if !vm.isSessionActive {
                // Week at a glance
                TrainWeekStrip(days: vm.availableDays, selected: vm.selectedDay, onSelect: { day in
                    withAnimation(Pulse.Motion.standard) {
                        vm.switchDay(to: day, context: modelContext)
                    }
                    Haptics.light()
                })

                // Only days that have no weekday (so the week strip can't show them)
                pulseDayPicker(vm: vm)

                // Hero day card
                pulseDayHero(vm: vm)
                // Dec 30 (Emin 2B): "Boş məşq başla" is now "+ Boş" beside Başla in the bottom bar (LiveDock).
                // With no moves planned there is no bar, so the old button stays here for that case.
                if vm.orderedExercises.isEmpty { TrainEmptyWorkoutButton { showEmptyWorkoutPicker = true } }

            } else if appState.flareEngineEnabled && appState.isFlareDay {
                FlareNotice(text: appState.flareWarningText)
            }

            // ━━━ Add Exercise (during session) ━━━
            if vm.isSessionActive {
                Button { showAddExerciseForToday = true } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "plus.circle.fill")
                            .font(.pulse(size: 16))
                        Text("Add exercise")
                            .font(.pulse(size: 14, weight: .semibold))
                    }
                    .foregroundColor(Pulse.energyText)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .background(Pulse.energy.opacity(0.08))
                    .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.md))
                    .overlay(
                        RoundedRectangle(cornerRadius: Pulse.Radius.md)
                            .stroke(Pulse.energy.opacity(0.2), lineWidth: 0.5)
                    )
                }
            }

            // ━━━ Exercise Overview ━━━
            if vm.orderedExercises.isEmpty {
                pulseEmptyDay(vm: vm)
            } else {
                exerciseOverview(vm: vm, visible: visible, activeId: activeId, scrollProxy: scrollProxy)
                if !vm.isSessionActive { trainBelowList(vm: vm) }
            }
            if !vm.isSessionActive { mesqLowerSection(vm: vm) }


            }   // end workout section

            // Small breathing room only: the dock is a real safe-area inset now.
            Color.clear.frame(height: showDock ? 16 : 96)
                                                }
                                        .homeSlot()
                                    }
        .padding(.horizontal, 16)
        .padding(.top, 8)
    }

    /// Split out of `body` (Dec 25) to keep type-checking fast.
    @ToolbarContentBuilder
    private var trainToolbar: some ToolbarContent {
        // ── Idle: plain title
        if !liveActive {
            ToolbarItem(placement: .principal) {
                Text("Train")
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)
            }
        }
        // ── Live: slim bar = elapsed + pause | n/N + heart rate | quiet Finish
        if liveActive, let vm {
            ToolbarItem(placement: .principal) {
                let list = visibleExercises(vm)
                let doneCount = list.filter { vm.exerciseStates[$0.id]?.allSetsCompleted ?? false }.count
                // Dec 27 (Emin: "sessiya başlayanda vaxtı görmürəm"): the workout time sat in the leading corner,
                // which iOS 26 squeezes out next to the other buttons. It is now the centre line, big.
                VStack(spacing: 0) {
                    LiveElapsedLabel(vm: vm)
                    Text(verbatim: Tr.f("%lld / %lld exercises done", doneCount, list.count) + " · " + Tr.f("%lld sets done", vm.totalCompletedSets))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .accessibilityElement(children: .combine)
            }
            ToolbarItem(placement: .topBarLeading) {
                HStack(spacing: 6) {
                    Button {
                        vm.isSessionPaused ? vm.resumeSession() : vm.pauseSession()
                        Haptics.light()
                    } label: {
                        Image(systemName: vm.isSessionPaused ? "play.fill" : "pause.fill")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(vm.isSessionPaused ? Pulse.positive : Pulse.textSecondary)
                            .frame(width: 44, height: 44)
                            .background((vm.isSessionPaused ? Pulse.positive : Pulse.ink).opacity(0.12))
                            .clipShape(Circle())
                    }
                    .accessibilityLabel(vm.isSessionPaused ? "Resume" : "Pause")
                }
            }
            if !allVisibleDone(vm, visibleExercises(vm)) {
                ToolbarItem(placement: .topBarTrailing) {
                    // Quiet by design: the dock's primary is the next set, not "stop".
                    Button { finishTapped(vm) } label: {
                        Text("Finish")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary)
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    .accessibilityLabel("Finish workout")
                }
            }
        }
        ToolbarItem(placement: .topBarTrailing) {
            if liveActive {
                // During a workout: only things that belong to THIS workout.
                Menu {
                    // Dec 30: always reachable from the top bar, whatever the dock shows.
                    Button { showAddExerciseForToday = true } label: {
                        Label(Tr.t("Add exercise"), systemImage: "plus.circle")
                    }
                    Toggle(isOn: $showMusicBar) {
                        Label(NCopy.t("Apple Music player", "Apple Music pleyeri"), systemImage: "music.note")
                    }
                    if appState.flareEngineEnabled {
                        Button { showFlareToggle = true } label: {
                            Label(appState.isFlareDay ? "Flare day on" : "Flare day", systemImage: appState.isFlareDay ? "flame.fill" : "flame")
                        }
                    }
                    Button(role: .destructive) { showDiscardConfirm = true } label: {
                        Label("Discard session", systemImage: "xmark.circle")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.pulse(size: 18, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .padding(.horizontal, 4)
                        .frame(minWidth: 44, minHeight: 44)
                }
                .accessibilityLabel("Workout options")
            } else {
                // Dec 30 (Emin, 2B ①): two separate round buttons, Ağrılı gün (flame only) and •••, 8 apart.
                // The tools sheet (three clear groups) and the flare-day dialog are the same as before.
                HStack(spacing: 8) {
                    if appState.flareEngineEnabled {
                        Button { showFlareToggle = true; Haptics.light() } label: {
                            Image(systemName: appState.isFlareDay ? "flame.fill" : "flame")
                                .font(.pulse(size: 17, weight: .semibold))
                                .foregroundColor(appState.isFlareDay ? Pulse.onFill : Pulse.energyText)
                                .frame(width: 40, height: 40)
                                .background(Circle().fill(appState.isFlareDay ? Pulse.energy : Pulse.surfaceElevatedFallback))
                                .overlay(Circle().stroke(Pulse.energy.opacity(appState.isFlareDay ? 0 : 0.4), lineWidth: 1.5))
                                .frame(width: 44, height: 44)
                                .contentShape(Circle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(appState.isFlareDay ? Tr.t("Flare day is on") : Tr.t("Flare day"))
                    }
                    Button { showTools = true; Haptics.light() } label: {
                        Image(systemName: "ellipsis")
                            .font(.pulse(size: 17, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                            .frame(width: 40, height: 40)
                            .background(Circle().fill(Pulse.surfaceElevatedFallback))
                            .frame(width: 44, height: 44)
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Workout tools")
                }
            }
        }
    
    }

    var body: some View {
        NavigationStack {
            ZStack {
                // Atmospheric background
                trainBackground

                if let vm = vm {
                    let visible = visibleExercises(vm)
                    let activeId = activeExerciseId(vm, visible)
                    let showDock = !vm.orderedExercises.isEmpty && (section == .workout || vm.isSessionActive)
                    ScrollViewReader { scrollProxy in
                        ScrollView(showsIndicators: false) {
                            trainScrollContent(vm: vm, visible: visible, activeId: activeId, scrollProxy: scrollProxy, showDock: showDock)
                        }
.safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 28) }
                        // ONE bottom dock, applied to the scroll view itself so its inset is
                        // part of the scroll geometry (never a Spacer guess). The floating
                        // tab bar is already in the safe area; the dock sits above it.
                        .safeAreaInset(edge: .top, spacing: 0) {
                            if vm.isSessionActive {
                                LiveStatusRow(vm: vm, visible: visible, activeId: activeId) {
                                    Haptics.light()
                                    showExercisesSheet = true
                                }
                            }
                        }
                        .safeAreaInset(edge: .bottom, spacing: 0) {
                            if showDock {
                                LiveDock(
                                    vm: vm,
                                    visible: visible,
                                    activeId: activeId,
                                    allDone: allVisibleDone(vm, visible),
                                    onStart: {
                                        sessionExcluded = Set(vm.orderedExercises.dropFirst(exerciseCap).map { $0.id })
                                        vm.isSimpleMode = false
                                        vm.startSession(appState: appState)
                                        Haptics.medium()
                                    },
                                    onFinish: { finishTapped(vm) },
                                    onAddExercise: { showAddExerciseForToday = true },
                                    onEmptyWorkout: { showEmptyWorkoutPicker = true }
                                )
                            }
                        }
                        .onPreferenceChange(LiveDockHeightKey.self) { h in
                            guard abs(h - dockHeight) > 0.5 else { return }
                            dockHeight = h
                            // Rest card <-> Log button changes the dock height: re-aim.
                            scrollToCurrentSet(scrollProxy, vm, delay: 0.1)
                        }
                        // After logging a set, bring the NEXT set of that exercise into
                        // view so it is never hidden behind the dock.
                        .onChange(of: vm.undoTarget?.label) { _, label in
                            guard label != nil else { return }
                            scrollToCurrentSet(scrollProxy, vm, delay: 0.3)
                        }
                    }
                } else {
                    VStack(spacing: 20) {
                        Spacer()
                        PulseSkeletonOrb(size: 80)
                        PulseSkeletonRow(lineCount: 2)
                            .padding(.horizontal, 16)
                        PulseSkeletonRow(lineCount: 3)
                            .padding(.horizontal, 16)
                        Spacer()
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            // Solid bar so content never scrolls under (and clips behind) the title.
            .toolbarBackground(Pulse.canvasFallback, for: .navigationBar)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar { trainToolbar }
            .sheet(isPresented: $showExercisesSheet, onDismiss: {
                if addAfterListCloses { addAfterListCloses = false; showAddExerciseForToday = true }
            }) {
                if let vm {
                    let visible = visibleExercises(vm)
                    LiveExercisesSheet(
                        vm: vm,
                        visible: visible,
                        activeId: activeExerciseId(vm, visible),
                        onRemove: { removeFromToday(vm, $0) },
                        onAdd: { addAfterListCloses = true; showExercisesSheet = false }
                    )
                }
            }
            // ━━━ All sheets — identical to original ━━━
            .alert("Discard this session?", isPresented: $showDiscardConfirm) {
                Button("Cancel", role: .cancel) {}
                Button("Discard", role: .destructive) {
                    vm?.discardSession(appState: appState)
                    Haptics.warning()
                }
            } message: { Text("All logged sets for this session will be lost.") }
            .fullScreenCover(isPresented: $showCompleteSheet) {
                if let vm = vm {
                    CompleteSessionSheet(
                        vm: vm,
                        onConfirm: {
                            let saved = vm.completeSession(context: modelContext)
                            showCompleteSheet = false
                            // QA Dec 31: 0 completed sets = discarded (nothing saved), so no celebration.
                            if saved {
                                Haptics.success()
                                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { showCelebration = true }
                            } else {
                                Haptics.warning()
                            }
                        },
                        onCancel: { showCompleteSheet = false }
                    )
                }
            }
            .fullScreenCover(isPresented: $showReflectionSheet) {
                if let session = vm?.completedSession { ReflectionSheet(session: session) }
            }
            .fullScreenCover(isPresented: $showCelebration) {
                if let session = vm?.completedSession {
                    SessionCelebrationView(session: session) {
                        showCelebration = false
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                            showReflectionSheet = true
                        }
                    }
                }
            }
            .sheet(isPresented: $showLibrary) { ExerciseLibraryView() }
            .sheet(isPresented: $showVariantSheet) { if let vm { variantSheet(vm: vm) } }
            .sheet(isPresented: $showNotesSheet) {
                TrainNotesSheet(onDeloadChanged: {
                    if let vm { Task { await vm.loadRecoveryContext(context: modelContext, appState: appState) } }
                })
            }
            .sheet(isPresented: $showTrainWhy) {
                TrainWhySheet(state: appState.todayState, isLight: isLight) { lightChoice = true }
            }
            .sheet(isPresented: $showAdviceSheet) {
                if let vm, let adjustment = vm.currentAdjustment {
                    TrainAdviceSheet(adjustment: adjustment,
                                     canShorten: (adjustment.severity == .caution || adjustment.severity == .deload)
                                        && vm.fullExerciseCountBeforeQuickMode == nil) {
                        vm.applyQuickSessionMode()
                    }
                }
            }
            .fullScreenCover(isPresented: $showBodyLive) {
                if let vm {
                    BodyLiveMapView(todayExercises: Array(vm.orderedExercises.prefix(exerciseCap)), dayColor: vm.selectedDay.color)
                }
            }
            .sheet(isPresented: $showTrainMuscles) {
                if let vm {
                    TrainMuscleSheet(exercises: Array(vm.orderedExercises.prefix(exerciseCap)), color: vm.selectedDay.color)
                }
            }
            .alert(Tr.t("Check this weight"),
                   isPresented: Binding(get: { vm?.outlierPrompt != nil },
                                        set: { if !$0 { vm?.outlierPrompt = nil } }),
                   presenting: vm?.outlierPrompt) { p in
                if let fix = p.finding.suggestionKg {
                    Button(Tr.f("Use %@ kg", num1(fix))) { vm?.applyOutlierFix() }
                }
                Button(Tr.t("Keep it as typed")) { vm?.keepOutlierWeight() }
            } message: { p in
                Text(verbatim: Tr.f("%@ looks very heavy. Records and load ignore typos only if you fix them.",
                                    String(format: "%.1f \(Tr.t("kg"))", p.finding.weightKg)))
            }
            .sheet(isPresented: $showTidyDays) {
                if let vm { TidyDaysView(vm: vm, onApplied: { withAnimation { showTidyToast = true } }) }
            }
            .overlay(alignment: .bottom) {
                if showTidyToast {
                    TidyUndoToast(
                        onUndo: {
                            if let vm, TidyDaysStore.undo(vm: vm, context: modelContext) { TidyDaysStore.syncWatch(vm: vm); Haptics.success() }
                            withAnimation { showTidyToast = false }
                        },
                        onDismiss: { withAnimation { showTidyToast = false } })
                    .padding(.bottom, 96)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .sheet(isPresented: $showProgramCheckup) { ProgramCheckupView() }
            .sheet(isPresented: $showRoadmap) { GymRoadmapSheet() }
            .sheet(isPresented: $showJourney) { MyJourneyView() }
            .sheet(isPresented: $showSessionEditor) {
                if let vm = vm {
                    SessionComposerView(
                        dayCode: vm.selectedDay.code,
                        dayName: vm.selectedDay.name,
                        dayColor: vm.selectedDay.color,
                        onSave: {
                            vm.buildExerciseStates(context: modelContext)
                            vm.loadPreviousSession(context: modelContext)
                        }
                    )
                }
            }
            .sheet(isPresented: $showDaysManager) {
                SessionDaysManagerView(onSave: { vm?.reloadDays(context: modelContext) })
            }
            .sheet(isPresented: $showMobilityCheckIn) {
                MobilityCheckInSheet(onSaved: { hasTodaysMobilityCheckIn = true })
            }
            .sheet(isPresented: $showProgramPicker) {
                ProgramTemplatePickerView(onInstalled: { vm?.reloadDays(context: modelContext) })
            }
            .sheet(isPresented: $showProgramImport, onDismiss: { vm?.reloadDays(context: modelContext) }) {
                ProgramImportView().presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showPlanSheet) {
                if let vm = vm {
                    NavigationStack {
                        ScrollView {
                            VStack(spacing: 14) {
                                ProgramGapCard(
                                    dayCode: vm.selectedDay.code,
                                    onAdded: { vm.buildExerciseStates(context: modelContext) }
                                )
                                PreSessionContextSection(
                                    vm: vm,
                                    hasMobilityCheckIn: hasTodaysMobilityCheckIn,
                                    coachProfile: coachProfile,
                                    onMobilityOpen: { showPlanSheet = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showMobilityCheckIn = true } },
                                    onCoachOpen: { showPlanSheet = false; DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { showTrainingCoach = true } },
                                    onRebuilt: { vm.reloadDays(context: modelContext) }
                                )
                                if DailyConsultant.shared.isOn && DailyConsultant.shared.roadmapOn {
                                    GymRoadmapCard()
                                }
                            }
                            .padding(16)
                        }
                        .background(Pulse.canvasFallback.ignoresSafeArea())
                        .navigationTitle("Plan & Coach")
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { showPlanSheet = false } } }
                    }
                    .presentationDetents([.large])
                }
            }
            .sheet(isPresented: $showTools) {
                TrainToolsSheet(sessionActive: vm?.isSessionActive == true, hasUndoTidy: TidyDaysStore.hasBackup, onPick: { tool in
                    showTools = false
                    // Let the sheet finish closing before the next one opens.
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { openTool(tool) }
                }, todayPlan: vm?.effectiveExercises ?? [])   // backlog wave 3: Train together tools
                .presentationDetents([.medium, .large])
            }
            .sheet(isPresented: $showTrainingCoach) {
                if let coachProfile {
                    TrainingCoachView(profile: coachProfile, onProgramRebuilt: { vm?.reloadDays(context: modelContext) })
                }
            }
            .sheet(isPresented: Binding(get: { detailExerciseId != nil }, set: { if !$0 { detailExerciseId = nil } })) {
                if let vm, let id = detailExerciseId,
                   let ex = vm.orderedExercises.first(where: { $0.id == id }),
                   let state = vm.exerciseStates[id],
                   let index = vm.orderedExercises.firstIndex(where: { $0.id == id }) {
                    NavigationStack {
                        ScrollView {
                            VStack(spacing: 16) {
                                // Hərəkət səhifəsi A: render, today, target, tiles, chart, records, last sessions.
                                ExercisePageTop(vm: vm, exercise: ex, color: vm.selectedDay.color,
                                                onSkipped: { detailExerciseId = nil })
                                ExerciseCardView(vm: vm, exercise: ex, state: { var s = state; s.isExpanded = true; return s }(),
                                                 exerciseNumber: index + 1, totalExercises: vm.orderedExercises.count)
                            }
                            .padding(16)
                        }
                        .background(Pulse.canvasFallback.ignoresSafeArea())
                        // Dec 27 (backlog Hərəkət A "Bu hərəkətlə başla"): one sticky button at the bottom.
                        .safeAreaInset(edge: .bottom) {
                            Button {
                                if !vm.isSessionActive {
                                    vm.isSimpleMode = false
                                    vm.startSession(appState: appState)
                                }
                                vm.focusExercise(exerciseId: ex.id)
                                detailExerciseId = nil
                                Haptics.medium()
                            } label: {
                                Text(verbatim: vm.isSessionActive ? NCopy.t("Go to this exercise", "Bu hərəkətə keç")
                                                                  : NCopy.t("Start with this exercise", "Bu hərəkətlə başla"))
                                    .font(.pulse(size: 17, weight: .bold)).foregroundColor(Pulse.onFill)
                                    .frame(maxWidth: .infinity, minHeight: 52)
                                    .background(RoundedRectangle(cornerRadius: 16).fill(vm.selectedDay.color))
                            }
                            .buttonStyle(PulsePress())
                            .padding(.horizontal, 16).padding(.bottom, 8)
                            .background(Pulse.canvasFallback.opacity(0.95))
                        }
                        .navigationTitle(Tr.exercise(ex.name))
                        .navigationBarTitleDisplayMode(.inline)
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { detailExerciseId = nil } } }
                    }
                    .presentationDetents([.large])
                }
            }
            .sheet(isPresented: $showAddExerciseForToday) {
                // Was missing `context:` — addExerciseForToday's DB-persist
                // block is entirely gated on that parameter being non-nil,
                // so every exercise added from the live Train tab was only
                // ever kept in memory for that view session, never actually
                // saved. Looked fine during the workout, gone the next time
                // the app opened or that day's program was viewed.
                LibraryPickerSheet(addedNames: Set((vm?.effectiveExercises ?? []).map { $0.name.lowercased() })) { picked in
                    // Dec 30: a move that was already in the day but hidden (past the session's exercise
                    // limit, or removed earlier) used to be "added" silently with nothing showing.
                    // Picking it now always brings it into today's list.
                    if let id = vm?.addExerciseForToday(picked, context: modelContext) {
                        sessionExcluded.remove(id)
                        hiddenExerciseIds.remove(id)
                        Haptics.success()
                    }
                }
            }
            .sheet(isPresented: $showRetroactiveLog) {
                RetroactiveWorkoutView()
            }
            // Dec 30: empty workout, app lock, one Qızınma sheet (in their own modifier to keep this chain short).
            .modifier(MesqExtraSheets(showEmpty: $showEmptyWorkoutPicker, showFocus: $showFocusSettings,
                                      showWarmup: $showWarmupSheet, vm: vm, onPicked: startEmptyWorkout))
            .confirmationDialog("Flare day", isPresented: $showFlareToggle, titleVisibility: .visible) {
                Button(appState.isFlareDay ? Tr.t("Turn off flare day") : Tr.t("Turn on flare day")) {
                    appState.isFlareDay.toggle()
                    vm?.updateFlareDay(appState.isFlareDay)
                    Haptics.medium()
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text(appState.isFlareDay
                     ? Tr.t("Flare day is on: today's suggested weights are 25% lower. Turning it off restores your normal weights. Your logged sets are never changed.")
                     : Tr.t("Turning on flare day lowers today's suggested weights by 25%. You can turn it off any time to restore them."))
            }
        }
        // Dec 27: an exercise added from the muscle sheet on Home shows here without a restart.
        .onReceive(NotificationCenter.default.publisher(for: .payaPlanChanged)) { _ in
            if let vm, !vm.isSessionActive { vm.reloadDays(context: modelContext) }
        }
        .onReceive(NotificationCenter.default.publisher(for: .payaLogNextSetFromActivity)) { _ in
            // QA Dec 31: the intent writes each tap down first; this logs every waiting tap (usually one).
            vm?.applyPendingLockScreenSets(profile: appState.profile)
        }
        .lockScreenSetControls(vm)   // backlog wave 1: lock screen -/+, +15 s, Skip
        .onReceive(NotificationCenter.default.publisher(for: .payaWillBackground)) { _ in
            vm?.persistSession()
        }
        .onReceive(NotificationCenter.default.publisher(for: .payaOpenTrainDay)) { _ in
            vm?.openRequestedDay(context: modelContext)
        }
        .onAppear {
            if vm == nil {
                let newVM = TrainViewModel(appState: appState)
                newVM.configure(context: modelContext)
                // Restore an active session if one was persisted (app was killed mid-workout)
                if ActiveSessionStore.hasPendingSession {
                    newVM.restoreSession(appState: appState, context: modelContext)
                }
                vm = newVM
            }
            vm?.openRequestedDay(context: modelContext)   // Dec 26: the day picked on Home
            if coachProfile == nil { coachProfile = ProfileStore.current(context: modelContext) }
            hasTodaysMobilityCheckIn = MobilityStore.todaysCheckIn(context: modelContext) != nil
            let viewModel = vm
            // QA Dec 31: Lock Screen taps made while the app was killed / not on Train are logged now,
            // after the restore above. Setting onSetLogged (and onEndSessionRequested below) also
            // applies Watch sets and a Watch End that were parked by WatchSessionManager.
            vm?.applyPendingLockScreenSets(profile: appState.profile)
            WatchSessionManager.shared.onSetLogged = { [weak viewModel] w, r in viewModel?.logSetFromWatch(weightKg: w, reps: r, context: modelContext) }
            if let vm { WatchSessionManager.shared.pushPlan(dayName: vm.sessionTitle, colorHex: vm.selectedDay.colorHex, exercises: vm.watchPlanPayload(), dayCode: vm.watchPlanDayCode) }   // QA Dec 31: day code for Watch-only workouts
            WatchSessionManager.shared.onAddWarmupsRequested = { [weak viewModel] in viewModel?.addWarmupsFromWatch() }
            WatchSessionManager.shared.onNoteReceived = { [weak viewModel] text in viewModel?.appendWatchNote(text) }
            WatchSessionManager.shared.pushPreferences(prefersLbs: appState.profile.prefersLbs)
            WatchSessionManager.shared.onSelectExerciseRequested = { [weak viewModel] id in viewModel?.focusExercise(exerciseId: id) }
            WatchSessionManager.shared.onSkipRestRequested = { RestTimerManager.shared.skip() }
            WatchSessionManager.shared.onFlareDayRequested = { [weak viewModel] value in
                guard appState.flareEngineEnabled else { return }
                appState.isFlareDay = value
                viewModel?.updateFlareDay(value)
                viewModel?.pushWatchSnapshot()
            }
            WatchSessionManager.shared.onStartSessionRequested = { [weak viewModel] in
                guard let viewModel else { return false }
                // Dec 30 (Emin: Watch "Start workout" did nothing after he started on the phone): a workout
                // already running on the phone counts as started; send it to the Watch again.
                if viewModel.isSessionActive {
                    viewModel.pushWatchSnapshot()
                    WatchSessionManager.shared.launchWatchWorkout()
                    return true
                }
                viewModel.startSession(appState: appState)
                return true
            }
            WatchSessionManager.shared.onEndSessionRequested = { [weak viewModel] in
                guard let viewModel, viewModel.isSessionActive else { return }
                // QA Dec 31: Watch End with 0 completed sets discards (nothing saved): no celebration then.
                guard viewModel.completeSession(context: modelContext) else { return }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    showCelebration = true
                }
            }
            Task { await vm?.loadRecoveryContext(context: modelContext, appState: appState) }
            withAnimation(.easeOut(duration: 0.6).delay(0.1)) { hasAppeared = true }
        }
        .onChange(of: vm?.isSessionActive) { _, active in
                hiddenExerciseIds = []
                if active != true { sessionExcluded = [] }
            }
        .onChange(of: appState.dataRefreshTrigger) { _, _ in
            vm?.reloadDays(context: modelContext)
            if let vm { WatchSessionManager.shared.pushPlan(dayName: vm.sessionTitle, colorHex: vm.selectedDay.colorHex, exercises: vm.watchPlanPayload(), dayCode: vm.watchPlanDayCode) }   // QA Dec 31: day code for Watch-only workouts
            if appState.activeTab == 1 || appState.isSessionActive {
                Task { await vm?.loadRecoveryContext(context: modelContext, appState: appState) }
            }
        }
    }

    // MARK: - Atmospheric Background

    private var trainBackground: some View {
        ZStack {
            PulseTabGlow(tint: Pulse.energy)

            if let vm = vm, vm.isSessionActive {
                // Active session: energy gradient pulses
                BreathingOrb(color: vm.selectedDay.color, size: 350)
                    .offset(y: -150)
                    .opacity(0.5)
            } else {
                // Pre-session: subtle warm glow
                Circle()
                    .fill(Pulse.energy.opacity(0.04))
                    .frame(width: 400, height: 400)
                    .blur(radius: 80)
                    .offset(x: -100, y: -200)
            }
        }
    }

    // MARK: - Day Picker (pill-style)

    private func pulseDayPicker(vm: TrainViewModel) -> AnyView {
        var seenCodes = Set<String>()
        let selectableDays = vm.availableDays.filter { $0.weekday <= 0 && seenCodes.insert($0.code).inserted }

        if selectableDays.isEmpty { return AnyView(EmptyView()) }
        return AnyView(ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(selectableDays, id: \.code) { day in
                    let isSelected = vm.selectedDay.code == day.code
                    let isToday = day.weekday == Calendar.current.component(.weekday, from: Date())
                    let doneThisWeek = (lastDone(code: day.code)).map { $0 >= (Calendar.current.dateInterval(of: .weekOfYear, for: Date())?.start ?? .distantFuture) } ?? false
                    Button {
                        withAnimation(Pulse.Motion.standard) {
                            vm.switchDay(to: day, context: modelContext)
                        }
                        Haptics.light()
                    } label: {
                        VStack(spacing: 3) {
                            Text(verbatim: DayText.name(day.name))
                                .font(.pulse(size: 14, weight: .bold, design: .rounded))
                                .lineLimit(1)
                            if doneThisWeek {
                                Label(Tr.t("Done"), systemImage: "checkmark.circle.fill")
                                    .font(.pulse(.caption))
                                    .lineLimit(1)
                            } else if isToday {
                                Text(verbatim: Tr.t("Today"))
                                    .font(.pulse(size: 13, weight: .bold))
                                    .lineLimit(1)
                            } else if day.weekday > 0 {
                                Text(verbatim: Tr.t(Calendar.current.weekdaySymbols[day.weekday - 1]))
                                    .font(.pulse(.caption))
                                    .lineLimit(1)
                            }
                        }
                        .padding(.horizontal, 14)
                        .frame(minWidth: 84, minHeight: 60)
                        .background(isSelected ? day.color : Pulse.surfaceFallback)
                        .foregroundColor(isSelected ? Pulse.onFill : Pulse.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
                        .overlay(
                            RoundedRectangle(cornerRadius: Pulse.Radius.sm)
                                .stroke(isSelected ? Color.clear : Pulse.ink.opacity(0.06), lineWidth: 0.5)
                        )
                    }
                }
            }
            .padding(.horizontal, 4)
        })
    }

    /// The day chips asked the database for their last workout on every redraw of the Train tab.
    /// The answers are kept (per day) until the data really changes.
    private final class DoneCache { var stamp: UUID?; var map: [String: Date?] = [:] }
    @State private var doneCache = DoneCache()

    private func lastDone(code: String) -> Date? {
        if doneCache.stamp != appState.dataRefreshTrigger { doneCache.stamp = appState.dataRefreshTrigger; doneCache.map = [:] }
        if let hit = doneCache.map[code] { return hit }
        let value = fetchLastDone(code: code)
        doneCache.map[code] = .some(value)
        return value
    }

    private func fetchLastDone(code: String) -> Date? {
        var d = FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.sessionType == code && $0.isCompleted },
            sortBy: [SortDescriptor(\.date, order: .reverse)])
        d.fetchLimit = 20
        return (try? modelContext.fetch(d))?.first(where: { GymWeek.isGym($0) })?.date
    }

    // MARK: - Day Hero Card

    private func trainMetaLine(count: Int, sets: Int, minutes: Int, last: Date?) -> String {
        var parts = ["\(count) \(Tr.t("exercises"))", "\(sets) \(Tr.t("sets"))", "~\(minutes) \(Tr.t("min"))"]
        if let last { parts.append(trainAgoText(last)) }
        return parts.joined(separator: " · ")
    }

    /// Under the list: muscle chips with set counts (→ full view), then Plan və Məşqçi, Mənim yolum, library.
    /// Dec 30: empty workout — the first move is picked, the session starts; "Add exercise" adds the rest.
    private func startEmptyWorkout(_ picked: Exercise) {
        guard let vm, !vm.isSessionActive else { return }
        vm.startEmptyWorkout(first: picked, appState: appState, context: modelContext)
        sessionExcluded.removeAll(); hiddenExerciseIds.removeAll()
        section = .workout
        Haptics.success()
    }

    /// Dec 30 Məşq redesign (mock v2 "1 · Məşq", Emin: "Dizayn: Bəyəndim"): the other program days,
    /// short rows (one Qızınma, mobility check) and one Qeydlər card. Then the fold with the other cards.
    private func mesqLowerSection(vm: TrainViewModel) -> some View {
        // Dec 30 (Emin: "Bad design still"): the approved mock's order. Program tiles, then the
        // rows grouped into two cards (prep, then plan/progress/library). Nothing removed; 16 between blocks.
        let libCount = ExerciseDatabase.shared.exercises.count
        return VStack(spacing: 0) {
            Group {
                // Dec 30 (Emin, Məşq · Proqram 1A "Proqram lenti"): every day as a photo card (today first),
                // Hazırlıq in 3 columns, the tools in 4 tiles. Same actions as the rows they replace.
                TrainProgramFeed(days: vm.availableDays, selectedCode: vm.selectedDay.code,
                                 onSelect: { day in
                                     withAnimation(Pulse.Motion.standard) { vm.switchDay(to: day, context: modelContext) }
                                 },
                                 onAll: { withAnimation(Pulse.Motion.standard) { section = .program } })
                TrainPrepColumns(
                    warmupValue: NCopy.f("%lld min", "%lld dəq",
                                         DynamicWarmup.routine(dayName: vm.selectedDay.name, exercises: vm.orderedExercises).totalMinutes),
                    mobilityDone: hasTodaysMobilityCheckIn,
                    mobilityValue: hasTodaysMobilityCheckIn ? NCopy.t("Done", "Edildi") : NCopy.t("10 sec", "10 san"),
                    focusSetUp: focusSetUp,
                    focusValue: focusSetUp ? NCopy.t("On", "Açıq") : NCopy.t("3 steps", "3 addım"),
                    onWarmup: { showWarmupSheet = true },
                    onMobility: { showMobilityCheckIn = true },
                    onFocus: { showFocusSettings = true })
                TrainToolsCard(
                    planDot: vm.currentAdjustment != nil,
                    libraryCount: libCount,
                    setTarget: AdaptiveStore.current().map { Tr.t(AdaptiveCopy.setTarget(level: $0.level)) },
                    onPlan: { withAnimation(Pulse.Motion.standard) { section = .program } },
                    onJourney: { showJourney = true },
                    onLibrary: { showLibrary = true },
                    onNotes: { showNotesSheet = true })
                TrainReturnedCards()   // the fold: mood check, week plan, last workout
            }
            .homeSlot()
        }
    }

    private func trainBelowList(vm: TrainViewModel) -> some View {
        let exercises = Array(vm.orderedExercises.prefix(exerciseCap))
        let counts = TrainMuscles.setCounts(exercises)
        return VStack(spacing: 0) {
            if !counts.isEmpty {
                HStack(spacing: 8) {
                    TrainMuscleChips(counts: counts, color: vm.selectedDay.color) { showTrainMuscles = true }
                    Button { Haptics.light(); showTrainMuscles = true } label: {
                        Image(systemName: "rotate.3d")
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(Circle().fill(Pulse.ink.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(Tr.t("Muscles today")))
                }
            }
        }
    }

    /// "Program" tab, Məşq C mock: prep rows, gym roadmap tiles, next 2 weeks, AI roadmap, tools,
    /// journey and library. Everything the old tab had is still here (see TrainProgramPaneC).
    private func programSection(vm: TrainViewModel) -> some View {
        TrainProgramPaneC(
            vm: vm,
            hasMobilityCheckIn: hasTodaysMobilityCheckIn,
            coachProfile: coachProfile,
            onMobilityOpen: { showMobilityCheckIn = true },
            onCoachOpen: { showTrainingCoach = true },
            onRebuilt: { vm.reloadDays(context: modelContext) },
            onTidyOpen: { showTidyDays = true },
            onJourney: { showJourney = true },
            onLibrary: { showLibrary = true },
            onRoadmapOpen: { showRoadmap = true },
            onTool: { openTool($0) },
            onOpenDay: { day in   // Dec 30 design A: a day card opens that day on Məşq
                withAnimation(Pulse.Motion.standard) {
                    vm.switchDay(to: day, context: modelContext)
                    section = .workout
                }
            }
        )
    }

    /// One place for the ••• tools, used by the tools sheet and the Proqram tab.
    private func openTool(_ tool: TrainToolsSheet.Tool) {
        switch tool {
        case .chooseProgram: showProgramPicker = true
        case .importProgram: showProgramImport = true
        case .manageDays: showDaysManager = true
        case .tidyDays: showTidyDays = true
        case .undoTidy:
            if let vm, TidyDaysStore.undo(vm: vm, context: modelContext) {
                TidyDaysStore.syncWatch(vm: vm); showTidyToast = false; Haptics.success()
            }
        case .library: showLibrary = true
        case .customize: showSessionEditor = true
        case .logPast: showRetroactiveLog = true
        case .journey: showJourney = true
        case .checkup: showProgramCheckup = true
        case .roadmap: showRoadmap = true
        }
    }


    /// "Tam · 62 dəq", "Yüngül · 20 dəq", "Tam · Səfərdəyəm": what the Variant row shows.
    private func variantLabel(vm: TrainViewModel, minutes: Int) -> String {
        let version: String = (lightChoice == nil && appState.todayState.call == .rest) ? Tr.t("Recovery")
            : (isLight ? Tr.t("Light") : Tr.t("Full"))
        let time: String
        if TravelMode.isActive { time = NCopy.t("Travelling", "Səfərdəyəm") }
        else if let m = vm.timeBudgetMinutes { time = NCopy.f("%lld min", "%lld dəq", m) }
        else if vm.fullExerciseCountBeforeQuickMode != nil { time = NCopy.t("Short", "Qısa") }
        else { time = NCopy.f("%lld min", "%lld dəq", minutes) }
        return version + " · " + time
    }

    /// Closes the Variant sheet first, then opens the next sheet (two sheets can't open at once).
    private func afterVariantClose(_ open: @escaping () -> Void) {
        showVariantSheet = false
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { open() }
    }

    /// The Variant sheet: Ağrılı gün, Yüngül / Tam / Bərpa, and every time chip that was on the card.
    @ViewBuilder
    private func variantSheet(vm: TrainViewModel) -> some View {
        let exercises = Array(vm.orderedExercises.prefix(exerciseCap))
        let totalSets = exercises.reduce(0) { $0 + $1.sets }
        let estimatedMin = Int(Double(totalSets) * 2.5)
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text(verbatim: NCopy.t("Variant", "Variant"))
                    .font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Button { showVariantSheet = false } label: {
                    Image(systemName: "xmark").font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.textSecondary).frame(width: 44, height: 44)
                }
                .accessibilityLabel(Text(Tr.t("Close")))
            }
            if appState.flareEngineEnabled {
                Button { afterVariantClose { showFlareToggle = true } } label: {
                    HStack(spacing: 10) {
                        Image(systemName: appState.isFlareDay ? "flame.fill" : "flame")
                            .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.energyText)
                        Text(Tr.t("Flare day")).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        Text(verbatim: appState.isFlareDay ? NCopy.t("On", "Açıq") : NCopy.t("Off", "Bağlı"))
                            .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    }
                    .padding(.horizontal, 16).frame(minHeight: 48)
                    .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.ink.opacity(0.06)))
                }
                .buttonStyle(.plain)
            }
                // Version: Yüngül · Tam · Bərpa. Default follows today's call (easy or rest day → Yüngül).
                Picker("", selection: Binding(
                    get: { (lightChoice == nil && appState.todayState.call == .rest) ? TrainVersion.recovery : (isLight ? TrainVersion.light : TrainVersion.full) },
                    set: { v in
                        Haptics.select()
                        switch v {
                        case .light: lightChoice = true
                        case .full: lightChoice = false
                        case .recovery: afterVariantClose { showMobilityCheckIn = true }
                        }
                    })) {
                    Text(Tr.t("Light")).tag(TrainVersion.light)
                    Text(Tr.t("Full")).tag(TrainVersion.full)
                    Text(Tr.t("Recovery")).tag(TrainVersion.recovery)
                }
                .pickerStyle(.segmented)

                // Chips: each one acts. In the sheet they wrap, so none is cut off ("Səfərdəy…").
                FlowLayout(spacing: 8) {
                        // "62 dəq": today's full plan (no short mode, no time limit).
                        let isFull = vm.fullExerciseCountBeforeQuickMode == nil && vm.timeBudgetMinutes == nil
                        TrainChip(text: NCopy.f("%lld min", "%lld dəq", estimatedMin), icon: "checkmark",
                                  tint: Pulse.textPrimary, on: isFull) {
                            vm.applyTimeBudget(nil, context: modelContext)
                        }
                        let call = appState.todayState.call
                        if call == .easy || call == .rest {
                            // Dec 30: on a planned rest day say it is the plan, not your body.
                            TrainChip(text: appState.todayState.isPlannedRestOnly
                                      ? NCopy.t("Rest day in your plan · why?", "Planda istirahət günü · niyə?")
                                      : Tr.f("%@ · why?", call.word),
                                      icon: call.icon, tint: Pulse.energyText) { afterVariantClose { showTrainWhy = true } }
                        }
                        if vm.fullExerciseCountBeforeQuickMode == nil {
                            TrainChip(text: Tr.t("Short · 20 min"), icon: "bolt.fill", tint: Pulse.aiText) {
                                vm.applyQuickSessionMode()
                            }
                        } else {
                            TrainChip(text: Tr.t("Short · on"), icon: "bolt.fill", tint: Pulse.aiText, on: true) {
                                vm.buildExerciseStates(context: modelContext)
                            }
                        }
                        // Backlog W1 A: "Vaxtım azdır" — fit today's plan into 20 / 30 / 45 minutes.
                        Menu {
                            ForEach([20, 30, 45], id: \.self) { m in
                                Button(NCopy.f("%lld min", "%lld dəq", m)) { vm.applyTimeBudget(m, context: modelContext) }
                            }
                            if vm.timeBudgetMinutes != nil {
                                Button(NCopy.t("Full plan", "Tam plan")) { vm.applyTimeBudget(nil, context: modelContext) }
                            }
                        } label: {
                            let on = vm.timeBudgetMinutes != nil
                            HStack(spacing: 5) {
                                Image(systemName: "timer").font(.pulse(size: 12, weight: .bold))
                                Text(verbatim: on ? NCopy.f("%lld min", "%lld dəq", vm.timeBudgetMinutes ?? 0)
                                                  : NCopy.t("Short on time", "Vaxtım azdır"))
                                    .font(.pulse(size: 13, weight: .semibold)).lineLimit(1)
                            }
                            .foregroundColor(on ? Pulse.onFill : Pulse.aiText)
                            .padding(.horizontal, 12).frame(minHeight: 32)
                            .background(Capsule().fill(on ? Pulse.aiText : Pulse.aiText.opacity(0.14)))
                            .frame(minHeight: 44)
                        }
                        // Backlog W5 A: "Səfərdəyəm" — dumbbell / bodyweight plan for a few days.
                        Menu {
                            ForEach([3, 5, 7], id: \.self) { d in
                                Button(NCopy.f("%lld days", "%lld gün", d)) { vm.setTravelMode(days: d, context: modelContext) }
                            }
                            if TravelMode.isActive {
                                Button(NCopy.t("I'm back", "Qayıtdım"), role: .destructive) { vm.setTravelMode(days: nil, context: modelContext) }
                            }
                        } label: {
                            let on = TravelMode.isActive
                            HStack(spacing: 5) {
                                Image(systemName: "airplane").font(.pulse(size: 12, weight: .bold))
                                Text(verbatim: on ? NCopy.f("Travel · %lld d", "Səfər · %lld gün", TravelMode.daysLeft)
                                                  : NCopy.t("Travelling", "Səfərdəyəm"))
                                    .font(.pulse(size: 13, weight: .semibold)).lineLimit(1)
                            }
                            .foregroundColor(on ? Pulse.onFill : Pulse.hydration)
                            .padding(.horizontal, 12).frame(minHeight: 32)
                            .background(Capsule().fill(on ? Pulse.hydration : Pulse.hydration.opacity(0.14)))
                            .frame(minHeight: 44)
                        }
                        if !exercises.isEmpty {
                            TrainChip(text: showFinishClock
                                        ? Tr.f("Ends about %@", Date().addingTimeInterval(Double(estimatedMin) * 60).formatted(date: .omitted, time: .shortened))
                                        : "~\(estimatedMin) \(Tr.t("min"))",
                                      icon: "flag.checkered") { showFinishClock.toggle() }
                        }
                    }
            Spacer(minLength: 0)
        }
        .padding(16)
        .presentationDetents([.medium, .large])
        .presentationBackground(Pulse.canvasFallback)
    }

    private func pulseDayHero(vm: TrainViewModel) -> some View {
        let exercises = Array(vm.orderedExercises.prefix(exerciseCap))
        let totalSets = exercises.reduce(0) { $0 + $1.sets }
        let estimatedMin = Int(Double(totalSets) * 2.5)

        // The advice stack used to render even when empty, adding its 12 pt + the outer 16 pt
        // spacing as a dead gap between the hero card and the Plan & Coach row.
        let hasFlareWarning = appState.flareEngineEnabled && appState.isFlareDay && !appState.flareWarningText.isEmpty
        let hasGlucose = (vm.preWorkoutGlucoseAlert?.level ?? .optimal) != .optimal
        let hasAdvice = hasFlareWarning || hasGlucose   // Dec 31 (pick 1B): the recovery advice is a button in the card

        return VStack(spacing: 10) {
        VStack(alignment: .leading, spacing: 12) {
            // Məşq C card: his render with today's muscles · name + focus · Hazırlıq ring (→ Niyə).
            HStack(alignment: .center, spacing: 14) {
                // Dec 30 (Emin's pick 1 A): the big body picture "Bədənim"; the old muscles sheet opens from inside it.
                Button { Haptics.light(); showBodyLive = true } label: {
                    TrainDayThumb(exercises: exercises, color: vm.selectedDay.color)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Tr.t("Muscles today")))

                // Dec 30 (Emin's pick 12 B): "2-ci məşq" + one dot per program day this week, then the day's top 3
                // muscles as tags. The old focus line ("Deadlift günü") is replaced by the tags (approved in the pick).
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Text(verbatim: DayText.name(vm.selectedDay.name))
                            .font(.pulse(size: 20, weight: .heavy, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                        TrainWeekDots(days: vm.availableDays, selectedCode: vm.selectedDay.code)
                    }
                    TrainMuscleTags(tags: DayText.tags(exercises))
                }
                Spacer(minLength: 4)
                Button { showTrainWhy = true } label: {
                    TrainScoreRing(score: appState.todayState.score, hasData: appState.todayState.hasReadinessData)   // QA Dec 31
                        .frame(minWidth: 44, minHeight: 44)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(Tr.f("Readiness %lld", appState.todayState.score)))
            }

            // Dec 30 Məşq redesign: today's moves as real photos (first 4 + "+N").
            if !exercises.isEmpty { TrainPhotoStrip(exercises: exercises) }

            // One meta line: "5 hərəkət · 18 set · ~45 dəq · 4 gün öncə"
            if !exercises.isEmpty {
                // Dec 30 (2B ②): one clean line under the photos; "· Bu gün" is left out (the week card marks today),
                // an older "4 gün öncə" stays.
                Text(verbatim: trainMetaLine(count: exercises.count, sets: totalSets, minutes: estimatedMin,
                                             last: lastDone(code: vm.selectedDay.code).flatMap { Calendar.current.isDateInToday($0) ? nil : $0 }))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }

            if !vm.isSessionActive {
                // Dec 30 (Emin, Məşq üst hissə 2B · "Bir variant düyməsi"): one Variant row; Yüngül / Tam / Bərpa and
                // the time chips open in a sheet ("Dəyiş"). Every option is still there, one tap further.
                TrainVariantRow(value: variantLabel(vm: vm, minutes: estimatedMin)) {
                    Haptics.light(); showVariantSheet = true
                }
            }

            // Dec 31 (Emin's pick 1B "Bir məsləhət düyməsi"): the lighter-day banner and the "Qısa et" card are one
            // small button; its sheet holds the reasons, "What do these mean?" and Qısa et. Nothing removed.
            if let adjustment = vm.currentAdjustment {
                TrainAdviceButton(adjustment: adjustment) { showAdviceSheet = true }
            }

            if FocusModeManager.shared.isEnabled {
                HStack(spacing: 4) {
                    Image(systemName: "moon.fill").font(.pulse(.caption))
                    Text("Focus").font(.pulse(.caption))
                }
                .foregroundColor(Pulse.aiText)
                .padding(.horizontal, 10)
                .padding(.vertical, 5)
                .background(Pulse.ai.opacity(0.1))
                .clipShape(Capsule())
            }

        }
        .pulseSurfaceGlow(color: vm.selectedDay.color, padding: 16)

        // Today's advice: readiness, flare and glucose live apart from the workout identity card
        if hasAdvice {
        VStack(alignment: .leading, spacing: 10) {
            // Flare warning
            if appState.flareEngineEnabled && appState.isFlareDay && !appState.flareWarningText.isEmpty {
                HStack(spacing: 6) {
                    Image(systemName: "flame.fill")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.energyText)
                    Text(appState.flareWarningText)
                        .font(.pulse(size: 13, weight: .regular))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(3)
                }
                .padding(8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Pulse.warning.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }

            // Pre-workout glucose alert (diabetic users with CGM)
            if let glucoseAlert = vm.preWorkoutGlucoseAlert, glucoseAlert.level != .optimal {
                HStack(spacing: 10) {
                    Image(systemName: glucoseAlert.level == .low ? "exclamationmark.triangle.fill" : "bolt.trianglebadge.exclamationmark.fill")
                        .font(.pulse(size: 14, weight: .bold))
                        .foregroundColor(glucoseAlert.level == .low ? Pulse.warning : Pulse.critical)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(glucoseAlert.level == .low ? Tr.t("Low glucose") : Tr.t("High glucose"))
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.textPrimary)
                        Text(glucoseAlert.message)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer()
                }
                .padding(12)
                .background((glucoseAlert.level == .low ? Pulse.warning : Pulse.critical).opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke((glucoseAlert.level == .low ? Pulse.warning : Pulse.critical).opacity(0.2), lineWidth: 0.5)
                )
            }

        }
        }
        }
        .opacity(hasAppeared ? 1 : 0)
        .offset(y: hasAppeared ? 0 : 20)
    }

    private func trainStat(_ value: String, _ label: String, icon: String = "circle.fill") -> some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            Text(value)
                .font(.pulse(size: 20, weight: .bold, design: .rounded))
                .foregroundColor(Pulse.textPrimary)
                .monospacedDigit()
            Text(verbatim: label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.vertical, 10)
        .background(Pulse.surfaceElevatedFallback.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Exercise Overview
    //
    // A day with 7-8 restored exercises stacked as full-width rows — even
    // collapsed ones — was still a long scroll, and letting several rows
    // expand independently made it worse. This replaces the flat list with
    // the pattern gym apps at this density actually use: a compact 2-column
    // grid as the map of the whole session (roughly half the vertical
    // space of one row per exercise), plus a single "now training" card
    // for whichever exercise is active — never more than one exercise's
    // set-logging rows on screen at a time, and every other exercise is
    // one tap away instead of a scroll away.
    private func exerciseOverview(vm: TrainViewModel, visible: [ExerciseDefinition], activeId: String?, scrollProxy: ScrollViewProxy) -> AnyView {
        let exercises = visible

        // Before the session starts (Dec 31, Emin's pick 2B "Şəkilli 2 sütun"): photo tiles, 2 a row; tap opens
        // the move's page. A card someone opened in full stays full width above the tiles. "Show all" stays.
        if !vm.isSessionActive {
            let shown = Array(exercises.enumerated()).filter { showAllExercises || $0.offset < 6 || expandedExerciseIds.contains($0.element.id) }
            let open = shown.filter { expandedExerciseIds.contains($0.element.id) }
            let tiles = shown.filter { !expandedExerciseIds.contains($0.element.id) }
            let useLbs = appState.profile.prefersLbs
            return AnyView(VStack(spacing: HomeSpace.gridGap) {
                ForEach(open, id: \.element.id) { index, ex in
                    if let state = vm.exerciseStates[ex.id] {
                        ExerciseCardView(vm: vm, exercise: ex, state: { var s = state; s.isExpanded = true; return s }(),
                                         exerciseNumber: index + 1, totalExercises: exercises.count)
                            .overlay(alignment: .topTrailing) {
                                Button {
                                    withAnimation(.easeInOut(duration: 0.2)) { _ = expandedExerciseIds.remove(ex.id) }
                                } label: {
                                    Image(systemName: "chevron.up.circle.fill")
                                        .font(.title3).foregroundColor(Pulse.textTertiary)
                                        .frame(width: 44, height: 44)
                                }
                                .accessibilityLabel("Collapse")
                            }
                    }
                }
                LazyVGrid(columns: [GridItem(.flexible(), spacing: HomeSpace.gridGap),
                                    GridItem(.flexible(), spacing: HomeSpace.gridGap)],
                          spacing: HomeSpace.gridGap) {
                    ForEach(tiles, id: \.element.id) { index, ex in
                        TrainExerciseTile(
                            number: index + 1, exercise: ex, color: vm.selectedDay.color,
                            lastText: vm.previousData(for: ex).map {
                                LiveFormat.setValue(weightKg: $0.weightKg, reps: $0.reps, exercise: ex, vm: vm, useLbs: useLbs)
                            }
                        ) {
                            Haptics.light()
                            detailExerciseId = ex.id
                        }
                    }
                    if !showAllExercises && exercises.count > 6 {
                        Button { withAnimation(.easeInOut(duration: 0.2)) { showAllExercises = true } } label: {
                            Text(verbatim: NCopy.f("%lld more moves ›", "Daha %lld hərəkət ›", exercises.count - 6))
                                .font(.pulse(size: 15, weight: .semibold)).foregroundColor(vm.selectedDay.color)
                                .frame(maxWidth: .infinity, minHeight: 160)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Pulse.surfaceFallback))
                        }
                        .buttonStyle(PulsePress())
                    }
                }
                .onAppear { ExerciseDatabase.shared.loadIfNeeded() }   // photos need the exercise library
            })
        }

        return AnyView(VStack(spacing: 12) {

            // Recap of the exercise just finished (collapses to a line in the Done list).
            if let summary = vm.coachVisibleSummary {
                CoachSummaryCard(summary: summary) { vm.coachDismissSummary(summary.exerciseId) }
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }

            if let activeId,
               let index = exercises.firstIndex(where: { $0.id == activeId }),
               let state = vm.exerciseStates[activeId] {
                let displayState = { var s = state; s.isExpanded = true; return s }()
                // Canlı məşq D+F: his render with this exercise's muscles, name, Set n / N.
                TrainLiveHero(exercise: exercises[index],
                              setNumber: min(state.sets.count, (state.sets.firstIndex(where: { !$0.isCompleted }) ?? state.sets.count - 1) + 1),
                              setTotal: state.sets.count,
                              color: vm.selectedDay.color)
                ExerciseCardView(
                    vm: vm,
                    exercise: exercises[index],
                    state: displayState,
                    exerciseNumber: index + 1,
                    totalExercises: exercises.count
                )
                .id(activeId)

                // Dec 30 (Emin picked A "Sıra"): the single "Növbəti" card became a row of exercise photos.
                // Same jump on tap, and the next exercise's last result stays in the line under the row.
                if exercises.count > 1 {
                    LiveExerciseQueue(vm: vm, exercises: exercises, activeId: activeId,
                                      useLbs: appState.profile.prefersLbs)
                }
            }
        }
        // Whenever the active exercise changes — tapping a grid tile, or
        // auto-advancing to the next exercise after finishing a set —
        // scroll its logging card into view. Without this the card renders
        // below the grid and the user has to manually scroll down every
        // time just to reach the weight/rep inputs they're about to use.
        .onChange(of: activeId) { _, newId in
            guard let newId else { return }
            withAnimation(.easeInOut(duration: 0.3)) {
                scrollProxy.scrollTo(newId, anchor: .top)
            }
        })
    }

    // MARK: - Empty Day

    private func pulseEmptyDay(vm: TrainViewModel) -> some View {
        PulseEmptyState(
            icon: "figure.strengthtraining.traditional",
            title: Tr.t("No exercises yet"),
            message: Tr.f("Build your %@ session — pick exercises from the library or let the composer do it for you.", DayText.name(vm.selectedDay.name)),
            ctaLabel: Tr.t("Compose session"),
            ctaIcon: "plus.circle.fill",
            accentColor: vm.selectedDay.color,
            action: { showSessionEditor = true }
        )
    }

}

// MARK: - Recovery Badge (Pulse-styled)

struct PulseRecoveryBadge: View {
    let adjustment: RecoveryAdjuster.Adjustment
    @State private var expanded = false
    @State private var showGlossary = false

    /// Calm one-line summary, no negative number up front.
    static func headline(_ a: RecoveryAdjuster.Adjustment) -> String {
        let pct = abs(Int(((a.multiplier - 1.0) * 100).rounded()))
        if a.multiplier > 1.0 { return Tr.f("Ready for a small step up (about %lld%% more)", pct) }
        if a.severity == .deload { return Tr.f("Easier day suggested (about %lld%% less)", pct) }
        return Tr.f("Lighter day suggested (about %lld%% less)", pct)
    }

    var body: some View {
        VStack(spacing: 0) {
            Button {
                withAnimation(Pulse.Motion.standard) { expanded.toggle() }
                Haptics.light()
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: adjustment.multiplier > 1.0 ? "arrow.up.circle" : "leaf")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.energyText)
                    Text(verbatim: PulseRecoveryBadge.headline(adjustment))
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer()
                    Text(Tr.f(adjustment.reasons.count == 1 ? "%lld reason" : "%lld reasons", adjustment.reasons.count))
                        .font(.pulse(size: 13, weight: .regular)).foregroundColor(Pulse.textSecondary)
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                        .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                }
            }
            .frame(minHeight: 44)
            .buttonStyle(PulsePress())

            if expanded {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(adjustment.reasons) { reason in
                        HStack(spacing: 8) {
                            Image(systemName: reason.icon).font(.pulse(.caption))
                                .foregroundColor(Pulse.energyText).frame(width: 16)
                            Text(Tr.t(reason.text)).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Button { showGlossary = true } label: {
                        Label(Tr.t("What do these mean?"), systemImage: "questionmark.circle")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.aiText)
                            .frame(minHeight: 44)
                    }
                    .padding(.top, 2)
                }
                .padding(.top, 8)
            }
        }
        .sheet(isPresented: $showGlossary) { GlossarySheet() }
        .padding(12)
        .background(Pulse.energy.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: Pulse.Radius.sm))
        .overlay(
            RoundedRectangle(cornerRadius: Pulse.Radius.sm)
                .stroke(Pulse.energy.opacity(0.2), lineWidth: 0.5)
        )
    }
}

// MARK: - Volume vs last time (replaces the cryptic "-7.4t -76% 2/25" banner)
//
// The old banner compared volume-so-far against the WHOLE previous session, so
// it always read as a big negative early on. This shows the same two numbers
// plainly, as progress toward last time's total: "Volume today 2.1 t of 7.8 t".
// Hidden until at least one exercise is finished (one set of data is noise).

struct VolumeVsLastRow: View {
    @Environment(AppState.self) private var appState
    var vm: TrainViewModel

    private func fmt(_ kg: Double) -> String {
        VolumeText.text(kg: kg, useLbs: appState.profile.prefersLbs)
    }

    var body: some View {
        let now = vm.totalSessionVolume
        let last = vm.previousSessionVolume
        if last > 0 {
            let progress = min(now / last, 1.0)
            let beaten = now >= last
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Volume today")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                    Spacer()
                    Text(verbatim: Tr.f("%@ of %@ last time", fmt(now), fmt(last)))
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(beaten ? Pulse.positive : Pulse.textPrimary)
                }
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Pulse.ink.opacity(0.08))
                        Capsule().fill(beaten ? Pulse.positive : vm.selectedDayColor)
                            .frame(width: geo.size.width * CGFloat(progress))
                            .animation(.spring(response: 0.4), value: progress)
                    }
                }
                .frame(height: 4)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .accessibilityElement(children: .combine)
        }
    }
}
