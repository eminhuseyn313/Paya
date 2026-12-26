import SwiftUI

// MARK: - Number Pad
// Custom in-app numeric keypad for logging weight and reps.
// Slides up from the bottom, has quick-adjust chips, and auto-advances fields.

struct NumberPadSheet: View {

    enum Field { case weight, reps, repsRight }

    @Environment(AppState.self) private var appState
    @Binding var isPresented: Bool
    @Binding var weight: Double
    @Binding var reps: Int
    /// One-sided exercises: the right-side reps (`reps` is then the LEFT side). nil for two-sided work.
    var repsRight: Binding<Int>? = nil

    var setNumber: Int
    var totalSets: Int
    var exerciseName: String
    var sessionColor: Color
    var measurement: ExerciseMeasurement = .weightedReps
    /// What the weight means (per hand, total on bar ...). nil = plain number.
    var loadProfile: LoadProfile? = nil
    var previousWeight: Double?
    var previousReps: Int?

    var onComplete: () -> Void

    @State private var activeField: Field = .weight
    @State private var weightText: String = ""
    @State private var repsText: String = ""
    @State private var repsRightText: String = ""
    @State private var showPlateCalculator = false
    /// Barbell: type the plates on ONE side; the total (bar + 2 x plates) is worked out for you.
    @State private var perSideMode = false
    @AppStorage("plateCalculator_barWeight") private var storedBar: Double = PlateCalculator.BarWeight.olympic.rawValue

    private var useLbs: Bool { appState.profile.prefersLbs }
    private var weightUnit: String { WeightUnit.label(useLbs) }
    private func toDisplay(_ kg: Double) -> Double { WeightUnit.display(kg, useLbs: useLbs) }
    private func toKg(_ display: Double) -> Double { WeightUnit.kg(fromDisplay: display, useLbs: useLbs) }

    private var hasRight: Bool { repsRight != nil }
    /// Bar (or sled) weight in the user's unit, from the plate calculator's remembered choice.
    private var barDisplay: Double {
        (PlateCalculator.BarWeight(rawValue: storedBar) ?? .olympic).weight(useLbs: useLbs)
    }
    /// Barbell / smith / plate-loaded: offer "plates per side".
    private var offersPerSide: Bool {
        guard measurement.showsWeightField, let p = loadProfile else { return false }
        return p.entry == .totalOnBar || p.entry == .plates
    }
    private var weightHint: String? {
        guard measurement.showsWeightField, let p = loadProfile else { return nil }
        return LoadHintText.short(for: p, cable: ExerciseSetupStore.pulley(for: exerciseName))
    }
    private var padHeight: CGFloat { 560 + (offersPerSide ? 60 : 0) + (weightHint != nil ? 24 : 0) }

    private var repsLabel: String {
        if hasRight { return Tr.t("LEFT") }
        return measurement == .timed ? "DURATION" : "REPS"
    }
    private var repsUnit: String {
        measurement == .timed ? "sec" : ""
    }

    var body: some View {
        VStack(spacing: 0) {

            // MARK: Header
            VStack(spacing: 4) {
                HStack {
                    // 44pt is the empirically-measured minimum for reliable
                    // single-tap accuracy (Parhi, Karlson & Bederson,
                    // MobileHCI'06) — these were 28pt, well under that, and
                    // this sheet is exactly the "sweaty, glance-and-tap"
                    // context that threshold matters most for.
                    Button {
                        isPresented = false
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.title2)
                            .foregroundColor(Pulse.textTertiary)
                            .frame(width: 44, height: 44)
                    }
                    Spacer()
                    Text("Set \(setNumber) of \(totalSets)")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                    Spacer()
                    if measurement.showsWeightField {
                        Button {
                            showPlateCalculator = true
                        } label: {
                            Image(systemName: "square.stack.3d.up.fill")
                                .font(.title3)
                                .foregroundColor(sessionColor)
                                .frame(width: 44, height: 44)
                        }
                    } else {
                        Color.clear.frame(width: 44, height: 44)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Text(exerciseName)
                    .font(.pulse(size: 15, weight: .semibold))
                    .lineLimit(1)
                    .padding(.bottom, 8)
            }
            .background(Pulse.surfaceFallback)

            // MARK: Active field display
            HStack(spacing: 12) {
                if measurement.showsWeightField {
                    ValueDisplay(
                        label: perSideMode ? Tr.t("PER SIDE") : "WEIGHT",
                        unit: weightUnit,
                        value: weightText,
                        isActive: activeField == .weight,
                        sessionColor: sessionColor,
                        previousText: previousWeight.map { "prev \(formatWeight(toDisplay($0))) \(weightUnit)" }
                    ) {
                        activeField = .weight
                    }
                }

                ValueDisplay(
                    label: repsLabel,
                    unit: repsUnit,
                    value: repsText,
                    isActive: activeField == .reps,
                    sessionColor: sessionColor,
                    previousText: previousReps.map { measurement == .timed ? "prev \($0)s" : "prev \($0) reps" }
                ) {
                    activeField = .reps
                }

                if hasRight {
                    ValueDisplay(
                        label: Tr.t("RIGHT"),
                        unit: repsUnit,
                        value: repsRightText,
                        isActive: activeField == .repsRight,
                        sessionColor: sessionColor,
                        previousText: nil
                    ) {
                        activeField = .repsRight
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 14)
            .padding(.bottom, (offersPerSide || weightHint != nil) ? 6 : 14)
            .background(Pulse.surfaceFallback)

            // What the number means, and (barbell) the bar + plates helper.
            if offersPerSide || weightHint != nil {
                VStack(spacing: 8) {
                    if offersPerSide {
                        HStack(spacing: 8) {
                            modeChip(Tr.t("Total on bar"), selected: !perSideMode) { setPerSide(false) }
                            modeChip(Tr.t("Plates per side"), selected: perSideMode) { setPerSide(true) }
                        }
                    }
                    if perSideMode {
                        Text(Tr.f("Bar %@ + 2 × %@ = %@ %@ total",
                                  WeightUnit.text(barDisplay), weightText.isEmpty ? "0" : weightText,
                                  WeightUnit.text(toDisplay(weight)), weightUnit))
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    } else if let hint = weightHint {
                        Text(verbatim: "\(weightUnit) · \(hint)")
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
                .background(Pulse.surfaceFallback)
            }

            // MARK: Quick-adjust chips
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    if activeField == .weight {
                        if useLbs {
                            QuickChip(text: "−10", color: Pulse.textSecondary) { adjustWeight(-10) }
                            QuickChip(text: "−5", color: Pulse.textSecondary) { adjustWeight(-5) }
                            QuickChip(text: "−2.5", color: Pulse.textSecondary) { adjustWeight(-2.5) }
                            QuickChip(text: "+2.5", color: sessionColor) { adjustWeight(+2.5) }
                            QuickChip(text: "+5", color: sessionColor) { adjustWeight(+5) }
                            QuickChip(text: "+10", color: sessionColor) { adjustWeight(+10) }
                        } else {
                            QuickChip(text: "−5", color: Pulse.textSecondary) { adjustWeight(-5) }
                            QuickChip(text: "−2.5", color: Pulse.textSecondary) { adjustWeight(-2.5) }
                            QuickChip(text: "−1.25", color: Pulse.textSecondary) { adjustWeight(-1.25) }
                            QuickChip(text: "−0.5", color: Pulse.textSecondary) { adjustWeight(-0.5) }
                            QuickChip(text: "+0.5", color: sessionColor) { adjustWeight(+0.5) }
                            QuickChip(text: "+1.25", color: sessionColor) { adjustWeight(+1.25) }
                            QuickChip(text: "+2.5", color: sessionColor) { adjustWeight(+2.5) }
                            QuickChip(text: "+5", color: sessionColor) { adjustWeight(+5) }
                        }
                    } else if measurement == .timed {
                        QuickChip(text: "−15", color: Pulse.textSecondary) { adjustReps(-15) }
                        QuickChip(text: "−5", color: Pulse.textSecondary) { adjustReps(-5) }
                        QuickChip(text: "+5", color: sessionColor) { adjustReps(+5) }
                        QuickChip(text: "+10", color: sessionColor) { adjustReps(+10) }
                        QuickChip(text: "+15", color: sessionColor) { adjustReps(+15) }
                        QuickChip(text: "+30", color: sessionColor) { adjustReps(+30) }
                    } else {
                        QuickChip(text: "−5", color: Pulse.textSecondary) { adjustReps(-5) }
                        QuickChip(text: "−1", color: Pulse.textSecondary) { adjustReps(-1) }
                        QuickChip(text: "+1", color: sessionColor) { adjustReps(+1) }
                        QuickChip(text: "+2", color: sessionColor) { adjustReps(+2) }
                        QuickChip(text: "+5", color: sessionColor) { adjustReps(+5) }
                    }
                }
                .padding(.horizontal, 16)
            }
            .padding(.vertical, 10)
            .background(Pulse.surfaceElevatedFallback)

            // MARK: Numeric keypad
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    KeypadButton(text: "1") { tap("1") }
                    KeypadButton(text: "2") { tap("2") }
                    KeypadButton(text: "3") { tap("3") }
                }
                HStack(spacing: 8) {
                    KeypadButton(text: "4") { tap("4") }
                    KeypadButton(text: "5") { tap("5") }
                    KeypadButton(text: "6") { tap("6") }
                }
                HStack(spacing: 8) {
                    KeypadButton(text: "7") { tap("7") }
                    KeypadButton(text: "8") { tap("8") }
                    KeypadButton(text: "9") { tap("9") }
                }
                HStack(spacing: 8) {
                    if activeField == .weight {
                        KeypadButton(text: ".") { tap(".") }
                    } else {
                        KeypadButton(text: "0", isWide: false) { tap("0") }
                    }
                    if activeField == .weight {
                        KeypadButton(text: "0") { tap("0") }
                    } else {
                        KeypadButton(text: "", systemImage: "delete.left") { backspace() }
                    }
                    KeypadButton(text: "", systemImage: activeField == .weight ? "delete.left" : "checkmark", isPrimary: activeField != .weight, sessionColor: sessionColor) {
                        if activeField == .weight {
                            backspace()
                        } else {
                            advanceOrCommit()
                        }
                    }
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 12)
            .background(Pulse.surfaceFallback)

            // MARK: Action buttons
            HStack(spacing: 10) {
                if activeField == .weight {
                    Button {
                        activeField = .reps
                        Haptics.light()
                    } label: {
                        HStack {
                            Text(hasRight ? Tr.t("Next: Left reps") : Tr.t("Next: Reps"))
                                .font(.pulse(.headline))
                            Image(systemName: "arrow.right")
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .frame(minHeight: 44)
                        .background(sessionColor)
                        .foregroundColor(Pulse.onFill)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                } else {
                    if measurement.showsWeightField || activeField == .repsRight {
                        Button {
                            activeField = (activeField == .repsRight) ? .reps : .weight
                            Haptics.light()
                        } label: {
                            Image(systemName: "arrow.left")
                                .font(.pulse(.headline))
                                .frame(width: 60)
                                .padding(.vertical, 16)
                                .frame(minHeight: 44)
                                .background(Pulse.surfaceElevatedFallback)
                                .foregroundColor(Pulse.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 14))
                        }
                    }

                    Button {
                        advanceOrCommit()
                    } label: {
                        HStack {
                            Image(systemName: activeField == .reps && hasRight ? "arrow.right" : "checkmark.circle.fill")
                            Text(activeField == .reps && hasRight ? Tr.t("Next: Right reps") : Tr.t("Log Set"))
                                .font(.pulse(.headline))
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 16)
                        .frame(minHeight: 44)
                        .background(Pulse.positive)
                        .foregroundColor(Pulse.onFill)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Pulse.surfaceFallback)
        }
        .background(Pulse.surfaceFallback)
        .presentationDetents([.height(padHeight)])
        .presentationDragIndicator(.visible)
        .presentationCornerRadius(24)
        .onAppear {
            weightText = formatWeight(toDisplay(weight))
            repsText = "\(reps)"
            repsRightText = "\(repsRight?.wrappedValue ?? 0)"
            if !measurement.showsWeightField { activeField = .reps }
        }
        .sheet(isPresented: $showPlateCalculator) {
            PlateCalculatorView(targetWeightKg: weight, sessionColor: sessionColor)
        }
    }

    // MARK: - Logic

    private func tap(_ digit: String) {
        Haptics.light()

        switch activeField {
        case .weight:
            if digit == "." && weightText.contains(".") { return }
            if weightText == "0" && digit != "." { weightText = digit }
            else { weightText += digit }
            applyWeightText()
        case .reps:
            if digit == "." { return }
            if repsText == "0" { repsText = digit }
            else { repsText += digit }
            if let v = Int(repsText) { reps = v }
        case .repsRight:
            if digit == "." { return }
            if repsRightText == "0" { repsRightText = digit }
            else { repsRightText += digit }
            if let v = Int(repsRightText) { repsRight?.wrappedValue = v }
        }
    }

    private func backspace() {
        Haptics.light()

        switch activeField {
        case .weight:
            if !weightText.isEmpty { weightText.removeLast() }
            if weightText.isEmpty { weightText = "0" }
            applyWeightText()
        case .reps:
            if !repsText.isEmpty { repsText.removeLast() }
            if repsText.isEmpty { repsText = "0" }
            reps = Int(repsText) ?? 0
        case .repsRight:
            if !repsRightText.isEmpty { repsRightText.removeLast() }
            if repsRightText.isEmpty { repsRightText = "0" }
            repsRight?.wrappedValue = Int(repsRightText) ?? 0
        }
    }

    /// The typed number is either the total weight or (barbell) the plates on one side.
    private func applyWeightText() {
        let v = Double(weightText) ?? 0
        weight = perSideMode ? toKg(barDisplay + 2 * v) : toKg(v)
    }

    private func setPerSide(_ on: Bool) {
        guard on != perSideMode else { return }
        perSideMode = on
        // Re-express the SAME weight in the new way of typing it.
        let total = toDisplay(weight)
        weightText = on ? formatWeight(PlateMath.platesPerSide(total: total, bar: barDisplay)) : formatWeight(total)
        Haptics.light()
    }

    private func adjustWeight(_ delta: Double) {
        Haptics.light()
        if perSideMode {
            let cur = max(0, (Double(weightText) ?? 0) + delta)
            weightText = formatWeight(cur)
            applyWeightText()
            return
        }
        let displayVal = max(0, toDisplay(weight) + delta)
        weight = toKg(displayVal)
        weightText = formatWeight(displayVal)
    }

    private func adjustReps(_ delta: Int) {
        Haptics.light()
        if activeField == .repsRight, let right = repsRight {
            let newVal = max(0, right.wrappedValue + delta)
            right.wrappedValue = newVal
            repsRightText = "\(newVal)"
            return
        }
        let newVal = max(0, reps + delta)
        reps = newVal
        repsText = "\(newVal)"
    }

    /// Left reps -> right reps -> log. Two-sided exercises log straight away.
    private func advanceOrCommit() {
        if activeField == .reps, hasRight {
            activeField = .repsRight
            Haptics.light()
        } else {
            commit()
        }
    }

    private func commit() {
        Haptics.success()
        onComplete()
        isPresented = false
    }

    private func modeChip(_ title: String, selected: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: title)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(selected ? Pulse.textPrimary : Pulse.textSecondary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(selected ? sessionColor.opacity(0.24) : sessionColor.opacity(0.08))
                .clipShape(Capsule())
                .contentShape(Capsule())
        }
        .buttonStyle(PulsePress())
    }

    private func formatWeight(_ value: Double) -> String { WeightUnit.text(value) }
}

// MARK: - Value Display

struct ValueDisplay: View {
    var label: String
    var unit: String
    var value: String
    var isActive: Bool
    var sessionColor: Color
    var previousText: String?
    var onTap: () -> Void

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text(label)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(isActive ? sessionColor : Pulse.textSecondary)
                    Spacer()
                    if isActive {
                        Circle()
                            .fill(sessionColor)
                            .frame(width: 6, height: 6)
                    }
                }
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(value.isEmpty ? "0" : value)
                        .font(.pulse(size: 28, weight: .bold))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    if !unit.isEmpty {
                        Text(unit)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Text(previousText ?? " ")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(12)
            .background(Pulse.surfaceElevatedFallback)
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(
                RoundedRectangle(cornerRadius: 12)
                    .stroke(isActive ? sessionColor : Color.clear, lineWidth: 2)
            )
        }
        .buttonStyle(PulsePress())
    }
}

// MARK: - Quick Chip

struct QuickChip: View {
    var text: String
    var color: Color
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(text)
                .font(.pulse(size: 14, weight: .bold))
                .foregroundColor(Pulse.text(on: color))
                .padding(.horizontal, 14)
                // These get tapped repeatedly in a row (e.g. "+2.5" three
                // times to dial in a weight) — exactly the sequential-tap
                // case the research flags as needing the larger ~45pt/9.6mm
                // minimum, not just the 44pt single-tap one.
                .frame(minHeight: 45)
                .background(color.opacity(0.12))
                .clipShape(Capsule())
        }
        .buttonStyle(PulsePress())
    }
}

// MARK: - Keypad Button

struct KeypadButton: View {
    var text: String
    var systemImage: String? = nil
    var isWide: Bool = false
    var isPrimary: Bool = false
    var sessionColor: Color = .accentColor
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(isPrimary
                        ? sessionColor
                        : Pulse.surfaceElevatedFallback)
                    .frame(height: 54)
                if let img = systemImage {
                    Image(systemName: img)
                        .font(.pulse(size: 22, weight: .medium))
                        .foregroundColor(isPrimary ? Pulse.onFill : .primary)
                } else {
                    Text(text)
                        .font(.pulse(size: 26, weight: .medium))
                        .foregroundColor(isPrimary ? Pulse.onFill : .primary)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .buttonStyle(PulsePress())
    }
}
