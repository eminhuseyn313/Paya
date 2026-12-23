import SwiftUI
import Combine
import WatchKit

// MARK: - Root

struct ContentView: View {
    @State private var workout = WorkoutManager.shared
    @State private var wc = WatchConnectivityManager.shared
    @State private var intervalsKeepAlive = IntervalsKeepAlive.shared
    @State private var selectedPage = 0

    var body: some View {
        Group {
            if workout.isActive && !intervalsKeepAlive.isRunning {
                ActiveWorkoutView()
            } else if !workout.isActive, let summary = workout.lastSummary {
                SummaryView(summary: summary)
            } else {
                TabView(selection: $selectedPage) {
                    TodayView(onStartPlannedWorkout: { selectedPage = 1 })
                        .tag(0)
                    TodayRingsGlanceView()
                        .tag(8)
                    StartWorkoutView()
                        .tag(1)
                    ReadinessGlanceView()
                        .tag(2)
                    if !wc.meds.isEmpty {
                        MedsView()
                            .tag(3)
                    }
                    WaterView()
                        .tag(4)
                    QuickLogView()
                        .tag(5)
                    BreathworkView()
                        .tag(6)
                    HRVCheckView()
                        .tag(11)
                    QuickCheckInView()
                        .tag(7)
                    IntervalsView()
                        .tag(9)
                    SmartAlarmView()
                        .tag(10)
                }
                // Digital Crown moves between screens (Apple's recommended
                // watchOS navigation); the active-workout pager stays
                // horizontal because the Crown edits weight/reps there.
                .tabViewStyle(.verticalPage)
            }
        }
        .background(WatchPulse.canvas)
        .overlay { if let msg = wc.flareAlertBanner { FlareAlertView(message: msg) } }
        .onReceive(NotificationCenter.default.publisher(for: StressBreathNudge.openBreathe)) { _ in selectedPage = 6 }   // Noop D12 "Now"
        .onChange(of: wc.flareAlertBanner) { _, msg in
            if msg != nil { WKInterfaceDevice.current().play(.notification) }
        }
        .onAppear {
            WatchConnectivityManager.shared.activate()
            WorkoutManager.shared.recoverIfNeeded()
            // Morning check-in: before noon, if not done today, open the 3-tap check-in first.
            let hour = Calendar.current.component(.hour, from: Date())
            let done = (UserDefaults.standard.object(forKey: "morningCheckInDone") as? Date).map { Calendar.current.isDateInToday($0) } ?? false
            if (5..<12).contains(hour), !done { selectedPage = 7 }
        }
    }
}

// MARK: - Helpers

private func clock(_ t: TimeInterval) -> String {
    let s = max(0, Int(t))
    return s >= 3600
        ? String(format: "%d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
        : String(format: "%d:%02d", s / 60, s % 60)
}

private func kindTint(for kind: WorkoutManager.Kind) -> Color {
    switch kind {
    case .strength: return WatchPulse.ai
    case .run: return WatchPulse.positive
    case .walk: return WatchPulse.hydration
    case .cycle: return WatchPulse.energy
    case .hiit: return WatchPulse.vitals
    case .other: return WatchPulse.recovery
    }
}

/// HR zone from the user's max HR (same 50/60/70/80/90 % bands as the phone).
private func hrZone(_ bpm: Int?, maxHR: Int?) -> (n: Int, color: Color)? {
    guard let bpm, let maxHR, maxHR > 0 else { return nil }
    switch Double(bpm) / Double(maxHR) {
    case 0.90...: return (5, WatchPulse.vitals)
    case 0.80..<0.90: return (4, WatchPulse.energy)
    case 0.70..<0.80: return (3, WatchPulse.warning)
    case 0.60..<0.70: return (2, WatchPulse.positive)
    case 0.50..<0.60: return (1, WatchPulse.hydration)
    default: return nil
    }
}

// MARK: - Today (briefing + flare)

private func flareColor(_ level: String) -> Color {
    switch level {
    case "low": return WatchPulse.positive
    case "moderate": return WatchPulse.warning
    case "elevated": return WatchPulse.warning
    case "high": return WatchPulse.energy
    default: return WatchPulse.textTertiary
    }
}

struct TodayView: View {
    @State private var wc = WatchConnectivityManager.shared
    @State private var offline = OfflineSessionManager.shared
    let onStartPlannedWorkout: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("TODAY")
                    .font(.pulse(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .tracking(1)

                if !wc.briefing.isEmpty {
                    Text(wc.briefing)
                        .font(.pulse(size: 14, weight: .semibold, design: .rounded))
                        .foregroundColor(WatchPulse.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    VStack(alignment: .leading, spacing: 6) {
                        Image(systemName: "iphone.and.arrow.forward")
                            .font(.pulse(size: 22, weight: .semibold))
                            .foregroundColor(WatchPulse.recovery)
                        Text("Your daily briefing appears here once Paya has today's data.")
                            .font(.pulse(size: 13))
                            .foregroundColor(WatchPulse.textSecondary)
                        Text("Open Paya on your iPhone to sync.")
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(WatchPulse.textPrimary)
                    }
                }

                if let score = wc.phoneReadinessScore {
                    let st = WatchState.recovery(Double(score))
                    chip(st.icon, "\(String(localized: "Recovery")) \(score) · \(st.label)\(readinessAgeSuffix)", st.color)
                    if let sentence = st.sentence {
                        Text(sentence)
                            .font(.pulse(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(WatchPulse.textPrimary)
                    }
                }
                if wc.sleepHours > 0 || wc.hrvMs > 0 || wc.restingHR > 0 {
                    HStack(spacing: 10) {
                        if wc.sleepHours > 0 { vital("moon.fill", String(format: "%.1fh", wc.sleepHours), "Sleep", WatchPulse.ai) }
                        if wc.hrvMs > 0 { vital("waveform.path.ecg", "\(Int(wc.hrvMs.rounded()))", "HRV ms", WatchPulse.recovery) }
                        if wc.restingHR > 0 { vital("heart.fill", "\(wc.restingHR)", "Rest HR", WatchPulse.vitals) }
                    }
                }
                if !wc.flareLevel.isEmpty {
                    chip("exclamationmark.triangle.fill",
                         "Flare risk: \(wc.flareLevel.capitalized)\(wc.flareWorsening ? " · rising" : "")",
                         flareColor(wc.flareLevel))
                }
                if offline.hasPlan {
                    chip("list.bullet.clipboard", "\(offline.dayName) · \(offline.plan.count) exercises", WatchPulse.ai)

                    Button(action: onStartPlannedWorkout) {
                        Label("Start planned workout", systemImage: "play.fill")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(WatchPulse.positive)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
        }
    }

    /// " · 9h ago" once the score pushed from the iPhone is more than 6 hours old,
    /// so an old number is never presented as today's.
    private var readinessAgeSuffix: String {
        guard let ts = wc.phoneReadinessTimestamp else { return "" }
        let hours = Int(Date().timeIntervalSince(ts) / 3600)
        return hours >= 6 ? " · \(hours)h ago" : ""
    }

    private func vital(_ symbol: String, _ value: String, _ label: String, _ color: Color) -> some View {
        VStack(spacing: 1) {
            Image(systemName: symbol).font(.pulse(size: 13)).foregroundColor(color)
            Text(value).font(.pulse(size: 15, weight: .bold, design: .rounded)).monospacedDigit()
            Text(label).font(.pulse(size: 13)).foregroundColor(WatchPulse.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func chip(_ symbol: String, _ text: String, _ color: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: symbol).font(.pulse(size: 13, weight: .semibold)).foregroundColor(color)
            Text(text).font(.pulse(size: 13, weight: .semibold, design: .rounded)).foregroundColor(WatchPulse.text(on: color)).lineLimit(2)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(RoundedRectangle(cornerRadius: 12).fill(color.opacity(0.16)))
    }
}

// MARK: - Pre-workout check (shown before a Paya session starts)

private struct PreWorkoutCheckView: View {
    @State private var wc = WatchConnectivityManager.shared
    let onStart: () -> Void

    private var headline: String {
        guard let score = wc.phoneReadinessScore else { return String(localized: "No recovery score yet") }
        return "\(String(localized: "Recovery")) \(score) · \(WatchState.recovery(Double(score)).label)"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 8) {
                Text("BEFORE YOU START")
                    .font(.pulse(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .tracking(1)
                Text(headline)
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)

                if let rec = wc.phoneReadinessRecommendation, !rec.isEmpty {
                    Text(rec)
                        .font(.pulse(size: 13))
                        .foregroundColor(WatchPulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else if wc.phoneReadinessScore == nil {
                    Text("Wear your watch overnight so Paya can score your recovery.")
                        .font(.pulse(size: 13))
                        .foregroundColor(WatchPulse.textSecondary)
                }

                if !wc.flareLevel.isEmpty {
                    HStack(spacing: 6) {
                        Circle().fill(flareColor(wc.flareLevel)).frame(width: 8, height: 8)
                        Text("Flare risk \(wc.flareLevel)\(wc.flareWorsening ? " · rising" : "")")
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(WatchPulse.textPrimary)
                    }
                }

                Button(action: onStart) {
                    Text("Start workout")
                        .font(.pulse(size: 15, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchPulse.recovery)
            }
            .padding(.horizontal, 6)
        }
    }
}

// MARK: - Flare early-warning banner

private struct FlareAlertView: View {
    @State private var wc = WatchConnectivityManager.shared
    let message: String

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .font(.pulse(size: 22))
                    .foregroundColor(WatchPulse.warning)
                Text("Flare risk rising")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                Text(message)
                    .font(.pulse(size: 13))
                    .foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
                Button("Log a symptom") { wc.logSymptomFromAlert() }
                    .buttonStyle(.borderedProminent)
                    .tint(WatchPulse.warning)
                Button("Dismiss") { wc.flareAlertBanner = nil }
                    .buttonStyle(.bordered)
            }
            .padding(.horizontal, 6)
        }
        .background(WatchPulse.canvas)
    }
}

// MARK: - Quick log (weight + saved meals)

struct QuickLogView: View {
    @State private var wc = WatchConnectivityManager.shared
    @State private var weight: Double = 70
    @State private var weightSent = false
    @State private var loggedMeal: String?

    private var lbs: Bool { wc.prefersLbs }

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("QUICK LOG")
                    .font(.pulse(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .tracking(1)

                // Weight — turn the Crown, then Save.
                VStack(spacing: 4) {
                    HStack(alignment: .firstTextBaseline, spacing: 3) {
                        Text(String(format: "%.1f", weight))
                            .font(.pulse(size: 26, weight: .bold, design: .rounded))
                            .monospacedDigit()
                        Text(lbs ? "lb" : "kg").font(.pulse(size: 13)).foregroundColor(WatchPulse.textSecondary)
                    }
                    Button {
                        WKInterfaceDevice.current().play(.success)
                        wc.logWeight(kg: lbs ? weight / 2.20462262 : weight)
                        weightSent = true
                        Task { try? await Task.sleep(for: .seconds(2)); weightSent = false }
                    } label: {
                        Text(weightSent ? String(localized: "✓ Saved") : String(localized: "Save weight"))
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .frame(maxWidth: .infinity, minHeight: 34)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(weightSent ? WatchPulse.positive : WatchPulse.recovery)
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12).fill(WatchPulse.surface))
                .focusable()
                .digitalCrownRotation($weight, from: lbs ? 60 : 30, through: lbs ? 660 : 300, by: 0.1,
                                      sensitivity: .medium, isContinuous: false, isHapticFeedbackEnabled: true)
                .onAppear {
                    // Start from your last recorded weight, not a made-up number.
                    if wc.latestWeightKg > 0 { weight = (wc.latestWeightKg * (lbs ? 2.20462262 : 1) * 10).rounded() / 10 }
                }

                if wc.quickMeals.isEmpty {
                    Text("Save meals in Paya → Nutrition → Quick meals to log them here in one tap.")
                        .font(.pulse(size: 13))
                        .foregroundColor(WatchPulse.textSecondary)
                        .multilineTextAlignment(.center)
                } else {
                    ForEach(wc.quickMeals) { meal in
                        Button {
                            WKInterfaceDevice.current().play(.success)
                            wc.logMeal(meal.id)
                            loggedMeal = meal.id
                            Task { try? await Task.sleep(for: .seconds(2)); loggedMeal = nil }
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(meal.name).font(.pulse(size: 13, weight: .semibold, design: .rounded)).lineLimit(1)
                                    Text("\(meal.kcal) kcal · \(meal.protein) g protein")
                                        .font(.pulse(size: 13)).foregroundColor(WatchPulse.textSecondary)
                                }
                                Spacer(minLength: 0)
                                Image(systemName: loggedMeal == meal.id ? "checkmark.circle.fill" : "plus.circle.fill")
                                    .foregroundColor(loggedMeal == meal.id ? WatchPulse.positive : WatchPulse.energy)
                            }
                            .padding(.horizontal, 10)
                            .frame(maxWidth: .infinity, minHeight: 46)
                            .background(RoundedRectangle(cornerRadius: 12).fill(WatchPulse.surface))
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Medications (due today)

struct MedsView: View {
    @State private var wc = WatchConnectivityManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("MEDICATIONS")
                    .font(.pulse(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .tracking(1)
                ForEach(wc.meds) { med in
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(med.name)
                                .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                                .lineLimit(1)
                            if !med.dose.isEmpty {
                                Text(med.dose).font(.pulse(size: 13)).foregroundColor(WatchPulse.textSecondary).lineLimit(1)
                            }
                        }
                        Spacer(minLength: 0)
                        if med.taken {
                            Image(systemName: "checkmark.circle.fill").foregroundColor(WatchPulse.positive)
                        } else {
                            Button("Taken") {
                                WKInterfaceDevice.current().play(.success)
                                wc.markMedTaken(med.id)
                            }
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .buttonStyle(.borderedProminent)
                            .tint(WatchPulse.hydration)
                            .frame(width: 74)
                        }
                    }
                    .padding(8)
                    .background(RoundedRectangle(cornerRadius: 12).fill(WatchPulse.surface))
                }
                Text("Logs to Paya. Follow your prescriber's instructions.")
                    .font(.pulse(size: 13))
                    .foregroundColor(WatchPulse.textTertiary)
                    .multilineTextAlignment(.center)
            }
            .padding(.horizontal, 4)
        }
    }
}

// MARK: - Start (idle)

private enum PendingStart: String, Identifiable { case phone, offline; var id: String { rawValue } }

struct StartWorkoutView: View {
    @State private var pendingStart: PendingStart?
    @State private var offline = OfflineSessionManager.shared
    @State private var wc = WatchConnectivityManager.shared
    @State private var workout = WorkoutManager.shared

    var body: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("WORKOUT")
                    .font(.pulse(size: 13, weight: .black, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .tracking(1)

                StartRow(symbol: "list.bullet.clipboard.fill",
                         title: String(localized: "Today's session"),
                         subtitle: sessionSubtitle,
                         tint: WatchPulse.recovery) {
                    pendingStart = .phone
                }

                if let rec = offline.recoverable, !workout.isActive {
                    StartRow(symbol: "arrow.triangle.2.circlepath",
                             title: String(localized: "Unfinished workout"),
                             subtitle: String(localized: "\(rec.logged.count) sets · tap to save to iPhone"),
                             tint: WatchPulse.warning) {
                        WKInterfaceDevice.current().play(.success)
                        offline.saveRecoverableToPhone()
                    }
                    StartRow(symbol: "trash", title: String(localized: "Discard it"), subtitle: nil, tint: WatchPulse.critical) {
                        offline.discardRecoverable()
                    }
                }

                if offline.hasPlan {
                    StartRow(symbol: "iphone.slash",
                             title: String(localized: "Plan · no phone"),
                             subtitle: String(localized: "\(offline.dayName) · \(offline.plan.count) exercises"),
                             tint: WatchPulse.positive) {
                        pendingStart = .offline
                    }
                }

                ForEach(WorkoutManager.Kind.allCases) { kind in
                    StartRow(symbol: kind.symbol, title: kind.title, subtitle: nil, tint: kindTint(for: kind)) {
                        WKInterfaceDevice.current().play(.start)
                        workout.start(kind, linked: false)
                    }
                }

                if let err = workout.errorMessage {
                    Text(err)
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(WatchPulse.warning)
                        .multilineTextAlignment(.center)
                }
            }
            .padding(.horizontal, 4)
        }
        .onAppear { wc.startResult = .idle }
        .sheet(item: $pendingStart) { mode in
            PreWorkoutCheckView {
                pendingStart = nil
                WKInterfaceDevice.current().play(.start)
                if mode == .phone { wc.requestStartSession() } else { offline.start() }
            }
        }
    }

    private var sessionSubtitle: String {
        switch wc.startResult {
        case .idle: return "Log sets with your iPhone"
        case .starting: return "Starting…"
        case .started: return "Started"
        case .needsPhone: return "Open Paya on iPhone → Train"
        }
    }
}

private struct StartRow: View {
    let symbol: String
    let title: String
    let subtitle: String?
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                ZStack {
                    Circle().fill(tint.opacity(0.22))
                    Image(systemName: symbol)
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(tint)
                }
                .frame(width: 34, height: 34)
                VStack(alignment: .leading, spacing: 1) {
                    Text(title)
                        .font(.pulse(size: 15, weight: .semibold, design: .rounded))
                        .foregroundColor(WatchPulse.textPrimary)
                    if let subtitle {
                        Text(subtitle)
                            .font(.pulse(size: 13))
                            .foregroundColor(WatchPulse.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 14).fill(WatchPulse.surface))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Active workout (pager: Controls | Metrics | Log)

struct ActiveWorkoutView: View {
    @State private var wc = WatchConnectivityManager.shared
    @State private var page = 1

    var body: some View {
        TabView(selection: $page) {
            ControlsPage().tag(0)
            MetricsPage().tag(1)
            if wc.sessionActive {
                LogSetPage().tag(2)
            }
        }
        .tabViewStyle(.page)
        .onAppear { page = wc.sessionActive ? 2 : 1 }
        .onChange(of: wc.sessionActive) { _, active in page = active ? 2 : 1 }
    }
}

// MARK: Controls

/// Pick 14 B "Şəbəkə" (Dec 23): End and Pause side by side on top, every switch as a tile in a
/// 2-column grid, one-line privacy note (tap for the full text), Clear examples at the bottom.
private struct ControlsPage: View {
    @State private var workout = WorkoutManager.shared
    @State private var wc = WatchConnectivityManager.shared
    @State private var confirmEnd = false

    @State private var detector = MotionSetDetector.shared
    @State private var motionSamples = ConfirmedMotionSampleStore.shared
    @State private var showNote = false
    @State private var showClearMotionSamples = false
    @State private var noteText = ""
    @State private var privacyExpanded = false

    private var offline: Bool { OfflineSessionManager.shared.isActive }
    private let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    private func onOff(_ on: Bool) -> String { on ? String(localized: "ON") : String(localized: "OFF") }

    var body: some View {
        ScrollView {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Button {
                    confirmEnd = true
                } label: {
                    iconLabel("xmark", String(localized: "End"))
                }
                .buttonStyle(.payaWatch(WatchPulse.critical, filled: false))
                Button {
                    workout.isPaused ? workout.resume() : workout.pause()
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    iconLabel(workout.isPaused ? "play.fill" : "pause.fill",
                              workout.isPaused ? String(localized: "Resume") : String(localized: "Pause"))
                }
                .buttonStyle(.payaWatch(WatchPulse.warning, filled: false))
            }
            Text(workout.kind.title + (workout.linkedToPhone ? " · " + String(localized: "synced with iPhone") : (offline ? " · " + String(localized: "saves to iPhone later") : "")))
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(WatchPulse.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.7)

            if workout.linkedToPhone || offline {
                LazyVGrid(columns: columns, spacing: 6) {
                    if wc.flareEnabled && !offline {
                        ControlTile(symbol: "exclamationmark.triangle.fill",
                                    title: String(localized: "Light day"),
                                    state: onOff(wc.isFlareDay),
                                    isOn: wc.isFlareDay,
                                    tint: WatchPulse.warning) {
                            wc.setFlareDay(!wc.isFlareDay)
                        }
                    }
                    if wc.sessionActive && wc.showsWeightField && !offline {
                        ControlTile(symbol: "flame.fill",
                                    title: String(localized: "Warm-up"),
                                    state: "+",
                                    tint: WatchPulse.energy,
                                    accessibilityText: String(localized: "Add warm-up sets")) {
                            WKInterfaceDevice.current().play(.click)
                            wc.requestWarmups()
                        }
                    }
                    if wc.sessionActive && !offline {
                        ControlTile(symbol: "mic.fill",
                                    title: String(localized: "Note"),
                                    tint: WatchPulse.hydration,
                                    accessibilityText: String(localized: "Add note")) {
                            noteText = ""
                            showNote = true
                        }
                    }
                    ControlTile(symbol: "metronome.fill",
                                title: String(localized: "Tempo"),
                                state: detector.tempoSeconds == 0 ? String(localized: "OFF") : String(localized: "\(detector.tempoSeconds) s"),
                                isOn: detector.tempoSeconds > 0,
                                tint: WatchPulse.positive,
                                accessibilityText: detector.tempoSeconds == 0 ? String(localized: "Tempo taps · off") : String(localized: "Tempo taps · \(detector.tempoSeconds) s")) {
                        let order = [0, 2, 3, 4]
                        let i = order.firstIndex(of: detector.tempoSeconds) ?? 0
                        detector.tempoSeconds = order[(i + 1) % order.count]
                        WKInterfaceDevice.current().play(.click)
                    }
                    ControlTile(symbol: "waveform.path",
                                title: String(localized: "Auto sets"),
                                state: onOff(detector.enabled) + " · " + String(localized: "beta"),
                                isOn: detector.enabled,
                                tint: WatchPulse.ai,
                                accessibilityText: String(localized: "Auto sets · beta")) {
                        detector.enabled.toggle()
                        if detector.enabled { detector.start() }
                    }
                    ControlTile(symbol: "waveform.path.ecg",
                                title: String(localized: "Examples · \(motionSamples.sampleCount)"),
                                state: onOff(motionSamples.isEnabled),
                                isOn: motionSamples.isEnabled,
                                tint: WatchPulse.recovery,
                                accessibilityText: String(localized: "Local motion examples · \(motionSamples.sampleCount)")) {
                        motionSamples.setEnabled(!motionSamples.isEnabled)
                    }
                }

                // One short line; tap shows the full privacy text (nothing dropped).
                Button { privacyExpanded.toggle() } label: {
                    Group {
                        if privacyExpanded {
                            Text("Confirmed rhythmic sets save compact features labeled with the selected exercise, on this Watch only. Correct the exercise before logging if needed. No raw movement or heart rate is saved.")
                        } else {
                            Text("On this Watch only · no raw data")
                        }
                    }
                    .font(.pulse(size: 13))
                    .foregroundColor(WatchPulse.textTertiary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)

                if motionSamples.sampleCount > 0 {
                    Button {
                        showClearMotionSamples = true
                    } label: {
                        iconLabel("trash", String(localized: "Clear local examples"))
                    }
                    .buttonStyle(.payaWatch(WatchPulse.critical, filled: false))
                }
            }
        }
        .padding(.horizontal, 6)
        }
        .sheet(isPresented: $showNote) {
            VStack(spacing: 8) {
                Text("Note for \(wc.exerciseName)")
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .lineLimit(1)
                TextField("Dictate or write…", text: $noteText)
                Button("Save note") {
                    let t = noteText.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty { wc.sendNote(t) }
                    showNote = false
                }
                .buttonStyle(.payaWatch(WatchPulse.hydration))
            }
            .padding(.horizontal, 6)
        }
        // End confirm as in the mock: question, red "End & Save", grey "Keep Going".
        .fullScreenCover(isPresented: $confirmEnd) {
            VStack(spacing: 8) {
                Spacer(minLength: 0)
                Text("End workout?")
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                Spacer(minLength: 4)
                Button("End & Save") {
                    confirmEnd = false
                    WKInterfaceDevice.current().play(.stop)
                    if workout.linkedToPhone || offline { wc.endSession() } else { workout.end() }
                }
                .buttonStyle(.payaWatch(WatchPulse.critical))
                Button("Keep Going") { confirmEnd = false }
                    .buttonStyle(.payaWatch(WatchPulse.textSecondary, filled: false))
            }
            .padding(.horizontal, 6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(WatchPulse.canvas)
        }
        .alert("Clear saved motion examples?", isPresented: $showClearMotionSamples) {
            Button("Clear Examples", role: .destructive) {
                motionSamples.clearAll()
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("This permanently deletes the compact examples stored on this Watch.")
        }
    }

    /// Icon + word; on a narrow watch (41 mm) or a long word the icon steps aside so the word is never cut.
    private func iconLabel(_ symbol: String, _ title: String) -> some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 4) {
                Image(systemName: symbol)
                Text(verbatim: title)
            }
            .fixedSize()
            Text(verbatim: title)
                .minimumScaleFactor(0.6)
        }
    }
}

/// One tile of the controls grid: icon, short title, state (ON / OFF / 2 s / +).
/// Whole tile is the button, at least 56 pt tall; text shrinks instead of being cut.
private struct ControlTile: View {
    let symbol: String
    let title: String
    var state: String? = nil
    /// nil = an action (always tinted); true / false = a switch (grey when off).
    var isOn: Bool? = nil
    let tint: Color
    var accessibilityText: String? = nil
    let action: () -> Void

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        Button(action: action) {
            VStack(alignment: .leading, spacing: 1) {
                Image(systemName: symbol)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(tint)
                Text(verbatim: title)
                    .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                if let state {
                    Text(verbatim: state)
                        .font(.pulse(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(isOn == false ? WatchPulse.textTertiary : WatchPulse.text(on: tint))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, minHeight: 64, alignment: .leading)
            .background(shape.fill(isOn == false ? WatchPulse.surface : tint.opacity(0.16)))
            .contentShape(shape)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText ?? title)
        .accessibilityValue(state ?? "")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: Metrics

/// Pick 15 B "Nəbz zonası" (Dec 23): elapsed time big, pulse with its zone named and a
/// 5-segment zone bar, active / total calories as two tiles.
private struct MetricsPage: View {
    @State private var workout = WorkoutManager.shared
    @State private var wc = WatchConnectivityManager.shared

    /// Same colours as `hrZone` (Z1…Z5).
    private let zoneColors: [Color] = [WatchPulse.hydration, WatchPulse.positive, WatchPulse.warning, WatchPulse.energy, WatchPulse.vitals]

    var body: some View {
        ScrollView {
        TimelineView(.periodic(from: .now, by: 1)) { _ in
            let zone = hrZone(workout.heartRate, maxHR: wc.maxHR)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 4) {
                    Image(systemName: workout.kind.symbol)
                        .font(.pulse(size: 13, weight: .semibold))
                    Text(workout.isPaused ? String(localized: "PAUSED") : workout.kind.title.uppercased())
                        .font(.pulse(size: 13, weight: .black, design: .rounded))
                        .tracking(0.8)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .foregroundColor(workout.isPaused ? WatchPulse.warning : WatchPulse.textTertiary)

                Text(clock(workout.elapsedNow))
                    .font(.pulse(size: 38, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(WatchPulse.warning)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(maxWidth: .infinity)

                HStack(alignment: .firstTextBaseline, spacing: 3) {
                    Text(workout.heartRate.map(String.init) ?? "--")
                        .font(.pulse(size: 30, weight: .semibold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(WatchPulse.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text("BPM")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(WatchPulse.textSecondary)
                        .lineLimit(1)
                        .fixedSize()
                    Image(systemName: "heart.fill")
                        .font(.pulse(size: 13))
                        .foregroundColor(WatchPulse.vitals)
                    Spacer(minLength: 2)
                    if let z = zone {
                        Text("Zone \(z.n)")
                            .font(.pulse(size: 13, weight: .black, design: .rounded))
                            .foregroundColor(z.color)
                            .lineLimit(1)
                            .fixedSize()
                    }
                }

                // Z1…Z5, the current zone lit; all dim when there is no reading or max HR.
                HStack(spacing: 3) {
                    ForEach(0..<5, id: \.self) { i in
                        Capsule()
                            .fill(zoneColors[i].opacity(zone?.n == i + 1 ? 1 : 0.25))
                            .frame(height: 6)
                    }
                }
                .accessibilityHidden(true)

                HStack(spacing: 6) {
                    metric(Int(workout.activeKcal.rounded()), "ACTIVE CAL")
                    metric(Int(workout.totalKcal.rounded()), "TOTAL CAL")
                }
                .padding(.top, 2)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 8)
        }
        }
    }

    private func metric(_ value: Int, _ label: LocalizedStringKey) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("\(value)")
                .font(.pulse(size: 20, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.energyText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(WatchPulse.surface))
        .accessibilityElement(children: .combine)
    }
}

// MARK: Log set (phone-linked strength session)

private enum CrownTarget { case weight, reps }

struct SetCoachSummary: Equatable {
    let actualReps: Int
    let targetReps: Int
    let repTargetStatus: String
    /// Weight actually lifted / planned, already formatted in the display unit (nil for bodyweight).
    let actualLoad: String?
    let targetLoad: String?
    let unit: String
    let peakHeartRate: Int?
    var metTarget: Bool { actualReps >= targetReps }
}

private struct LogSetPage: View {
    @State private var showExercisePicker = false
    @State private var wc = WatchConnectivityManager.shared
    @State private var workout = WorkoutManager.shared
    @State private var detector = MotionSetDetector.shared
    @State private var motionSamples = ConfirmedMotionSampleStore.shared
    @State private var weight: Double = 20   // in the user's display unit (kg or lb)
    @State private var reps: Int = 10
    @State private var crownTarget: CrownTarget = .weight
    @State private var crownProxy: Double = 20
    @State private var now: Date = .now
    @State private var hrCued = false
    @State private var prClearTask: Task<Void, Never>? = nil
    @State private var setSummary: SetCoachSummary?
    @State private var recognitionHint: ExerciseRecognizer.Hint?
    @State private var pendingFingerprint: [Double]?
    @State private var hintsExpanded = false
    private let ticker = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    private var color: Color { Color(hex: wc.colorHex) }
    private var isResting: Bool {
        if let end = wc.restEndDate { return end > now }
        return false
    }
    /// "Set 4 of 4" → true. Gets a different haptic when it appears.
    private var isLastSet: Bool {
        let parts = wc.setLabel.components(separatedBy: " ")
        guard parts.count >= 4, let n = Int(parts[1]), let total = Int(parts[3]) else { return false }
        return total > 1 && n == total
    }
    /// "Set 3 of 4" → (3, 4) for the set dots next to the exercise name (pick 16 B).
    private var setPosition: (n: Int, total: Int)? {
        let parts = wc.setLabel.components(separatedBy: " ")
        guard parts.count >= 4, let n = Int(parts[1]), let total = Int(parts[3]),
              total > 1, total <= 10, n >= 1 else { return nil }
        return (n, total)
    }
    private var lbs: Bool { wc.prefersLbs }
    private var factor: Double { lbs ? 2.20462262 : 1 }
    private var unitLabel: String { lbs ? String(localized: "lb") : String(localized: "kg") }   // "kq" in Azerbaijani, like the phone
    private var weightMax: Double { lbs ? 900 : 400 }
    private var weightButtonStep: Double { lbs ? 5 : 2.5 }
    private func toDisplay(_ kg: Double) -> Double {
        // Keep what the phone has (39 kg stays 39) — only trim float noise.
        return (kg * factor * 10).rounded() / 10
    }
    private func fmt(_ v: Double) -> String {
        v.truncatingRemainder(dividingBy: 1) == 0 ? String(format: "%.0f", v)
            : String(format: "%.2f", v).replacingOccurrences(of: "0$", with: "", options: .regularExpression)
    }
    private var crownRange: ClosedRange<Double> {
        crownTarget == .weight ? 0...weightMax : (wc.isTimed ? 5...300 : 1...50)
    }
    private var crownStep: Double {
        crownTarget == .weight ? (lbs ? 1 : 0.5) : (wc.isTimed ? 5 : 1)
    }

    var body: some View {
        Group {
            if isResting {
                // Pick 17 B: scrolls so nothing is cut on 41 mm; the Crown is free here (it edits values only on the set screen).
                ScrollView {
                VStack(spacing: 4) {
                    if let hint = recognitionHint {
                        VStack(spacing: 2) {
                            Text(String(format: String(localized: "Looked like %@"), hint.name.isEmpty ? String(localized: "another exercise") : hint.name))
                                .font(.pulse(size: 13, weight: .semibold))
                                .multilineTextAlignment(.center)
                                .lineLimit(2)
                                .minimumScaleFactor(0.8)
                            Button(String(localized: "Switch")) {
                                if let fp = pendingFingerprint {
                                    ExerciseRecognizer.learn(exerciseId: hint.exerciseId, name: hint.name, vector: fp)
                                }
                                wc.selectExercise(hint.exerciseId)
                                recognitionHint = nil; pendingFingerprint = nil
                            }
                            .buttonStyle(.payaWatch(WatchPulse.warning, filled: false))
                        }
                    }
                    // Noop D9: the green "Ready" card now sits above the rest screen instead of covering its top line.
                    RestReadyBanner(isReady: hrCued)
                    RestingView(wc: wc, now: now, heartRate: workout.heartRate,
                            restStartPeak: workout.restStartPeak, hrReady: hrCued,
                            setSeconds: workout.lastSetSeconds, usualSetSeconds: workout.usualSetSeconds,
                            preSetHR: workout.lastPreSetHR,
                            setSummary: setSummary)
                }
                }
            } else {
                logContent
            }
        }
        .padding(.horizontal, 6)
        .onReceive(ticker) { new in
            if let end = wc.restEndDate {
                let remaining = Int(end.timeIntervalSince(new).rounded(.up))
                if remaining >= 0, remaining <= 3, remaining != Int(end.timeIntervalSince(now).rounded(.up)) {
                    WKInterfaceDevice.current().play(remaining == 0 ? .success : .click)
                }
            }
            // Smart rest cue: one buzz when HR has recovered (after ≥30 s of rest).
            if let end = wc.restEndDate, end > new, wc.restTotalSeconds > 0 {
                let elapsed = wc.restTotalSeconds - Int(end.timeIntervalSince(new).rounded(.up))
                if elapsed >= 30, workout.isHRRecovered, !hrCued {
                    hrCued = true
                    WKInterfaceDevice.current().play(.directionUp)
                }
            } else {
                hrCued = false
            }
            now = new
        }
        .onAppear {
            weight = toDisplay(wc.suggestedWeightKg)
            reps = wc.suggestedReps
            crownProxy = crownTarget == .weight ? weight : Double(reps)
            detector.suspended = isResting || workout.isPaused
            detector.start()
        }
        .onChange(of: wc.setLabel) { _, _ in
            if isLastSet { WKInterfaceDevice.current().play(.directionUp) }   // heads-up: final set
        }
        .onChange(of: wc.exerciseId) { _, id in
            detector.trustThreshold = DetectionTrust.threshold(for: id)
            detector.resetForExerciseChange()
            setSummary = nil
            hintsExpanded = false
            wc.prBanner = nil   // a record belongs to the exercise it was set on
            prClearTask?.cancel()
        }
        .onChange(of: wc.snapshotRevision) { _, _ in
            // Phone moved to another exercise/set: show its weight and reps, not our old edit.
            weight = toDisplay(wc.suggestedWeightKg)
            reps = wc.suggestedReps
            crownProxy = crownTarget == .weight ? weight : Double(reps)
        }
        .onChange(of: detector.isInSet) { _, active in
            if active { setSummary = nil }
        }
        .onChange(of: wc.prBanner) { _, text in
            guard text != nil else { return }
            WKInterfaceDevice.current().play(.success)
            prClearTask?.cancel()
            prClearTask = Task {
                try? await Task.sleep(for: .seconds(4))
                guard !Task.isCancelled else { return }
                wc.prBanner = nil
            }
        }
        .animation(.spring(response: 0.35), value: wc.prBanner)
        .onChange(of: isResting) { _, resting in
            detector.suspended = resting || workout.isPaused
            if !resting { detector.consume() }
        }
        .onChange(of: workout.isPaused) { _, paused in
            detector.suspended = paused || isResting
        }
        .onChange(of: wc.setLabel) { _, _ in
            reps = wc.suggestedReps
            if crownTarget == .reps { crownProxy = Double(reps) }
        }
        .onChange(of: wc.suggestedWeightKg) { _, v in
            weight = toDisplay(v)
            if crownTarget == .weight { crownProxy = weight }
        }
        .onChange(of: wc.suggestedReps) { _, v in
            reps = v
            if crownTarget == .reps { crownProxy = Double(v) }
        }
        .onChange(of: wc.showsWeightField, initial: true) { _, shows in
            // Bodyweight / timed: no weight tile, so the Crown must not edit a hidden weight.
            if !shows, crownTarget == .weight {
                crownTarget = .reps
                crownProxy = Double(reps)
            }
        }
    }


    /// Honest status of the set just logged: sending, queued (phone has not applied it yet) or confirmed.
    private var logButtonText: String {
        switch wc.logState {
        case .sending: return String(localized: "Sending…")
        case .queued: return String(localized: "Queued · will sync")
        case .confirmed: return String(localized: "✓ Logged")
        case .idle:
            return wc.justLoggedSet
                ? (wc.lastLogFailed ? String(localized: "✓ Saved offline") : String(localized: "✓ Logged"))
                : String(localized: "Log Set")
        }
    }

    /// The watch's count, offered only after the set has stopped and when it is trustworthy.
    private var repSuggestion: Int? {
        guard !wc.isTimed, !detector.isInSet, let d = detector.detectedReps,
              (detector.completedResult?.confidence ?? 0) >= detector.trustThreshold else { return nil }
        let n = min(50, max(1, d + wc.repOffset))
        return n == reps ? nil : n
    }

    private var shortSetLabel: String {
        wc.setLabel.replacingOccurrences(of: "Set ", with: "").replacingOccurrences(of: " of ", with: "/")
    }

    private enum HeaderMode { case cue, rep, suggestion, unsure, set }

    /// Today's priority: live cue, live rep count, the watch's count, unsure count, then "Set 2/4".
    private var headerMode: HeaderMode {
        if detector.liveCue != nil { return .cue }
        if detector.isInSet, detector.liveRepCount > 0 { return .rep }
        if repSuggestion != nil { return .suggestion }
        if !wc.isTimed, !detector.isInSet, detector.detectedReps != nil,
           let r = detector.completedResult, r.confidence < 0.5 { return .unsure }
        return .set
    }

    @ViewBuilder
    private var headerLeft: some View {
        switch headerMode {
        case .cue:
            if let cue = detector.liveCue {
                Text(LiveSetCoach.text(for: cue))
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor((cue == .tooFast || cue == .rangeShrinking || cue == .uneven) ? WatchPulse.warning : WatchPulse.positive)
            }
        case .rep:
            Text("Rep \(detector.liveRepCount)")
                .font(.pulse(size: 14, weight: .black, design: .rounded))
                .foregroundColor(WatchPulse.positive)
                .contentTransition(.numericText())
        case .suggestion:
            if let n = repSuggestion {
                Button {
                    reps = n
                    if crownTarget == .reps { crownProxy = Double(n) }
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    Text("Watch saw \(n) · tap to use")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .foregroundColor(WatchPulse.positive)
                }
                .buttonStyle(.plain)
            }
        case .unsure:
            // Low confidence: say so in words (icon + text); the reps tile below is the one-tap fix.
            HStack(spacing: 3) {
                Image(systemName: "questionmark.circle")
                Text("Not sure of the count · check reps")
            }
            .font(.pulse(size: 13, weight: .bold, design: .rounded))
            .foregroundColor(WatchPulse.warning)
        case .set:
            Text("Set \(shortSetLabel)")
                .font(.pulse(size: 13, weight: .black, design: .rounded))
                .foregroundColor(color)
        }
    }

    /// Heart rate in its zone colour, always on the right of the top line.
    private var heartLabel: some View {
        let zone = hrZone(workout.heartRate, maxHR: wc.maxHR)
        return HStack(spacing: 2) {
            Image(systemName: "heart.fill")
                .font(.pulse(size: 12))
                .foregroundColor(zone?.color ?? WatchPulse.vitals)
            Text(workout.heartRate.map(String.init) ?? "--")
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(zone?.color ?? WatchPulse.textPrimary)
        }
    }

    /// Top line: one message on the left, heart rate on the right.
    private var logHeader: some View {
        HStack(spacing: 4) {
            headerLeft
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Spacer(minLength: 2)
            heartLabel
                .fixedSize()
        }
    }

    /// "Set 2/4 · Left side now · per hand · Superset · …" as one grey line.
    /// The set number is left out when the top line already shows it.
    private var hintLine: Text? {
        var parts: [Text] = []
        if headerMode != .set, !wc.setLabel.isEmpty { parts.append(Text("Set \(shortSetLabel)")) }
        if let side = wc.sideNote, !side.isEmpty {
            parts.append(Text(verbatim: side).bold().foregroundColor(color))
        }
        if let hint = wc.loadHint, !hint.isEmpty { parts.append(Text(verbatim: hint)) }
        if let note = wc.supersetNote, !note.isEmpty { parts.append(Text(verbatim: note)) }
        guard var line = parts.first else { return nil }
        for part in parts.dropFirst() { line = line + Text(verbatim: " · ") + part }
        return line
    }

    private var whyLine: String? {
        guard let why = wc.suggestionReason, !why.isEmpty else { return nil }
        return why
    }

    private var activeIsWeight: Bool { wc.showsWeightField && crownTarget == .weight }
    private var repsUnit: String { wc.isTimed ? String(localized: "sec") : String(localized: "reps") }

    private func minusActive() {
        if activeIsWeight {
            weight = max(0, weight - weightButtonStep); crownProxy = weight; select(.weight)
        } else {
            reps = max(1, reps - (wc.isTimed ? 5 : 1)); crownProxy = Double(reps); select(.reps)
        }
    }

    private func plusActive() {
        if activeIsWeight {
            weight = min(weightMax, weight + weightButtonStep); crownProxy = weight; select(.weight)
        } else {
            reps = min(wc.isTimed ? 300 : 50, reps + (wc.isTimed ? 5 : 1)); crownProxy = Double(reps); select(.reps)
        }
    }

    /// Pick 16 B "Tək böyük rəqəm": the value the Crown edits is big; the other one is a chip under it.
    /// Tapping the number area swaps them (same as tapping the other tile before).
    private var bigValueCenter: some View {
        VStack(spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(verbatim: activeIsWeight ? fmt(weight) : "\(reps)")
                    .font(.pulse(size: 38, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(color)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .contentTransition(.numericText())
                Text(verbatim: activeIsWeight ? unitLabel : repsUnit)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(WatchPulse.textTertiary)
                    .lineLimit(1)
                    .fixedSize()
            }
            if wc.showsWeightField {
                HStack(spacing: 3) {
                    Image(systemName: "arrow.up.arrow.down")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(WatchPulse.textTertiary)
                    Text(verbatim: activeIsWeight ? "× \(reps) \(repsUnit)" : "\(fmt(weight)) \(unitLabel)")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(WatchPulse.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Capsule().fill(WatchPulse.surfaceElevated))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 44)
        .contentShape(Rectangle())
    }

    private var bigValueRow: some View {
        HStack(spacing: 0) {
            Button(action: minusActive) { Image(systemName: "minus") }
                .buttonStyle(PayaWatchRoundButtonStyle(tint: color, size: 34))
                .accessibilityLabel(String(localized: "Decrease"))
            Group {
                if wc.showsWeightField {
                    Button { select(activeIsWeight ? .reps : .weight) } label: { bigValueCenter }
                        .buttonStyle(.plain)
                } else {
                    bigValueCenter
                }
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: activeIsWeight ? "\(fmt(weight)) \(unitLabel)" : "\(reps) \(repsUnit)"))
            .accessibilityValue(Text(verbatim: wc.showsWeightField ? (activeIsWeight ? "\(reps) \(repsUnit)" : "\(fmt(weight)) \(unitLabel)") : ""))
            .accessibilityAddTraits(.isSelected)
            .accessibilityAction { if wc.showsWeightField { select(activeIsWeight ? .reps : .weight) } }
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: plusActive()
                case .decrement: minusActive()
                @unknown default: break
                }
            }
            Button(action: plusActive) { Image(systemName: "plus") }
                .buttonStyle(PayaWatchRoundButtonStyle(tint: color, size: 34))
                .accessibilityLabel(String(localized: "Increase"))
        }
    }

    private var logContent: some View {
        VStack(spacing: 3) {
            logHeader

            Button { showExercisePicker = true } label: {
                HStack(spacing: 4) {
                    Text(wc.exerciseName)
                        .font(.pulse(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(WatchPulse.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if wc.exerciseList.count > 1 {
                        Image(systemName: "chevron.down.circle.fill")
                            .font(.pulse(size: 13))
                            .foregroundColor(WatchPulse.textTertiary)
                    }
                    if let pos = setPosition {
                        // Set dots: done green, current in the exercise colour, rest grey.
                        HStack(spacing: 3) {
                            ForEach(1...pos.total, id: \.self) { i in
                                Circle()
                                    .fill(i < pos.n ? WatchPulse.positive : (i == pos.n ? color : WatchPulse.surfaceElevated))
                                    .frame(width: 6, height: 6)
                            }
                        }
                        .padding(.leading, 2)
                        .fixedSize()
                        .accessibilityHidden(true)
                    }
                }
            }
            .buttonStyle(.plain)
            .disabled(wc.exerciseList.count < 2)
            .sheet(isPresented: $showExercisePicker) {
                // Each exercise with its sets done / total and a thin progress bar; tick on the current one.
                List(wc.exerciseList) { item in
                    Button {
                        wc.selectExercise(item.id)
                        showExercisePicker = false
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 4) {
                                Text(item.name).lineLimit(2)
                                Spacer(minLength: 2)
                                if item.id == wc.exerciseId {
                                    Image(systemName: "checkmark").foregroundColor(color)
                                }
                                Text("\(item.done)/\(item.total)")
                                    .font(.pulse(size: 13, weight: .semibold))
                                    .monospacedDigit()
                                    .foregroundColor(WatchPulse.textSecondary)
                                    .fixedSize()
                            }
                            Capsule()
                                .fill(WatchPulse.surfaceElevated)
                                .frame(height: 3)
                                .overlay(alignment: .leading) {
                                    Capsule()
                                        .fill(color)
                                        .scaleEffect(x: item.total > 0 ? min(1, max(0, CGFloat(item.done) / CGFloat(item.total))) : 0,
                                                     y: 1, anchor: .leading)
                                }
                                .accessibilityHidden(true)
                        }
                        .frame(minHeight: 40)
                    }
                }
            }

            bigValueRow

            // Side / load / superset hints and the "why this weight" line, one line each; tap to read in full.
            if hintLine != nil || whyLine != nil {
                // Collapsed: hints and the "why" share one line (room for the big number on 41 mm);
                // tapped: each in full, up to 4 lines, as before.
                Button { hintsExpanded.toggle() } label: {
                    VStack(spacing: 1) {
                        if hintsExpanded {
                            if let line = hintLine {
                                line.lineLimit(4)
                            }
                            if let why = whyLine {
                                Text(why).lineLimit(4)
                            }
                        } else if let line = hintLine, let why = whyLine {
                            (line + Text(verbatim: " · ") + Text(why)).lineLimit(1)
                        } else if let line = hintLine {
                            line.lineLimit(1)
                        } else if let why = whyLine {
                            Text(why).lineLimit(1)
                        }
                    }
                    .font(.pulse(size: 13, weight: .medium, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .minimumScaleFactor(0.7)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
                }
                .buttonStyle(.plain)
            }

            Button {
                WKInterfaceDevice.current().play(.success)
                let recovery = workout.currentRecovery
                let actualWeightKg = (weight / factor * 100).rounded() / 100
                let targetWeightKg = wc.suggestedWeightKg
                let targetStatus = reps >= wc.suggestedReps
                    ? "target met"
                    : "\(wc.suggestedReps - reps) below target"
                setSummary = SetCoachSummary(
                    actualReps: reps,
                    targetReps: wc.suggestedReps,
                    repTargetStatus: targetStatus,
                    actualLoad: wc.showsWeightField ? fmt(weight) : nil,
                    targetLoad: wc.showsWeightField ? fmt(toDisplay(targetWeightKg)) : nil,
                    unit: unitLabel,
                    peakHeartRate: workout.setPeakHR ?? workout.heartRate
                )
                workout.recordSetMeasurement(
                    exerciseId: wc.exerciseId,
                    seconds: detector.completedResult?.durationSeconds,
                    confidence: detector.completedResult?.confidence ?? 0,
                    preSetHR: detector.completedStartHR)
                workout.markSetEnd()
                var effort: [String: Any] = [:]
                if let r = detector.completedResult {
                    effort["repTimes"] = r.repTimes.map { ($0 * 100).rounded() / 100 }
                    effort["repAmps"] = r.repAmplitudes.map { ($0 * 10000).rounded() / 10000 }
                    effort["setSeconds"] = r.durationSeconds
                    effort["tempoPaced"] = detector.tempoSeconds > 0
                    effort["detConf"] = (r.confidence * 100).rounded() / 100
                    if let d = motionSamples.distanceFromUsual(exerciseID: wc.exerciseId, features: r.features) {
                        effort["motionDistance"] = (d * 100).rounded() / 100
                    }
                    if let hr = detector.completedStartHR { effort["hrStart"] = hr }
                    if let hr = detector.completedPeakHR { effort["hrPeak"] = hr }
                    if let hr = workout.heartRate { effort["hrEnd"] = hr }
                }
                if let r = detector.completedResult {
                    if let loss = DetectionTrust.amplitudeLoss(r.repAmplitudes) {
                        effort["ampLoss"] = (loss * 100).rounded() / 100
                    }
                    DebugLog.log("motion", "ex=\(wc.exerciseId) detected=\(detector.detectedReps ?? -1) logged=\(reps) conf=\(String(format: "%.2f", r.confidence)) thr=\(String(format: "%.2f", detector.trustThreshold)) dur=\(String(format: "%.1f", r.durationSeconds)) cad=\(String(format: "%.2f", r.features.cadenceSeconds)) per=\(String(format: "%.2f", r.features.periodicity)) smooth=\(String(format: "%.2f", r.features.smoothness)) axes=\(r.features.axisEnergyShares.map { String(format: "%.2f", $0) }) ampLoss=\(DetectionTrust.amplitudeLoss(r.repAmplitudes).map { String(format: "%.2f", $0) } ?? "-") gyro=\(detector.completedOrientation?.rotationShares.map { String(format: "%.2f", $0) } ?? []) grav=\(detector.completedOrientation?.meanGravity.map { String(format: "%.2f", $0) } ?? [])")
                    // Exercise recognition: learn from trusted sets; if this set looks like another exercise, offer a switch.
                    recognitionHint = nil
                    pendingFingerprint = nil
                    if !wc.isTimed, let d = detector.detectedReps, r.confidence >= 0.7, abs(d - reps) <= 1,
                       let fp = ExerciseRecognizer.fingerprint(features: r.features,
                                                               gyro: detector.completedOrientation?.rotationShares,
                                                               gravity: detector.completedOrientation?.meanGravity) {
                        if let hint = ExerciseRecognizer.suggest(vector: fp, current: wc.exerciseId) {
                            recognitionHint = hint
                            pendingFingerprint = fp
                        } else {
                            ExerciseRecognizer.learn(exerciseId: wc.exerciseId, name: wc.exerciseName, vector: fp)
                        }
                    }
                    if !wc.isTimed, let d = detector.detectedReps {
                        DetectionTrust.record(exerciseId: wc.exerciseId, detected: d, logged: reps)
                        detector.trustThreshold = DetectionTrust.threshold(for: wc.exerciseId)
                    }
                } else {
                    DebugLog.log("motion", "ex=\(wc.exerciseId) no detection logged=\(reps)")
                }
                if let features = detector.completedFeatures {
                    motionSamples.record(exerciseID: wc.exerciseId, features: features)
                }
                wc.logSet(weightKg: actualWeightKg, reps: reps,
                          detected: (detector.completedResult?.confidence ?? 0) >= detector.trustThreshold ? detector.detectedReps : nil, hrRecovery: recovery, effort: effort)
                detector.consume()
            } label: {
                Text(verbatim: logButtonText)
            }
            // Shared watch button: full width, 44 pt, one line that shrinks instead of being cut.
            .buttonStyle(.payaWatch((wc.justLoggedSet || wc.logState == .confirmed) ? WatchPulse.positive : color))
        }
        .focusable()
        .digitalCrownRotation(
            $crownProxy,
            from: crownRange.lowerBound,
            through: crownRange.upperBound,
            by: crownStep,
            sensitivity: .medium,
            isContinuous: false,
            isHapticFeedbackEnabled: true
        )
        .onChange(of: crownProxy) { _, v in
            if crownTarget == .weight { weight = v } else { reps = Int(v.rounded()) }
        }
    }

    private func select(_ t: CrownTarget) {
        if crownTarget != t {
            crownTarget = t
            crownProxy = t == .weight ? weight : Double(reps)
        }
        WKInterfaceDevice.current().play(.click)
    }
}

// MARK: - Resting

struct RestingView: View {
    var wc: WatchConnectivityManager
    var now: Date
    var heartRate: Int? = nil
    var restStartPeak: Int? = nil
    var hrReady: Bool = false
    var setSeconds: Double? = nil
    var usualSetSeconds: Double? = nil
    var preSetHR: Int? = nil
    var setSummary: SetCoachSummary? = nil
    /// Same switch as RestReadyBanner: when the green "Ready" banner is on, the status line moves on.
    @AppStorage("noopRestReadyBanner") private var bannerEnabled = true

    private var bannerUp: Bool { bannerEnabled && hrReady }

    private var recovery: Int? {
        guard let peak = restStartPeak, let hr = heartRate, peak > hr else { return nil }
        return peak - hr
    }

    private var remaining: Int {
        guard let end = wc.restEndDate else { return 0 }
        return max(0, Int(end.timeIntervalSince(now).rounded(.up)))
    }
    private var progress: Double {
        guard wc.restTotalSeconds > 0 else { return 0 }
        return 1.0 - Double(remaining) / Double(wc.restTotalSeconds)
    }

    /// "60 kg × 8" (or "45 s" when timed): the next set's target.
    private var nextValue: String {
        var t = ""
        if wc.showsWeightField {
            let v = (wc.suggestedWeightKg * (wc.prefersLbs ? 2.20462262 : 1) * 10).rounded() / 10
            let w = v == v.rounded() ? String(format: "%.0f", v) : String(format: "%.1f", v)
            t += "\(w) \(wc.prefersLbs ? String(localized: "lb") : String(localized: "kg")) × "
        }
        t += "\(wc.suggestedReps)\(wc.isTimed ? " s" : "")"
        return t
    }

    private var nextLine: String {
        let t = nextValue
        return String(localized: "Next: \(t)")
    }

    /// One line only. Heart rate is a hint, not proof of recovery, so the wording stays modest.
    private var status: (text: String, color: Color) {
        if let pr = wc.prBanner { return (String(localized: "🏆 New best · \(pr)"), WatchPulse.warning) }
        if remaining == 0, wc.restEndDate != nil { return (String(localized: "Rest done · go when ready"), WatchPulse.positive) }
        // The green banner, green timer and "Start Set" already say HR settled: say it once, not three times.
        if hrReady, !bannerUp { return (String(localized: "HR settled · go when ready"), WatchPulse.positive) }
        // Sensor tips from heart rate and timers only (see RestAdvisor for the honest limits).
        let planned = wc.restTotalSeconds
        if planned > 0, let tip = RestAdvisor.advise(RestAdvisor.Input(
            elapsedRest: max(0, planned - remaining),
            plannedRest: planned,
            minRest: min(30, planned),
            hr: heartRate,
            preSetHR: bannerUp ? nil : preSetHR,
            peakHR: restStartPeak,
            dropSinceRestStart: recovery,
            maxHR: wc.maxHR,
            isHRRecovered: bannerUp ? false : hrReady,
            setSeconds: setSeconds,
            usualSetSeconds: usualSetSeconds)), !(bannerUp && tip.id == "ready") {
            return (tip.text, tip.id == "hrHigh" ? WatchPulse.warning : WatchPulse.textPrimary)
        }
        if let line = wc.coachLine { return (String(localized: String.LocalizationValue(line)), WatchPulse.textPrimary) }
        return (String(localized: "Resting"), WatchPulse.textSecondary)
    }

    private var timeText: String {
        remaining >= 60 ? String(format: "%d:%02d", remaining / 60, remaining % 60) : "\(remaining)s"
    }

    /// "10/10 ✓ · 14 kg": the set just logged, short.
    private func summaryText(_ s: SetCoachSummary) -> String {
        var t = "\(s.actualReps)/\(s.targetReps)" + (s.metTarget ? " ✓" : "")
        if let load = s.actualLoad { t += " · \(load) \(s.unit)" }
        return t
    }

    var body: some View {
        VStack(spacing: 4) {
            // Top line: set result (or the exercise) left, heart rate and its drop right.
            HStack(spacing: 4) {
                Group {
                    if let s = setSummary {
                        Text(verbatim: summaryText(s))
                            .foregroundColor(s.metTarget ? WatchPulse.positive : WatchPulse.warning)
                    } else {
                        Text(wc.exerciseName)
                            .foregroundColor(WatchPulse.textPrimary)
                    }
                }
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                Spacer(minLength: 2)
                HStack(spacing: 2) {
                    Image(systemName: "heart.fill")
                        .font(.pulse(size: 12))
                        .foregroundColor(WatchPulse.vitals)
                    Text(heartRate.map(String.init) ?? "--")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .monospacedDigit()
                    if let drop = recovery {
                        Text("↓\(drop)")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(WatchPulse.positive)
                    }
                }
                .fixedSize()
            }

            // Pick 17 B "Böyük rəqəm": the countdown big, a bar that fills as rest passes;
            // both turn green when HR has settled.
            Text(verbatim: timeText)
                .font(.pulse(size: 44, weight: .bold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(hrReady ? WatchPulse.positive : WatchPulse.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .contentTransition(.numericText())
                .frame(maxWidth: .infinity)
            Capsule()
                .fill(WatchPulse.surfaceElevated)
                .frame(height: 6)
                .overlay(alignment: .leading) {
                    Capsule()
                        .fill(hrReady ? WatchPulse.positive : Color(hex: wc.colorHex))
                        .scaleEffect(x: min(1, max(0, progress)), y: 1, anchor: .leading)
                        .animation(.linear(duration: 1), value: progress)
                }
                .accessibilityHidden(true)

            // One status line (record > rest done > HR settled > tip > coach > Resting).
            Text(verbatim: status.text)
                .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                .foregroundColor(status.color)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .minimumScaleFactor(0.8)

            // Next set as a small card: "Next" left, weight × reps right.
            HStack(spacing: 4) {
                Text("Next")
                    .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                    .foregroundColor(WatchPulse.textTertiary)
                    .lineLimit(1)
                Spacer(minLength: 2)
                Text(verbatim: nextValue)
                    .font(.pulse(size: 14, weight: .bold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(WatchPulse.textPrimary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 6)
            .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(WatchPulse.surface))
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(nextLine)

            // Exercise (when the top line shows the set result) and breathing rate, one grey line.
            if setSummary != nil || MotionSetDetector.shared.restBreathing != nil {
                footLine
                    .font(.pulse(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(WatchPulse.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }

            HStack(spacing: 6) {
                Button {
                    WKInterfaceDevice.current().play(.click)
                    wc.extendRest(by: 30)
                } label: {
                    Text(verbatim: "+0:30")
                }
                .buttonStyle(.payaWatch(WatchPulse.textSecondary, filled: false))
                .fixedSize(horizontal: true, vertical: false)   // own width, so "Start Set" gets the rest
                Button {
                    WKInterfaceDevice.current().play(.click)
                    wc.skipRest()
                } label: {
                    Text(hrReady ? String(localized: "Start Set") : String(localized: "Skip"))
                        .minimumScaleFactor(0.6)
                }
                .buttonStyle(.payaWatch(hrReady ? WatchPulse.positive : WatchPulse.textSecondary, filled: hrReady))
            }
            .padding(.top, 2)
        }
        .padding(.horizontal, 4)
    }

    /// "Squat · Breathing ~14/min": exercise only when the top line shows the set result.
    private var footLine: Text {
        var parts: [Text] = []
        if setSummary != nil { parts.append(Text(verbatim: wc.exerciseName)) }
        if let b = MotionSetDetector.shared.restBreathing { parts.append(Text("Breathing ~\(b.perMinute)/min")) }
        guard var line = parts.first else { return Text(verbatim: "") }
        for part in parts.dropFirst() { line = line + Text(verbatim: " · ") + part }
        return line
    }
}

// MARK: - Summary

/// Pick 18 A "Plitələr" (Dec 23): time big, the numbers as tiles, recovery card, Done.
private struct SummaryView: View {
    let summary: WorkoutManager.Summary
    @State private var workout = WorkoutManager.shared
    @State private var wc = WatchConnectivityManager.shared
    @State private var proteinExpanded = false

    private let columns = [GridItem(.flexible(), spacing: 6), GridItem(.flexible(), spacing: 6)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Image(systemName: summary.kind.symbol)
                        .foregroundColor(kindTint(for: summary.kind))
                    Text("Workout complete")
                        .font(.pulse(size: 14, weight: .bold, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                Text(clock(summary.duration))
                    .font(.pulse(size: 36, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .foregroundColor(WatchPulse.warning)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel(Text("TIME") + Text(verbatim: " " + clock(summary.duration)))

                LazyVGrid(columns: columns, spacing: 6) {
                    if let sets = summary.sets {
                        tile("\(sets)", String(localized: "SETS"), WatchPulse.ai)
                    }
                    if let kg = summary.volumeKg {
                        let lbs = WatchConnectivityManager.shared.prefersLbs
                        tile(String(format: "%.0f", kg * (lbs ? 2.20462262 : 1)), lbs ? String(localized: "LB LIFTED") : String(localized: "KG LIFTED"), WatchPulse.ai)
                    }
                    tile(summary.avgHeartRate.map(String.init) ?? "--", String(localized: "AVG BPM"), WatchPulse.vitals)
                    tile("\(summary.activeKcal)", String(localized: "ACTIVE CAL"), WatchPulse.energy)
                }
                tile("\(summary.totalKcal)", String(localized: "TOTAL CAL"), WatchPulse.energy)

                HStack(spacing: 4) {
                    Image(systemName: "checkmark")
                    Text("Saved to Apple Health")
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }
                .font(.pulse(size: 13))
                .foregroundColor(WatchPulse.textTertiary)

                VStack(alignment: .leading, spacing: 6) {
                    Text("RECOVERY")
                        .font(.pulse(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(WatchPulse.textTertiary)
                        .tracking(1)
                    if wc.postWorkoutProteinG > 0 {
                        Text("≈\(wc.postWorkoutProteinG) g protein in your next meal")
                            .font(.pulse(size: 13, weight: .semibold, design: .rounded))
                            .fixedSize(horizontal: false, vertical: true)
                        // Short line; tap shows the full sentence (nothing dropped).
                        Button { proteinExpanded.toggle() } label: {
                            Group {
                                if proteinExpanded {
                                    Text("About 0.3 g per kg of body weight, within the 0.25–0.4 range studies support.")
                                } else {
                                    Text("≈0.3 g per kg")
                                }
                            }
                            .font(.pulse(size: 13))
                            .foregroundColor(WatchPulse.textTertiary)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                    Button {
                        WKInterfaceDevice.current().play(.success)
                        wc.addWater(500)
                    } label: {
                        Text("+500 ml water")
                    }
                    .buttonStyle(.payaWatch(WatchPulse.hydration, filled: false))
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(WatchPulse.surface))
                Button {
                    workout.dismissSummary()
                } label: {
                    Text("Done")
                }
                .buttonStyle(.payaWatch(WatchPulse.recovery))
            }
            .padding(.horizontal, 8)
        }
    }

    private func tile(_ value: String, _ label: String, _ color: Color) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: value)
                .font(.pulse(size: 20, weight: .semibold, design: .rounded))
                .monospacedDigit()
                .foregroundColor(WatchPulse.textPrimary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: label)
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.text(on: color))
                .lineLimit(1)
                .minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(WatchPulse.surface))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Water

struct WaterView: View {
    @State private var wc = WatchConnectivityManager.shared

    var progress: Double {
        guard wc.waterTargetMl > 0 else { return 0 }
        return min(1.0, Double(wc.waterMl) / Double(wc.waterTargetMl))
    }

    private var stateColor: Color {
        if progress >= 0.8 { return WatchPulse.positive }
        if progress >= 0.5 { return WatchPulse.hydration }
        return WatchPulse.warning
    }

    var body: some View {
        VStack(spacing: 10) {
            ZStack {
                Circle()
                    .fill(WatchPulse.surface)
                Circle()
                    .stroke(stateColor.opacity(0.15), lineWidth: 9)
                Circle()
                    .trim(from: 0, to: progress)
                    .stroke(stateColor, style: StrokeStyle(lineWidth: 9, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .animation(.spring(response: 0.4), value: progress)
                VStack(spacing: 0) {
                    Text("\(wc.waterMl)")
                        .font(.pulse(size: 24, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(WatchPulse.textPrimary)
                    Text("of \(wc.waterTargetMl)ml")
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(WatchPulse.textSecondary)
                }
            }
            .frame(width: 100, height: 100)

            HStack(spacing: 8) {
                Button {
                    WKInterfaceDevice.current().play(.click)
                    wc.addWater(250)
                } label: {
                    Text("+250")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)   // a glass (250 ml) is the common tap
                .tint(WatchPulse.hydration)

                Button {
                    WKInterfaceDevice.current().play(.click)
                    wc.addWater(500)
                } label: {
                    Text("+500")
                        .font(.pulse(size: 13, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(WatchPulse.hydration)
            }
            .padding(.horizontal, 10)
        }
        .padding(.top, 4)
        .background(WatchPulse.canvas)
    }
}

#Preview {
    ContentView()
}
