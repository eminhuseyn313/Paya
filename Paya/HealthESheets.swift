import SwiftUI
import SwiftData

// MARK: - Sağlamlıq E · row sheets (approved mock: docs/mocks/sag.html, FIXES-23DEC §6)
//
// Hərəkət, Bədən, Vəziyyət jurnalı, Cihazlar və xatırlatmalar, Ekspertlər and
// Sağlamlıq fəaliyyətləri, built to the mock: one dark sheet, list cards with thin
// dividers, small chips for quick adds, big numbers, minimal text.
// Rule: nothing removed. Every older card is still here, as a row that shows its
// numbers and opens the full card.

enum HS {
    static let sheetBG = Color.adaptive(dark: "11141B", light: "F4F5F8")
    static let card = Color.adaptive(dark: "151922", light: "FFFFFF")
    static let chip = Color.adaptive(dark: "1E2330", light: "ECEEF3")
    static let line = Pulse.ink.opacity(0.06)
    static let accent = Color(hex: "FF7A45")
    static let good = Color(hex: "4ADE80")
    static let warn = Color(hex: "FBBF24")
    static let bad = Color(hex: "F87171")
    static let tx2 = Color.adaptive(dark: "9AA1AE", light: "4B5563")
    static let tx3 = Color.adaptive(dark: "6B7280", light: "6B7280")
    static let blue = Color(hex: "60A5FA")
    static let teal = Color(hex: "2DD4BF")
    static let purple = Color(hex: "A594F9")
    static let food = Color(hex: "F5B544")

    static var locale: Locale {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        return lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
    }

    /// "9 646", "2,5": thousands with a space, decimals in the app language.
    static func num(_ v: Double, digits: Int = 0) -> String {
        let f = NumberFormatter()
        f.locale = locale
        f.numberStyle = .decimal
        f.groupingSeparator = " "
        f.usesGroupingSeparator = true
        f.minimumFractionDigits = digits
        f.maximumFractionDigits = digits
        return f.string(from: NSNumber(value: v)) ?? String(format: "%.\(digits)f", v)
    }

    static func num(_ v: Int) -> String { num(Double(v)) }

    /// "8:30" (24-hour, like the rest of the app).
    static func clock(_ hour: Int, _ minute: Int = 0) -> String { String(format: "%d:%02d", hour, minute) }
}

// MARK: - Building blocks

/// The mock's sheet: dark, centred title, orange "Bağla" on the right.
struct HSSheet<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) { content() }
                    .padding(.horizontal, 16).padding(.top, 4).padding(.bottom, 28)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(HS.sheetBG.ignoresSafeArea())
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(HS.sheetBG, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .font(.pulse(size: 16, weight: .semibold))
                        .foregroundColor(HS.accent)
                }
            }
        }
        .presentationDragIndicator(.visible)
    }
}

/// One rounded card holding rows; put `HSDivider()` between rows.
struct HSList<Content: View>: View {
    @ViewBuilder let content: () -> Content

    var body: some View {
        VStack(spacing: 0) { content() }
            .padding(.horizontal, 16).padding(.vertical, 4)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(HS.card))
    }
}

struct HSDivider: View {
    var body: some View { Rectangle().fill(HS.line).frame(height: 1) }
}

/// Small grey label above a list ("Cihazlar", "Xatırlatmalar").
struct HSLabel: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(verbatim: text)
            .font(.pulse(size: 13, weight: .semibold)).foregroundColor(HS.tx2)
            .padding(.leading, 4).padding(.top, 4)
    }
}

/// A list row: optional icon, title, one short line under it, value or chevron,
/// and optional trailing controls (chips) that keep their own taps.
struct HSRow<Trailing: View>: View {
    var icon: String?
    var tint: Color
    let title: String
    var sub: String?
    var subColor: Color
    var value: String?
    var valueColor: Color
    var chevron: Bool
    var action: (() -> Void)?
    let trailing: Trailing

    init(icon: String? = nil, tint: Color = HS.tx2, title: String, sub: String? = nil, subColor: Color = HS.tx2,
         value: String? = nil, valueColor: Color = Pulse.textPrimary, chevron: Bool = true,
         action: (() -> Void)? = nil, @ViewBuilder trailing: () -> Trailing) {
        self.icon = icon; self.tint = tint; self.title = title; self.sub = sub; self.subColor = subColor
        self.value = value; self.valueColor = valueColor; self.chevron = chevron; self.action = action
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 10) {
            if let action {
                Button { Haptics.select(); action() } label: { main }
                    .buttonStyle(.plain)
            } else {
                main
            }
            trailing
        }
        .frame(minHeight: 58)
    }

    private var main: some View {
        HStack(spacing: 12) {
            if let icon {
                Image(systemName: icon)
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(tint)
                    .frame(width: 38, height: 38)
                    .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(HS.chip))
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: title)
                    .font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.8)
                if let sub, !sub.isEmpty {
                    Text(verbatim: sub)
                        .font(.pulse(size: 13)).foregroundColor(subColor).monospacedDigit()
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            Spacer(minLength: 4)
            if let value {
                Text(verbatim: value)
                    .font(.pulse(size: 16, weight: .bold, design: .rounded)).foregroundColor(valueColor)
                    .monospacedDigit()
            }
            if chevron {
                Image(systemName: "chevron.right")
                    .font(.pulse(size: 13, weight: .bold)).foregroundColor(HS.tx3)
            }
        }
        .contentShape(Rectangle())
    }
}

extension HSRow where Trailing == EmptyView {
    init(icon: String? = nil, tint: Color = HS.tx2, title: String, sub: String? = nil, subColor: Color = HS.tx2,
         value: String? = nil, valueColor: Color = Pulse.textPrimary, chevron: Bool = true,
         action: (() -> Void)? = nil) {
        self.init(icon: icon, tint: tint, title: title, sub: sub, subColor: subColor, value: value,
                  valueColor: valueColor, chevron: chevron, action: action, trailing: { EmptyView() })
    }
}

/// A row with a switch. Tapping the words opens the detail page when there is one.
struct HSToggleRow: View {
    let title: String
    var sub: String? = nil
    @Binding var isOn: Bool
    var onOpen: (() -> Void)? = nil

    var body: some View {
        HStack(spacing: 10) {
            HSRow(title: title, sub: sub, chevron: false, action: onOpen)
            Toggle("", isOn: $isOn).labelsHidden().tint(HS.good)
        }
    }
}

/// Quick-add chip: "+5", "+15", "+ Nəcis".
struct HSChip: View {
    let label: String
    var color: Color = Pulse.textPrimary
    let action: () -> Void

    var body: some View {
        Button { Haptics.light(); action() } label: {
            Text(verbatim: label)
                .font(.pulse(size: 13, weight: .semibold)).foregroundColor(color)
                .lineLimit(1)
                .padding(.horizontal, 11).frame(height: 30)
                .background(Capsule().fill(HS.chip))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// Number tile: label, big number, one short line.
struct HSTile: View {
    let label: String
    let value: String
    var caption: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        Button { Haptics.select(); action?() } label: {
            VStack(alignment: .leading, spacing: 6) {
                Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                Text(verbatim: value)
                    .font(.pulse(size: 26, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
                if let caption {
                    Text(verbatim: caption).font(.pulse(size: 13)).foregroundColor(HS.tx2)
                        .lineLimit(1).minimumScaleFactor(0.75)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(HS.card))
        }
        .buttonStyle(PulsePress())
        .disabled(action == nil)
    }
}

/// Full-width button: orange (main) or grey (second).
struct HSButton: View {
    let title: String
    var icon: String? = nil
    var primary = true
    let action: () -> Void

    var body: some View {
        Button { Haptics.light(); action() } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(verbatim: title)
            }
            .font(.pulse(size: 17, weight: .bold))
            .foregroundColor(primary ? Color(hex: "1A0E08") : Pulse.textPrimary)
            .frame(maxWidth: .infinity).frame(height: 54)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(primary ? HS.accent : HS.chip))
        }
        .buttonStyle(PulsePress())
    }
}

// MARK: - Hərəkət rows

/// "Həftəlik hədəflər": the three weekly numbers on one line; tap opens the bars.
struct HSGoalsRow: View {
    var modelContext: ModelContext
    @State private var report: HealthGoalsEngine.Report? = nil
    @State private var open = false

    var body: some View {
        HSRow(icon: "target", tint: HS.good, title: Tr.t("Weekly Goals"), sub: sub, action: { open = true })
            .onAppear(perform: load)
            .sheet(isPresented: $open, onDismiss: load) {
                HSSheet(title: Tr.t("Weekly Goals")) { WeeklyHealthGoalsCard(modelContext: modelContext) }
            }
    }

    private var sub: String {
        guard let r = report else { return "—" }
        return Tr.f("Check-ins %lld/7 · Supplements %lld%% · Sleep 7h+ %lld/7",
                    r.weekCheckIns, Int(r.weekSupplementAdherence * 100), r.weekSleepGoalNights)
    }

    private func load() {
        let active = UserSupplementStore.active(context: modelContext).count
        let pid = ActiveProfile.id
        let d = FetchDescriptor<HealthLog>(predicate: #Predicate<HealthLog> { $0.profileId == pid },
                                           sortBy: [SortDescriptor(\.date, order: .reverse)])
        report = HealthGoalsEngine.compute(logs: (try? modelContext.fetch(d)) ?? [], activeSupplementCount: active)
    }
}

/// Minutes added with the "+5" chip when Apple Health won't take them (not allowed
/// yet). Otherwise "+5" writes a mindful session to Apple Health.
enum MindfulManualLog {
    private static let key = "paya_mindful_manual_v1"
    private static func dayKey(_ d: Date) -> String {
        let c = Calendar.current.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
    }
    private static var store: [String: Double] {
        get { (UserDefaults.standard.dictionary(forKey: key) as? [String: Double]) ?? [:] }
        set { UserDefaults.standard.set(newValue, forKey: key) }
    }
    private static var owner: String { ActiveProfile.id?.uuidString ?? "none" }
    static func add(_ minutes: Double) {
        let k = "\(owner)|\(dayKey(.now))"
        var s = store
        s[k, default: 0] += minutes
        store = s
    }
    static func last7Days() -> Double {
        let cal = Calendar.current
        let s = store
        return (0..<7).reduce(0) { sum, back in
            guard let d = cal.date(byAdding: .day, value: -back, to: .now) else { return sum }
            return sum + (s["\(owner)|\(dayKey(d))"] ?? 0)
        }
    }
}

/// "Zehni dəqiqələr · N dəq · 7 gün" with "+5".
struct HSMindfulRow: View {
    @State private var health: Double = 0
    @State private var manual: Double = 0
    @State private var open = false

    var body: some View {
        HSRow(icon: "brain.head.profile", tint: HS.purple, title: Tr.t("Mindful Minutes"),
              sub: Tr.f("%lld min · 7 days", Int(health + manual)), chevron: false, action: { open = true }) {
            HSChip(label: "+5") {
                Task {
                    if await HealthKitManager.shared.saveMindfulMinutes(5) {
                        health = await HealthKitManager.shared.fetchWeeklyMindfulMinutes()
                    } else {
                        MindfulManualLog.add(5); manual = MindfulManualLog.last7Days()
                    }
                }
            }
        }
        .task {
            manual = MindfulManualLog.last7Days()
            health = await HealthKitManager.shared.fetchWeeklyMindfulMinutes()
        }
        .sheet(isPresented: $open) {
            HSSheet(title: Tr.t("Mindful Minutes")) {
                MindfulMinutesCard()
                if manual > 0 {
                    Text(verbatim: Tr.f("In Paya %lld min · Apple Health %lld min", Int(manual), Int(health)))
                        .font(.pulse(size: 13)).foregroundColor(HS.tx2).monospacedDigit()
                        .padding(.leading, 4)
                }
            }
        }
    }
}

/// "Çöldə vaxt · 12 / 30 dəq" with +15 / +30 / +60. Tap opens the full card
/// (week bars, streak, sun warning, nearest park).
struct HSOutdoorRow: View {
    @Environment(\.modelContext) private var modelContext
    @State private var today: Double = 0
    @State private var watch: Double = 0
    @State private var streak = 0
    @State private var open = false

    private var target: Int { LifestyleReminderSettings.outdoorTargetMinutes }

    var body: some View {
        HSRow(icon: "tree.fill", tint: Color(hex: "16A34A"), title: Tr.t("Time outside"), sub: sub,
              chevron: false, action: { open = true }) {
            if watch > 0 {
                Image(systemName: "applewatch").font(.pulse(size: 15)).foregroundColor(HS.tx2)
                    .accessibilityLabel(Text(Tr.t("Automatic from Apple Watch")))
            } else {
                HStack(spacing: 6) {
                    ForEach([15, 30, 60], id: \.self) { m in
                        HSChip(label: "+\(m)") {
                            OutdoorTimeStore.logMinutes(Double(m), context: modelContext)
                            load()
                        }
                    }
                }
            }
        }
        .onAppear(perform: load)
        .task {
            let w = await HealthKitManager.shared.fetchTodayDaylightMinutes()
            if w > 0 { watch = w; today = max(today, w) }
        }
        .sheet(isPresented: $open, onDismiss: load) {
            HSSheet(title: Tr.t("Time outside")) { OutdoorTimeCard() }
        }
    }

    private var sub: String {
        var s = Tr.f("%lld / %lld min", Int(today), target)
        if streak > 0 { s += " · " + Tr.f("%lld days in a row", streak) }
        return s
    }

    private func load() {
        today = max(OutdoorTimeStore.todayTotal(context: modelContext), watch)
        streak = OutdoorTimeStore.currentStreak(context: modelContext)
    }
}

/// How many of the five health activities are on.
enum HSActivities {
    @MainActor
    static func onCount(_ appState: AppState) -> Int {
        let cats: [NotificationCategory] = [.eyeCare, .circadian, .hydration]
        var n = cats.filter { appState.profile.notificationCategoryEnabled[$0.rawValue] ?? false }.count
        if BLEHeartRateManager.shared.connectedDeviceName != nil { n += 1 }
        if FocusModeManager.shared.isEnabled { n += 1 }
        return n
    }
}

struct HSActivitiesRow: View {
    @Environment(AppState.self) private var appState
    let onOpen: () -> Void

    var body: some View {
        HSRow(icon: "figure.mind.and.body", tint: Color(hex: "0EA5E9"), title: Tr.t("Health activities"),
              sub: Tr.f("%lld / 5", HSActivities.onCount(appState)), action: onOpen)
    }
}

// MARK: - Bədən rows

/// "Qan təzyiqi · 120/80 · Adi" with "+". Tap opens the card (30-day line, guide).
struct HSBloodPressureRow: View {
    @Environment(\.modelContext) private var modelContext
    @State private var latest: BloodPressureLog? = nil
    @State private var open = false
    @State private var add = false

    var body: some View {
        HSRow(icon: "waveform.path.ecg.rectangle", tint: HS.bad, title: Tr.t("Blood Pressure"),
              sub: sub, subColor: subColor, chevron: false, action: { open = true }) {
            HSChip(label: "+", color: HS.accent) { add = true }
                .accessibilityLabel(Text(Tr.t("Log Blood Pressure")))
        }
        .onAppear(perform: load)
        .sheet(isPresented: $open, onDismiss: load) {
            HSSheet(title: Tr.t("Blood Pressure")) { BloodPressureCard() }
        }
        .sheet(isPresented: $add) {
            HSBPEntrySheet(systolic: latest?.systolic ?? 120, diastolic: latest?.diastolic ?? 80, onSaved: load)
                .presentationDetents([.medium])
        }
    }

    private var category: BloodPressureCategory? {
        latest.map { BloodPressureCategory.classify(systolic: $0.systolic, diastolic: $0.diastolic) }
    }

    private var sub: String {
        guard let l = latest, let c = category else { return Tr.t("No entry yet") }
        return "\(l.systolic)/\(l.diastolic) · \(Tr.t(c.rawValue)) · \(trainAgoText(l.date))"
    }

    private var subColor: Color {
        guard let c = category, c != .normal else { return HS.tx2 }
        return Color(hex: c.colorHex)
    }

    private func load() { latest = BloodPressureStore.latest(context: modelContext) }
}

/// The mock's entry: two numbers with − / +, then Saxla. The numbers can also be typed.
struct HSBPEntrySheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var systolic: Int
    @State private var diastolic: Int
    let onSaved: () -> Void

    init(systolic: Int, diastolic: Int, onSaved: @escaping () -> Void) {
        _systolic = State(initialValue: systolic)
        _diastolic = State(initialValue: diastolic)
        self.onSaved = onSaved
    }

    var body: some View {
        let c = BloodPressureCategory.classify(systolic: systolic, diastolic: diastolic)
        HSSheet(title: Tr.t("Blood Pressure")) {
            HStack(spacing: 10) {
                stepper(Tr.t("Systolic"), $systolic, 60...260)
                stepper(Tr.t("Diastolic"), $diastolic, 30...160)
            }
            HStack {
                Text(verbatim: "mmHg").font(.pulse(size: 13)).foregroundColor(HS.tx2)
                Spacer()
                Text(verbatim: Tr.t(c.rawValue))
                    .font(.pulse(size: 13, weight: .bold)).foregroundColor(Color(hex: c.colorHex))
            }
            .padding(.horizontal, 4)
            HSButton(title: Tr.t("Save")) {
                BloodPressureStore.save(systolic: systolic, diastolic: diastolic, context: modelContext)
                onSaved()
                dismiss()
            }
        }
    }

    private func stepper(_ label: String, _ v: Binding<Int>, _ range: ClosedRange<Int>) -> some View {
        VStack(spacing: 8) {
            Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(HS.tx2)
            HStack(spacing: 6) {
                stepButton("minus") { v.wrappedValue = max(range.lowerBound, v.wrappedValue - 1) }
                TextField("", value: v, format: .number)
                    .keyboardType(.numberPad)
                    .multilineTextAlignment(.center)
                    .font(.pulse(size: 26, weight: .heavy, design: .rounded)).monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                    .onChange(of: v.wrappedValue) { _, n in
                        if n > range.upperBound { v.wrappedValue = range.upperBound }
                    }
                stepButton("plus") { v.wrappedValue = min(range.upperBound, v.wrappedValue + 1) }
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(HS.card))
    }

    private func stepButton(_ icon: String, _ action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            Image(systemName: icon).font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textPrimary)
                .frame(width: 40, height: 40)
                .background(Circle().fill(HS.chip))
        }
        .buttonStyle(.plain)
    }
}

/// "Tualet · Nəcis 1 · Sidik 3" with "+ Nəcis" / "+ Sidik" (each opens the log with
/// the Bristol scale). Tap opens today's timeline.
struct HSBathroomRow: View {
    @Query(sort: \BathroomLog.date, order: .reverse) private var allLogs: [BathroomLog]
    @State private var logType: String? = nil
    @State private var open = false

    var body: some View {
        let pid = ActiveProfile.id
        let today = allLogs.filter { $0.profileId == pid && Calendar.current.isDateInToday($0.date) }
        let poop = today.filter { $0.type == "poop" }.count
        let pee = today.filter { $0.type == "pee" }.count
        HSRow(icon: "drop.halffull", tint: Pulse.hydration, title: Tr.t("Bathroom"),
              sub: "\(Tr.t("Poop")) \(poop) · \(Tr.t("Pee")) \(pee)", chevron: false, action: { open = true }) {
            HStack(spacing: 6) {
                HSChip(label: "+ " + Tr.t("Poop")) { logType = "poop" }
                HSChip(label: "+ " + Tr.t("Pee")) { logType = "pee" }
            }
        }
        .sheet(item: Binding(get: { logType.map(HSLogType.init) }, set: { logType = $0?.id })) { t in
            BathroomLogSheet(type: t.id).presentationDetents([.medium, .large])
        }
        .sheet(isPresented: $open) {
            HSSheet(title: Tr.t("Bathroom")) { BathroomTrackingCard() }
        }
    }
}

private struct HSLogType: Identifiable { let id: String }

// MARK: - Cihazlar

/// Which devices send data, for the device rows and the count on the main screen.
enum HSDevices {
    @MainActor static var watchOn: Bool { BiometricStore.shared.sourcesDetected.contains(.appleWatch) }
    @MainActor static var fitbitOn: Bool {
        BiometricStore.shared.sourcesDetected.contains(.fitbit) && SourcePrefs.isOn(.fitbit)
    }
    @MainActor static var strapName: String? { BLEHeartRateManager.shared.connectedDeviceName }
    @MainActor static var count: Int { [watchOn, fitbitOn, strapName != nil].filter { $0 }.count }
}
