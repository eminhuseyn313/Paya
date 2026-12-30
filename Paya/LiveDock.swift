import SwiftUI

// MARK: - Live Dock
//
// ONE bottom dock for the whole Train tab. Before this, a safeAreaInset on the
// NavigationStack stacked rest bar + smart-rest hint + a 3 pt progress line + discard
// + Finish (70-200 pt, varying), while the scroll content ended in a fixed 100 pt
// spacer, so the current set, "+ Set" and the add-exercise card slid under overlays
// and text printed over text. Now exactly one view, with one opaque background, is
// applied as a safeAreaInset on the ScrollView itself; its height is measured with a
// PreferenceKey so scroll targets can be re-aimed whenever it changes size.
//
// States
//   start    pre-session: one full-width "Start X" button
//   ready    one full-width "Log set N" button (thumb zone)
//   resting  one calm card: countdown + thin progress, -15 / +15 / Skip, next-set preview,
//            smart-rest hint folded into one truncated line (info behind the (i))
//   between  "Next: <exercise>" primary + add-exercise
//   finish   every visible exercise is done: Finish becomes the primary
// Discard and the quiet Finish live in the top bar / its menu, not here.

struct LiveDockHeightKey: PreferenceKey {
    static var defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) { value = max(value, nextValue()) }
}

enum LiveFormat {
    /// "135", "62.5", "22.25" — never "135.0" (a pound value that travelled through kilograms).
    static func number(_ w: Double) -> String { WeightUnit.text(w) }

    /// "17.5 kg × 12" / "12 reps" / "30 s" depending on how the exercise is measured.
    /// One-sided exercises show both sides: "15 kg × 6 + 6" (or "8 L + 7 R" when they differ).
    @MainActor
    static func setValue(weightKg: Double, reps: Int, repsRight: Int = 0, oneSide: Bool = false,
                         exercise: ExerciseDefinition, vm: TrainViewModel, useLbs: Bool) -> String {
        // oneSide: print just this side's reps ("6"), not the pair ("6 + 6").
        let repText = (exercise.isUnilateral && !oneSide) ? UnilateralFlow.repsText(left: reps, right: repsRight) : "\(reps)"
        if vm.showsWeightField(for: exercise) {
            let w = WeightUnit.display(weightKg, useLbs: useLbs)
            return "\(number(w)) \(WeightUnit.label(useLbs)) × \(repText)"
        }
        return exercise.measurement == .timed ? "\(repText) s" : "\(repText) \(Tr.t("reps"))"
    }
}

// MARK: - One logging path (dock button, number pad "complete")

extension TrainViewModel {
    /// Logs the set exactly like the old checkmark did: toggle, smart rest, watch push.
    ///
    /// One-sided exercises (one-arm cable curl ...): the first tap logs the FIRST side only and says
    /// which side is next (no rest timer, just switch). The second tap logs the other side, finishes
    /// the set and starts the full rest. `bothSides: true` (number pad) logs the whole set at once.
    func logSetWithRest(exerciseId: String, setIndex: Int, exercise: ExerciseDefinition,
                        color: Color, profile: UserProfile, bothSides: Bool = false) {
        guard let st = exerciseStates[exerciseId], st.sets.indices.contains(setIndex),
              !st.sets[setIndex].isCompleted else { return }
        if exercise.isUnilateral, !bothSides {
            if logFirstSideIfNeeded(exerciseId: exerciseId, setIndex: setIndex) {
                SmartRestCoach.shared.userStartedNextSet()
                Haptics.medium()
                pushWatchSnapshot()
                return
            }
        }
        // Logging the next set ends any "ready / overdue" tracking from the previous rest.
        SmartRestCoach.shared.userStartedNextSet()
        withAnimation(.spring(response: 0.25)) {
            toggleSet(exerciseId: exerciseId, setIndex: setIndex)
        }
        Haptics.medium()
        guard let updated = exerciseStates[exerciseId], updated.sets.indices.contains(setIndex) else { return }
        let set = updated.sets[setIndex]
        if !skipsRestTimer(afterExerciseId: exerciseId) {
            let smartRest = RestTimerManager.smartRest(
                for: exercise,
                history: RestTimerManager.shared.restHistory[exercise.id],
                currentHR: LiveHRManager.shared.currentBPM,
                peakHR: RestTimerManager.shared.peakBPM,
                lastSetRPE: set.rpe,
                lastSetWeightKg: set.weightKg,
                personal: RestTimerManager.personalization(from: appStateRef?.profile)
            )
            RestTimerManager.shared.start(
                seconds: smartRest,
                exerciseName: exercise.name,
                sessionColor: color,
                profile: profile,
                exerciseId: exercise.id,
                exerciseIsHeavy: RestReadinessEngine.isHeavy(exercise: exercise),
                lastSetRPE: set.rpe
            )
        }
        pushWatchSnapshot()
    }
}

// MARK: - Dock

struct LiveDock: View {
    @Environment(AppState.self) private var appState
    var vm: TrainViewModel
    var visible: [ExerciseDefinition]
    var activeId: String?
    var allDone: Bool
    var onStart: () -> Void
    var onFinish: () -> Void
    var onAddExercise: () -> Void
    /// Dec 30 (Emin, 2B ④): "+ Boş" (start an empty workout) beside Başla before a workout.
    var onEmptyWorkout: (() -> Void)? = nil

    /// The person tapped the pill to see the full rest card while the effort (RPE) row is still open.
    @State private var restExpanded = false

    private enum Mode { case start, ready, resting, between, finish }

    private var rest: RestTimerManager { RestTimerManager.shared }
    private var useLbs: Bool { appState.profile.prefersLbs }
    private var color: Color { vm.selectedDayColor }

    private var activeExercise: ExerciseDefinition? {
        guard let activeId else { return nil }
        return visible.first { $0.id == activeId }
    }

    private var mode: Mode {
        guard vm.isSessionActive else { return .start }
        if rest.isActive { return .resting }
        if allDone { return .finish }
        if let ex = activeExercise, vm.exerciseStates[ex.id]?.allSetsCompleted == false { return .ready }
        return .between
    }

    private var nextExerciseNeedingWork: ExerciseDefinition? {
        LiveProgress.next(vm: vm, visible: visible, activeId: activeId)
    }

    var body: some View {
        VStack(spacing: 10) {
            switch mode {
            case .start: startButton
            case .ready: readyContent
            case .resting: restingCard
            case .between: betweenContent
            case .finish: finishContent
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        // One opaque surface: nothing from the scroll content can show through the dock.
        .background(Pulse.surfaceFallback)
        .overlay(alignment: .top) {
            Rectangle().fill(Pulse.ink.opacity(0.08)).frame(height: 0.5)
        }
        .background(
            GeometryReader { geo in
                Color.clear.preference(key: LiveDockHeightKey.self, value: geo.size.height)
            }
        )
        .animation(.easeOut(duration: 0.22), value: mode)
    }

    // MARK: Primary button

    private func primaryButton(_ title: String, detail: String? = nil, icon: String? = nil,
                               tint: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon).font(.pulse(size: 16, weight: .bold)) }
                Text(verbatim: title)
                    .font(.pulse(size: 18, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                if let detail {
                    Text(verbatim: "·").opacity(0.6)
                    Text(verbatim: detail)
                        .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .opacity(0.9)
                }
            }
            .foregroundColor(Pulse.onFill)
            .frame(maxWidth: .infinity, minHeight: 60)
            .background(tint)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }

    private var startButton: some View {
        HStack(spacing: 12) {
            if let onEmptyWorkout {
                Button { Haptics.light(); onEmptyWorkout() } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "plus").font(.pulse(size: 16, weight: .bold))
                        Text(verbatim: NCopy.t("Empty", "Boş")).font(.pulse(size: 17, weight: .semibold))
                    }
                    .foregroundColor(Pulse.textPrimary)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 60)
                    .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceElevatedFallback))
                    .contentShape(Rectangle())
                }
                .buttonStyle(PulsePress())
                .fixedSize(horizontal: true, vertical: false)
                .accessibilityLabel(Text(verbatim: NCopy.t("Start empty workout", "Boş məşq başla")))
            }
            primaryButton(Tr.f("Start %@", DayText.name(vm.selectedDay.name)), icon: "play.fill", tint: Pulse.energy) {
                onStart()
            }
        }
    }

    // MARK: Ready

    @ViewBuilder
    private var readyContent: some View {
        CoachLineView(vm: vm)
        if vm.undoTarget != nil {
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                Text("Logged")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                Spacer(minLength: 4)
                Button("Undo") { vm.undoLastLoggedSet() }
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.text(on: color))
                    .frame(minWidth: 52, minHeight: 44)
            }
        }
        if SmartRestCoach.shared.isTracking {
            SmartRestHintView(compact: true)
            RestDoseChip()   // backlog wave 5 · 2B: a due before-workout dose, first rest only
        }
        if let ex = activeExercise, let st = vm.exerciseStates[ex.id],
           let idx = st.sets.firstIndex(where: { !$0.isCompleted }),
           ex.isUnilateral, st.sets[idx].sidesDone == 1,
           let now = vm.currentSide(exerciseId: ex.id, setIndex: idx) {
            // First side is logged: say so, and say which side is next. No timer between sides.
            HStack(spacing: 8) {
                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                Text(Tr.f("%@ side done. Now the %@ side.", vm.sideName(now.other), vm.sideName(now)))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button(Tr.t("Undo")) { vm.undoFirstSide(exerciseId: ex.id, setIndex: idx) }
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.text(on: color))
                    .frame(minWidth: 52, minHeight: 44)
            }
        }
        if let ex = activeExercise, let st = vm.exerciseStates[ex.id],
           let idx = st.sets.firstIndex(where: { !$0.isCompleted }) {
            let set = st.sets[idx]
            let side = vm.currentSide(exerciseId: ex.id, setIndex: idx)
            primaryButton(
                side.map { Tr.f("Log %@ side", vm.sideName($0)) } ?? Tr.f("Log set %d", set.setNumber),
                detail: sideDetail(set: set, side: side, exercise: ex),
                icon: "checkmark",
                tint: color
            ) {
                vm.logSetWithRest(exerciseId: ex.id, setIndex: idx, exercise: ex, color: color, profile: appState.profile)
            }
            .contextMenu {
                // The old "Same ✓": copy the set above (or last session) and log it.
                if canRepeat(st, idx, ex) {
                    Button {
                        withAnimation(.spring(response: 0.25)) {
                            vm.repeatAndComplete(exerciseId: ex.id, setIndex: idx, exercise: ex,
                                                 sessionColor: color, profile: appState.profile)
                        }
                        Haptics.medium()
                        vm.pushWatchSnapshot()
                    } label: { Label("Log same as previous", systemImage: "arrow.uturn.down") }
                }
            }
        }
    }

    /// Dock button detail. One-sided: the side being logged, e.g. "15 kg × 6".
    private func sideDetail(set: TrainViewModel.SetState, side: BodySide?, exercise ex: ExerciseDefinition) -> String {
        guard let side else {
            return LiveFormat.setValue(weightKg: set.weightKg, reps: set.reps, repsRight: set.repsRight,
                                       exercise: ex, vm: vm, useLbs: useLbs)
        }
        let reps = side == .left ? set.reps : set.repsRight
        return LiveFormat.setValue(weightKg: set.weightKg, reps: reps, oneSide: true, exercise: ex, vm: vm, useLbs: useLbs)
    }

    private func canRepeat(_ st: TrainViewModel.ExerciseState, _ idx: Int, _ ex: ExerciseDefinition) -> Bool {
        if idx > 0 { return st.sets[idx - 1].isCompleted }
        return vm.previousData(for: ex) != nil
    }

    // MARK: Resting

    private var nextPreview: String? {
        guard let ex = activeExercise, let st = vm.exerciseStates[ex.id] else { return nil }
        if let idx = st.sets.firstIndex(where: { !$0.isCompleted }) {
            let s = st.sets[idx]
            if let side = vm.currentSide(exerciseId: ex.id, setIndex: idx) {
                // One-sided: say which side comes next.
                return Tr.f("Next: %@ side · %@", vm.sideName(side),
                            LiveFormat.setValue(weightKg: s.weightKg, reps: side == .left ? s.reps : s.repsRight,
                                                oneSide: true, exercise: ex, vm: vm, useLbs: useLbs))
            }
            return Tr.f("Next: %@", LiveFormat.setValue(weightKg: s.weightKg, reps: s.reps, repsRight: s.repsRight, exercise: ex, vm: vm, useLbs: useLbs))
        }
        if let next = nextExerciseNeedingWork { return Tr.f("Then: %@", Tr.exercise(next.name)) }
        return nil
    }

    /// Timer + one status word, next set, one message line, then the buttons.
    /// True while the newest logged set still has no effort rating. The effort buttons sit in the
    /// list right under that set, so the dock shrinks to a slim pill and never covers them.
    private var effortRowPending: Bool {
        guard !vm.isSimpleMode, let ex = activeExercise, let st = vm.exerciseStates[ex.id],
              let last = st.sets.last(where: { $0.isCompleted }) else { return false }
        return last.rpe == 0
    }

    private var completedInActive: Int {
        guard let ex = activeExercise else { return 0 }
        return vm.exerciseStates[ex.id]?.completedSetsCount ?? 0
    }

    @ViewBuilder
    private var restingCard: some View {
        if effortRowPending && !restExpanded {
            restingPill
                .onChange(of: completedInActive) { _, _ in restExpanded = false }
        } else {
            restingFullCard
                .onChange(of: completedInActive) { _, _ in restExpanded = false }
        }
    }

    /// 56 pt pill: timer, one status word, skip. Tap anywhere else to open the full card.
    private var restingPill: some View {
        let mins = rest.secondsRemaining / 60
        let secs = rest.secondsRemaining % 60
        let ready = (SmartRestCoach.shared.isTracking ? SmartRestCoach.shared.advice : nil)?.state == .ready
        return HStack(spacing: 12) {
            Button { restExpanded = true; Haptics.light() } label: {
                HStack(spacing: 10) {
                    Text(String(format: "%d:%02d", mins, secs))
                        .font(.pulse(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor(ready ? Pulse.positive : Pulse.textPrimary)
                    Text(verbatim: ready ? Tr.t("Ready") : Tr.t("Resting"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(ready ? Pulse.positive : Pulse.textSecondary)
                    Image(systemName: "chevron.up")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Tr.t("Show rest details"))
            Button {
                SmartRestCoach.shared.userStartedNextSet()
                rest.skip()
                Haptics.light()
            } label: {
                Text(ready ? "Start set" : "Skip rest")
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .padding(.horizontal, 16)
                    .frame(minHeight: 44)
                    .background(ready ? Pulse.positive : color)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PulsePress())
        }
    }

    /// Dec 30 (Emin's pick A · Kiçik zolaq): the rest block is one 64 pt strip, like Hevy.
    /// Left: a small ring that empties with the rest time, in your heart-rate zone colour, with your pulse inside.
    /// Middle: the time (green when ready, amber when overdue) and the next set. Right: +15 (hold for −15) and Skip.
    /// Undo stays as a small button while the last set can still be undone.
    private var restingFullCard: some View {
        let mins = rest.secondsRemaining / 60
        let secs = rest.secondsRemaining % 60
        let advice = SmartRestCoach.shared.isTracking ? SmartRestCoach.shared.advice : nil
        let ready = advice?.state == .ready
        let overdue = advice?.state == .overdue
        let tint: Color = ready ? Pulse.positive : color
        let timeColor: Color = ready ? Pulse.positive : (overdue ? Pulse.warning : Pulse.textPrimary)
        let hr = LiveHRManager.shared
        let zone = hr.currentZone
        let ringColor: Color = zone?.color ?? tint
        let left: Double = rest.totalSeconds > 0
            ? max(0, min(1, Double(rest.secondsRemaining) / Double(rest.totalSeconds))) : 0
        let stateWord = ready ? Tr.t("Ready") : (overdue ? Tr.t("Overdue") : Tr.t("Resting"))
        return HStack(spacing: 12) {
            ZStack {
                Circle().stroke(Pulse.ink.opacity(0.14), lineWidth: 4)
                Circle().trim(from: 0, to: CGFloat(left))
                    .stroke(ringColor, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 1), value: rest.secondsRemaining)
                VStack(spacing: 0) {
                    Image(systemName: "heart.fill")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(hr.currentBPM == nil ? Pulse.textTertiary : (zone?.color ?? Pulse.vitals))
                    if let bpm = hr.currentBPM {
                        Text(verbatim: "\(bpm)")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                }
            }
            .frame(width: 48, height: 48)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: hr.currentBPM.map { b in (zone?.displayName ?? "") + " \(b)" } ?? Tr.t("Heart rate unavailable")))

            VStack(alignment: .leading, spacing: 0) {
                Text(String(format: "%d:%02d", mins, secs))
                    .font(.pulse(size: 26, weight: .bold, design: .rounded)).monospacedDigit()
                    .foregroundColor(timeColor)
                    .lineLimit(1)
                    .accessibilityLabel(Text(verbatim: stateWord + " " + String(format: "%d:%02d", mins, secs)))
                if let preview = nextPreview {
                    Text(verbatim: preview)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            if vm.undoTarget != nil {
                Button { vm.undoLastLoggedSet() } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Undo")
            }

            // +15; hold for −15.
            Text(verbatim: "+15")
                .font(.pulse(size: 17, weight: .bold)).monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
                .frame(width: 56, height: 44)
                .background(Pulse.ink.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    LongPressGesture(minimumDuration: 0.4)
                        .exclusively(before: TapGesture())
                        .onEnded { value in
                            switch value {
                            case .first: rest.add(-15); Haptics.medium()
                            case .second: rest.add(15); Haptics.light()
                            }
                        }
                )
                .accessibilityElement()
                .accessibilityLabel("Add 15 seconds")
                .accessibilityAddTraits(.isButton)
                .accessibilityAction { rest.add(15) }
                .accessibilityAction(named: Text("Subtract 15 seconds")) { rest.add(-15) }

            Button {
                SmartRestCoach.shared.userStartedNextSet()
                rest.skip()
                Haptics.light()
            } label: {
                Text(verbatim: ready ? NCopy.t("Go", "Başla") : NCopy.t("Skip", "Keç"))
                    .font(.pulse(size: 17, weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .lineLimit(1)
                    .padding(.horizontal, 14)
                    .frame(minWidth: 64, minHeight: 44)
                    .background(ready ? Pulse.positive : Pulse.positive.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PulsePress())
            .accessibilityLabel(ready ? "Start set" : "Skip rest")
        }
        .frame(minHeight: 64)
    }

    private func restAdjustButton(_ title: String, _ seconds: Int, _ a11y: LocalizedStringKey) -> some View {
        Button { rest.add(seconds); Haptics.light() } label: {
            Text(verbatim: title)
                .font(.pulse(size: 17, weight: .bold))
                .monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
                .frame(width: 64, height: 46)
                .background(Pulse.ink.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(a11y)
    }

    /// One breathing/tempo cue under the next-set preview once the set comment has faded.
    private var restTip: String? {
        guard let ex = activeExercise, let st = vm.exerciseStates[ex.id] else { return nil }
        return vm.coachRestTip(for: ex, afterSet: st.completedSetsCount)
    }

    // MARK: Between exercises

    @ViewBuilder
    private var betweenContent: some View {
        CoachLineView(vm: vm)
        if vm.undoTarget != nil {
            HStack {
                Image(systemName: "checkmark.circle.fill").foregroundColor(Pulse.positive)
                Text("Logged").font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                Spacer()
                Button("Undo") { vm.undoLastLoggedSet() }
                    .font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.text(on: color))
                    .frame(minWidth: 52, minHeight: 44)
            }
        }
        HStack(spacing: 10) {
            if let next = nextExerciseNeedingWork {
                primaryButton(Tr.f("Next: %@", next.name), icon: "arrow.right", tint: color) {
                    Haptics.light()
                    vm.focusExercise(exerciseId: next.id)
                }
            } else {
                Spacer(minLength: 0)
            }
            addExerciseButton
        }
    }

    private var addExerciseButton: some View {
        Button(action: onAddExercise) {
            Image(systemName: "plus")
                .font(.pulse(size: 20, weight: .bold))
                .foregroundColor(Pulse.energy)
                .frame(width: 60, height: 60)
                .background(Pulse.energy.opacity(0.12))
                .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel("Add exercise")
    }

    // MARK: Finish

    @ViewBuilder
    private var finishContent: some View {
        CoachLineView(vm: vm)
        HStack(spacing: 10) {
            primaryButton(Tr.t("Finish workout"), icon: "checkmark.circle.fill", tint: Pulse.positive) {
                onFinish()
            }
            addExerciseButton
        }
    }
}

// MARK: - Live top-bar pieces

/// Elapsed session time. `tick` is the view's 1 Hz counter so the label refreshes.
struct LiveElapsedLabel: View {
    var vm: TrainViewModel

    /// Only this label ticks (once a second). The whole workout screen no longer redraws with it.
    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            HStack(spacing: 5) {
                if !vm.isSessionPaused {
                    Circle().fill(Pulse.positive).frame(width: 7, height: 7).modifier(PulseModifier())
                }
                Text(vm.sessionDurationFormatted)
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(vm.isSessionPaused ? Pulse.textSecondary : Pulse.textPrimary)
            }
        }
    }
}

/// "3/8" with a tiny set-progress ring; opens the exercises sheet.
struct ExerciseCounterChip: View {
    var vm: TrainViewModel
    var visible: [ExerciseDefinition]
    var activeId: String?
    var action: () -> Void

    private var progress: Double {
        let total = visible.reduce(0) { $0 + (vm.exerciseStates[$1.id]?.sets.count ?? $1.sets) }
        let done = visible.reduce(0) { $0 + (vm.exerciseStates[$1.id]?.completedSetsCount ?? 0) }
        return total > 0 ? Double(done) / Double(total) : 0
    }

    var body: some View {
        let index = LiveProgress.position(vm: vm, visible: visible, activeId: activeId)
        Button(action: action) {
            HStack(spacing: 6) {
                ZStack {
                    Circle().stroke(Pulse.ink.opacity(0.12), lineWidth: 2.5)
                    Circle().trim(from: 0, to: progress)
                        .stroke(vm.selectedDayColor, style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
                        .rotationEffect(.degrees(-90))
                }
                .frame(width: 16, height: 16)
                Text(verbatim: "\(index)/\(visible.count)")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                Image(systemName: "chevron.down")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 10)
            .frame(minHeight: 44)
            .contentShape(Rectangle())

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(.plain)
        .accessibilityLabel(Tr.f("Exercise %d of %d", index, visible.count))
        .accessibilityHint(Tr.t("Show all exercises"))
    }
}

/// Live heart rate with its unit ("♥ 128 bpm") from the watch / chest strap.
/// Shows a dash when there is no signal, so "no data" is distinguishable from "not shown".
struct LiveHeartRateLabel: View {
    var hr: LiveHRManager = .shared

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: "heart.fill")
                .font(.pulse(.caption))
                .foregroundColor(hr.currentBPM == nil ? Pulse.textTertiary : Pulse.vitals)
            if let bpm = hr.currentBPM {
                Text(verbatim: "\(bpm)")
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                Text(verbatim: Tr.t("bpm"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                if let zone = hr.currentZone {
                    Circle().fill(zone.color).frame(width: 8, height: 8)
                    Text(verbatim: zone.shortName)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }
            } else {
                Text(verbatim: "--")
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textTertiary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(hr.currentBPM.map { Tr.f("Heart rate %d bpm", $0) } ?? Tr.t("Heart rate unavailable"))
    }
}

/// Five small blocks Z1…Z5, the current one lit, with "♥ 128" next to it. Hidden without a heart-rate signal.
struct LiveZoneBar: View {
    var hr: LiveHRManager = .shared

    var body: some View {
        if let bpm = hr.currentBPM, let zone = hr.currentZone {
            HStack(spacing: 6) {
                HStack(spacing: 3) {
                    ForEach(LiveHRManager.HRZone.allCases, id: \.rawValue) { z in
                        RoundedRectangle(cornerRadius: 3)
                            .fill(z == zone ? z.color : z.color.opacity(0.22))
                            .frame(height: z == zone ? 10 : 6)
                    }
                }
                Text(verbatim: "♥ \(bpm) · \(zone.shortName)")
                    .font(.pulse(size: 13, weight: .semibold)).monospacedDigit()
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize()
            }
            .frame(height: 14)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: zone.displayName + ", \(bpm)"))
        }
    }
}

// MARK: - Pre-session slim row (muscle names translated)

struct PulseSlimExerciseRow: View {
    let number: Int
    let exercise: ExerciseDefinition
    let color: Color
    var lastText: String? = nil
    let onTap: () -> Void

    /// Məşq C list: number · name + plan line · last result on the right (the one number that matters before you start).
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Text("\(number)")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(color)
                    .frame(width: 36, height: 36)
                    .background(color.opacity(0.15))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: Tr.exercise(exercise.name))
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1)
                    Text(verbatim: "\(exercise.sets) × \(exercise.repRange.display) · \(MuscleNames.display(exercise.muscleGroup))")
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 8)
                if let lastText {
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(Tr.t("Last time"))
                            .font(.pulse(size: 12))
                            .foregroundColor(Pulse.textTertiary)
                        Text(verbatim: lastText)
                            .font(.pulse(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .lineLimit(1).minimumScaleFactor(0.7)
                    }
                }
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 12, weight: .bold))
                    .foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 64)
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Tr.exercise(exercise.name))
    }
}

/// One source of truth for "where am I" in a live workout, so the counter shows real progress
/// (exercises finished) and "Then:" names the exercise that really comes next.
enum LiveProgress {
    /// Finished exercises, plus the current one while it is still open. Never jumps to 13/13
    /// just because the last exercise in the list was opened first.
    @MainActor static func position(vm: TrainViewModel, visible: [ExerciseDefinition], activeId: String?) -> Int {
        let done = visible.filter { vm.exerciseStates[$0.id]?.allSetsCompleted == true }.count
        let activeOpen = visible.contains { $0.id == activeId && vm.exerciseStates[$0.id]?.allSetsCompleted != true }
        return min(max(1, done + (activeOpen ? 1 : 0)), max(1, visible.count))
    }

    /// First unfinished exercise AFTER the active one in list order; if none, the first unfinished before it.
    @MainActor static func next(vm: TrainViewModel, visible: [ExerciseDefinition], activeId: String?) -> ExerciseDefinition? {
        let open = { (e: ExerciseDefinition) in e.id != activeId && vm.exerciseStates[e.id]?.allSetsCompleted != true }
        if let i = visible.firstIndex(where: { $0.id == activeId }) {
            if let after = visible[(i + 1)...].first(where: open) { return after }
            return visible[..<i].first(where: open)
        }
        return visible.first(where: open)
    }
}
