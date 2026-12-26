import SwiftUI
import SwiftData
import Charts

// MARK: - Body metrics (backlog wave 1, item 1 · approved by Emin Dec 23)
// One screen for weight, estimated body fat and the 7 tape measurements:
// the user's own front picture with tap points, change since start or since
// last time (colour follows the goal: a smaller waist is green, a bigger arm is
// green), a stepper sheet to update, a trend per measurement, and tools
// (estimated max, resting calories, photos). Nothing is removed: the old
// BodyTrackingView (measurement list, photos, compare) opens from the Photos tile.
// Strings live in BacklogWave1.xcstrings (table "BacklogWave1").

enum BW {
    /// Looks a key up in this feature's own string table, in the in-app language.
    static func t(_ key: String) -> String {
        Tr.bundle.localizedString(forKey: key, value: key, table: "BacklogWave1")
    }
    /// `BW.f("%lld days left", n)`: translated format from this table, then arguments applied.
    /// (Tr.f would look the already translated text up a second time in Localizable.)
    static func f(_ key: String, _ args: CVarArg...) -> String {
        String(format: t(key), locale: locale, arguments: args)
    }
    /// Dates and month names in the in-app language, not the phone's.
    static var locale: Locale {
        let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        return lang == "system" ? Locale.autoupdatingCurrent : Locale(identifier: lang)
    }
}

struct BodyMetricsView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    @State private var logs: [BodyMeasurementLog] = []        // oldest first
    @State private var weights: [BodyWeightLog] = []          // oldest first
    @State private var frontPhoto: UIImage? = nil
    @State private var sinceStart = true
    @State private var selected: BodyPoint? = nil
    @State private var detail: BodyPoint? = nil
    @State private var showUpdate = false
    @State private var tool: Tool? = nil
    @State private var showPhotos = false

    enum Tool: String, Identifiable { case maxLift, restingKcal; var id: String { rawValue } }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {
                    Picker("", selection: $sinceStart) {
                        Text(BW.t("Since start")).tag(true)
                        Text(BW.t("Since last time")).tag(false)
                    }
                    .pickerStyle(.segmented)

                    hero
                    measurementList

                    Button { showUpdate = true } label: {
                        Text(BW.t("Update measurements"))
                            .font(.pulse(size: 17, weight: .semibold))
                            .foregroundColor(Pulse.onFill)
                            .frame(maxWidth: .infinity, minHeight: 50)
                            .background(Pulse.energy, in: RoundedRectangle(cornerRadius: 16))
                    }
                    .buttonStyle(.plain)

                    tools
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Body measurements"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
            .sheet(isPresented: $showUpdate) {
                BodyMetricsUpdateSheet(latest: logs.last) { reload() }
            }
            .sheet(item: $detail) { p in
                BodyPointTrendSheet(point: p, logs: logs, goal: appState.profile.goal)
            }
            .sheet(item: $tool) { t in
                switch t {
                case .maxLift: MaxLiftCalculatorSheet(useLbs: appState.profile.prefersLbs)
                case .restingKcal: RestingKcalSheet(profile: appState.profile, weightKg: currentWeight)
                }
            }
            .sheet(isPresented: $showPhotos, onDismiss: reload) { BodyTrackingView() }   // photos or measurements added there show here at once
            .task { reload() }
        }
    }

    // MARK: Hero: own picture + weight + body fat

    private var hero: some View {
        HStack(alignment: .top, spacing: 12) {
            BodyFigureWithPoints(photo: frontPhoto, selected: $selected, hasValue: { latest(for: $0) != nil })
                .frame(width: 124, height: 222)

            VStack(alignment: .leading, spacing: 16) {
                if let w = currentWeight {
                    metricBlock(title: BW.t("Weight"),
                                value: WeightUnit.text(kg: w, useLbs: appState.profile.prefersLbs),
                                unit: WeightUnit.label(appState.profile.prefersLbs),
                                delta: weightDelta,
                                good: appState.profile.goal == .fatLoss ? -1 : 0,
                                unitIsLoad: true)
                }
                if let f = bodyFat(from: logs.last) {
                    metricBlock(title: BW.t("Body fat"), value: "\(Int(f.rounded()))", unit: "%",
                                delta: fatDelta(now: f), good: -1, unitIsLoad: false)
                    Text(BW.t("From waist, neck and height"))
                        .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                }
                if currentWeight == nil && logs.isEmpty {
                    Text(BW.t("Add your first measurements to see change here."))
                        .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
            }
            .padding(.top, 6)
            Spacer(minLength: 0)
        }
    }

    private func metricBlock(title: String, value: String, unit: String, delta: Double?, good: Int, unitIsLoad: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(value).font(.pulse(size: 26, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                Text(unit).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
            }
            if let d = delta {
                let shown = unitIsLoad && appState.profile.prefersLbs ? d * WeightUnit.lbPerKg : d
                DeltaChip(delta: shown, unit: unitIsLoad ? WeightUnit.label(appState.profile.prefersLbs) : "%", goodDirection: good)
            }
        }
    }

    // MARK: Rows

    private var measurementList: some View {
        VStack(spacing: 2) {
            ForEach(BodyPoint.allCases) { p in
                Button {
                    selected = p
                    if latest(for: p) != nil { detail = p } else { showUpdate = true }
                } label: {
                    HStack(spacing: 10) {
                        Text(p.title).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                        if let v = latest(for: p) {
                            Text(String(format: "%.1f", v)).font(.pulse(size: 16, weight: .semibold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                            Text(BW.t("cm")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                            if let d = delta(for: p) {
                                DeltaChip(delta: d, unit: "", goodDirection: p.goodDirection(goal: appState.profile.goal))
                            }
                        } else {
                            Text("—").font(.pulse(size: 16)).foregroundColor(Pulse.textTertiary)
                        }
                    }
                    .frame(minHeight: 48)
                    .padding(.horizontal, 10)
                    .background(selected == p ? Pulse.energy.opacity(0.14) : .clear, in: RoundedRectangle(cornerRadius: 12))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(6)
        .pulseSurface(padding: 0)
    }

    // MARK: Tools

    private var tools: some View {
        HStack(spacing: 8) {
            toolTile(BW.t("Estimated max"), BW.t("from one set")) { tool = .maxLift }
            toolTile(BW.t("Resting calories"), BW.t("per day")) { tool = .restingKcal }
            toolTile(BW.t("Photos"), BW.t("compare")) { showPhotos = true }
        }
    }

    private func toolTile(_ title: String, _ sub: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                Text(title).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.textPrimary).lineLimit(2).minimumScaleFactor(0.85)
                Spacer(minLength: 0)
                Text(sub).font(.pulse(size: 12)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, minHeight: 72, alignment: .leading)
            .padding(10)
            .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    // MARK: Data

    private func latest(for p: BodyPoint) -> Double? {
        logs.reversed().lazy.compactMap { p.value(in: $0) }.first
    }

    private func delta(for p: BodyPoint) -> Double? {
        let values = logs.compactMap { p.value(in: $0) }
        guard values.count >= 2, let now = values.last else { return nil }
        let base = sinceStart ? values.first! : values[values.count - 2]  // preflight-ok: needs 2+ values
        return now - base
    }

    private var currentWeight: Double? {
        weights.last?.weightKg ?? (appState.profile.currentWeightKg > 0 ? appState.profile.currentWeightKg : nil)
    }

    private var weightDelta: Double? {
        guard weights.count >= 2, let now = weights.last?.weightKg else { return nil }
        let base = sinceStart ? weights.first!.weightKg : weights[weights.count - 2].weightKg  // preflight-ok: needs 2+ values
        return now - base
    }

    private func fatDelta(now: Double) -> Double? {
        let withFat = logs.filter { bodyFat(from: $0) != nil }
        guard withFat.count >= 2 else { return nil }
        let baseLog = sinceStart ? withFat.first! : withFat[withFat.count - 2]  // preflight-ok: needs 2+ values
        guard let base = bodyFat(from: baseLog) else { return nil }
        return now - base
    }

    /// US Navy tape method. Estimate only; needs waist and neck (and hips for women).
    private func bodyFat(from log: BodyMeasurementLog?) -> Double? {
        guard let log, let waist = log.waistCm, let neck = log.neckCm else { return nil }
        let h = appState.profile.heightCm
        guard h > 100 else { return nil }
        let inch = 2.54
        if appState.profile.sexRaw == "female" {
            guard let hips = log.hipsCm, waist + hips - neck > 0 else { return nil }
            let v = 163.205 * log10((waist + hips - neck) / inch) - 97.684 * log10(h / inch) - 78.387
            return (3...60).contains(v) ? v : nil
        }
        guard waist - neck > 0 else { return nil }
        let v = 86.010 * log10((waist - neck) / inch) - 70.041 * log10(h / inch) + 36.76
        return (3...60).contains(v) ? v : nil
    }

    private func reload() {
        let pid = ActiveProfile.id
        logs = (try? modelContext.fetch(FetchDescriptor<BodyMeasurementLog>(
            predicate: #Predicate<BodyMeasurementLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        weights = (try? modelContext.fetch(FetchDescriptor<BodyWeightLog>(
            predicate: #Predicate<BodyWeightLog> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        let photos = (try? modelContext.fetch(FetchDescriptor<ProgressPhoto>(
            predicate: #Predicate<ProgressPhoto> { $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]))) ?? []
        if let front = photos.first(where: { $0.angle == .front }) {
            frontPhoto = UIImage(data: front.imageData)
        } else {
            frontPhoto = nil
        }
    }
}

// MARK: - The 7 tape points

enum BodyPoint: String, CaseIterable, Identifiable {
    case neck, chest, bicep, waist, hips, thigh, calf
    var id: String { rawValue }

    var title: String {
        switch self {
        case .neck: return BW.t("Neck")
        case .chest: return BW.t("Chest")
        case .bicep: return BW.t("Biceps")
        case .waist: return BW.t("Waist")
        case .hips: return BW.t("Hips")
        case .thigh: return BW.t("Thigh")
        case .calf: return BW.t("Calf")
        }
    }

    func value(in log: BodyMeasurementLog) -> Double? {
        switch self {
        case .neck: return log.neckCm
        case .chest: return log.chestCm
        case .bicep: return log.bicepCm
        case .waist: return log.waistCm
        case .hips: return log.hipsCm
        case .thigh: return log.thighCm
        case .calf: return log.calfCm
        }
    }

    func set(_ v: Double?, in log: BodyMeasurementLog) {
        switch self {
        case .neck: log.neckCm = v
        case .chest: log.chestCm = v
        case .bicep: log.bicepCm = v
        case .waist: log.waistCm = v
        case .hips: log.hipsCm = v
        case .thigh: log.thighCm = v
        case .calf: log.calfCm = v
        }
    }

    /// +1: growing is good, -1: shrinking is good, 0: neither (grey).
    func goodDirection(goal: TrainingGoal) -> Int {
        switch self {
        case .waist, .hips: return -1
        case .neck: return 0
        case .chest, .bicep, .thigh, .calf: return goal == .fatLoss || goal == .endurance ? 0 : 1
        }
    }

    /// Where the point sits on the front picture, as a fraction of its width and height.
    /// Fitted to the 564 x 1008 frame of the person's own body picture (BodyPictureStore puts every
    /// picture in that frame); a progress photo taken standing straight lands close enough.
    var spot: CGPoint {
        switch self {
        case .neck: return CGPoint(x: 0.50, y: 0.20)
        case .chest: return CGPoint(x: 0.50, y: 0.29)
        case .bicep: return CGPoint(x: 0.29, y: 0.34)
        case .waist: return CGPoint(x: 0.50, y: 0.42)
        case .hips: return CGPoint(x: 0.50, y: 0.52)
        case .thigh: return CGPoint(x: 0.41, y: 0.68)
        case .calf: return CGPoint(x: 0.40, y: 0.82)
        }
    }

    /// Same points on the standard "anatomy_front" artwork (1600 x 3400, the figure fills the top ~78%).
    var standardSpot: CGPoint {
        switch self {
        case .neck: return CGPoint(x: 0.50, y: 0.105)
        case .chest: return CGPoint(x: 0.50, y: 0.16)
        case .bicep: return CGPoint(x: 0.285, y: 0.24)
        case .waist: return CGPoint(x: 0.50, y: 0.275)
        case .hips: return CGPoint(x: 0.50, y: 0.315)
        case .thigh: return CGPoint(x: 0.42, y: 0.42)
        case .calf: return CGPoint(x: 0.40, y: 0.60)
        }
    }
}

// MARK: - Figure with tap points

struct BodyFigureWithPoints: View {
    let photo: UIImage?
    @Binding var selected: BodyPoint?
    var hasValue: (BodyPoint) -> Bool

    /// A progress photo, else the person's own body picture, else the standard artwork.
    private var image: UIImage? { photo ?? BodyPictureStore.image(front: true) ?? UIImage(named: "anatomy_front") }
    /// The standard artwork shows: points use its own spots.
    private var isStandard: Bool { photo == nil && BodyPictureStore.image(front: true) == nil }
    private func spot(_ p: BodyPoint) -> CGPoint { isStandard ? p.standardSpot : p.spot }

    var body: some View {
        GeometryReader { geo in
            let size = fittedSize(in: geo.size)
            let origin = CGPoint(x: (geo.size.width - size.width) / 2, y: (geo.size.height - size.height) / 2)
            ZStack(alignment: .topLeading) {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .frame(width: geo.size.width, height: geo.size.height)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                        .accessibilityLabel(BW.t("Your body picture"))
                } else {
                    Image(systemName: "figure.stand")
                        .resizable().scaledToFit()
                        .foregroundColor(Pulse.textDisabled)
                        .frame(width: geo.size.width, height: geo.size.height)
                }
                ForEach(BodyPoint.allCases) { p in
                    let isOn = selected == p
                    Button { selected = isOn ? nil : p } label: {
                        Circle()
                            .fill(isOn ? Pulse.energy : (hasValue(p) ? Color.white : Color.white.opacity(0.45)))
                            .overlay(Circle().stroke(Color.black.opacity(0.7), lineWidth: 2))
                            .frame(width: isOn ? 16 : 12, height: isOn ? 16 : 12)
                            .frame(width: 36, height: 36)   // tap area
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(p.title)
                    .position(x: origin.x + spot(p).x * size.width, y: origin.y + spot(p).y * size.height)
                }
            }
        }
    }

    /// Size of the picture after scaledToFit, so points follow the picture, not the frame.
    private func fittedSize(in box: CGSize) -> CGSize {
        let ratio: CGFloat = {
            if let image, image.size.height > 0 { return image.size.width / image.size.height }
            return 564.0 / 1008.0
        }()
        if box.width / box.height > ratio {
            return CGSize(width: box.height * ratio, height: box.height)
        }
        return CGSize(width: box.width, height: box.width / ratio)
    }
}

// MARK: - Delta chip (colour follows the goal)

struct DeltaChip: View {
    let delta: Double
    let unit: String
    /// +1 growing is good, -1 shrinking is good, 0 neutral.
    let goodDirection: Int

    var body: some View {
        let tiny = abs(delta) < 0.05
        let good = goodDirection != 0 && !tiny && (delta > 0) == (goodDirection > 0)
        let bad = goodDirection != 0 && !tiny && !good
        let color: Color = good ? Pulse.positive : (bad ? Pulse.critical : Pulse.textSecondary)
        let sign = tiny ? "" : (delta > 0 ? "+" : "−")
        Text("\(sign)\(String(format: "%.1f", abs(delta)))\(unit.isEmpty ? "" : " \(unit)")")
            .font(.pulse(size: 13, weight: .semibold)).monospacedDigit()
            .foregroundColor(color)
            .padding(.horizontal, 8).padding(.vertical, 3)
            .background(color.opacity(0.14), in: RoundedRectangle(cornerRadius: 9))
    }
}

// MARK: - Update sheet (steppers, prefilled with the last values)

struct BodyMetricsUpdateSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let latest: BodyMeasurementLog?
    var onSaved: () -> Void

    @State private var values: [BodyPoint: String] = [:]

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(BodyPoint.allCases) { p in
                        HStack(spacing: 8) {
                            Text(p.title).font(.pulse(size: 16)).foregroundColor(Pulse.textPrimary)
                            Spacer()
                            stepButton("minus", p, -0.5)
                            TextField("—", text: binding(p))
                                .keyboardType(.decimalPad)
                                .multilineTextAlignment(.center)
                                .font(.pulse(size: 18, weight: .semibold)).monospacedDigit()
                                .frame(width: 72, height: 44)
                                .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 10))
                                .accessibilityLabel(p.title)
                            stepButton("plus", p, 0.5)
                        }
                        .frame(minHeight: 52)
                    }
                    Text(BW.t("All in cm. Leave a box empty to skip it."))
                        .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.top, 6)
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Today's measurements"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button(Tr.t("Cancel")) { dismiss() } }
                ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Save")) { save() }.fontWeight(.semibold) }
            }
            .onAppear {
                guard values.isEmpty, let latest else { return }
                for p in BodyPoint.allCases { if let v = p.value(in: latest) { values[p] = String(format: "%.1f", v) } }
            }
        }
        .presentationDetents([.large])
    }

    private func binding(_ p: BodyPoint) -> Binding<String> {
        Binding(get: { values[p] ?? "" }, set: { values[p] = $0 })
    }

    private func number(_ p: BodyPoint) -> Double? {
        guard let s = values[p]?.replacingOccurrences(of: ",", with: "."), let v = Double(s), v > 0 else { return nil }
        return v
    }

    private func stepButton(_ icon: String, _ p: BodyPoint, _ d: Double) -> some View {
        Button {
            guard let v = number(p) else { return }
            values[p] = String(format: "%.1f", max(1, v + d))
            Haptics.light()
        } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(number(p) == nil)
        .accessibilityLabel(icon == "plus" ? BW.t("Increase") : BW.t("Decrease"))
    }

    private func save() {
        let log = BodyMeasurementLog()
        log.profileId = ActiveProfile.id
        for p in BodyPoint.allCases { p.set(number(p), in: log) }
        guard log.hasAnyValue else { dismiss(); return }
        modelContext.insert(log)
        try? modelContext.save()
        Haptics.success()
        onSaved()
        dismiss()
    }
}

// MARK: - Trend of one measurement

struct BodyPointTrendSheet: View {
    @Environment(\.dismiss) private var dismiss
    let point: BodyPoint
    let logs: [BodyMeasurementLog]
    let goal: TrainingGoal

    private struct Sample: Identifiable { let date: Date; let value: Double; var id: Date { date } }

    private var series: [Sample] {
        logs.compactMap { l in point.value(in: l).map { Sample(date: l.date, value: $0) } }
    }

    var body: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 12) {
                if let last = series.last {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(String(format: "%.1f", last.value)).font(.pulse(size: 40, weight: .bold)).monospacedDigit()
                        Text(BW.t("cm")).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                        Spacer()
                        if let first = series.first, series.count > 1 {
                            DeltaChip(delta: last.value - first.value, unit: BW.t("cm"), goodDirection: point.goodDirection(goal: goal))
                        }
                    }
                }
                Chart(series) { s in
                    LineMark(x: .value("Date", s.date), y: .value("cm", s.value))
                        .foregroundStyle(Pulse.energy)
                        .interpolationMethod(.monotone)
                    PointMark(x: .value("Date", s.date), y: .value("cm", s.value))
                        .foregroundStyle(Pulse.energy)
                }
                .chartYScale(domain: .automatic(includesZero: false))
                .frame(height: 180)
                if let first = series.first, let last = series.last, series.count > 1 {
                    HStack {
                        Text(verbatim: "\(first.date.formatted(.dateTime.day().month(.abbreviated).locale(BW.locale))): \(String(format: "%.1f", first.value))")
                        Spacer()
                        Text(verbatim: "\(last.date.formatted(.dateTime.day().month(.abbreviated).locale(BW.locale))): \(String(format: "%.1f", last.value))")
                    }
                    .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(point.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

// MARK: - Tools

struct MaxLiftCalculatorSheet: View {
    @Environment(\.dismiss) private var dismiss
    let useLbs: Bool
    @State private var weightKg: Double = 60
    @State private var reps: Int = 8

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                stepperRow(BW.t("Weight"), WeightUnit.text(kg: weightKg, useLbs: useLbs) + " " + WeightUnit.label(useLbs)) {
                    weightKg = max(0, weightKg - WeightUnit.stepKg(useLbs: useLbs, perHand: false))
                } plus: {
                    weightKg += WeightUnit.stepKg(useLbs: useLbs, perHand: false)
                }
                stepperRow(BW.t("Reps"), "\(reps)") { reps = max(1, reps - 1) } plus: { reps = min(12, reps + 1) }
                VStack(spacing: 4) {
                    let e = LoadMath.e1RM(weight: weightKg, reps: reps)
                    Text(WeightUnit.text(kg: e, useLbs: useLbs)).font(.pulse(size: 44, weight: .bold)).monospacedDigit()
                    Text(BW.t("for 1 rep, estimate")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .pulseSurface()
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Estimated max"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

struct RestingKcalSheet: View {
    @Environment(\.dismiss) private var dismiss
    let profile: UserProfile
    let weightKg: Double?

    /// Mifflin-St Jeor resting calories.
    private var kcal: Int? {
        guard let w = weightKg, w > 0, profile.heightCm > 100 else { return nil }
        let age = Double(Calendar.current.component(.year, from: .now) - profile.birthYear)
        guard (14...100).contains(age) else { return nil }
        let base = 10 * w + 6.25 * profile.heightCm - 5 * age
        return Int((base + (profile.sexRaw == "female" ? -161 : 5)).rounded())
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(kcal.map { "\($0)" } ?? "—").font(.pulse(size: 44, weight: .bold)).monospacedDigit()
                    Text(BW.t("kcal a day at full rest")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
                .frame(maxWidth: .infinity)
                .pulseSurface()
                Text(BW.t("From your weight, height, age and sex in your profile."))
                    .font(.pulse(size: 12)).foregroundColor(Pulse.textTertiary)
                Spacer()
            }
            .padding(16)
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(BW.t("Resting calories"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .presentationDetents([.medium])
    }
}

private func stepperRow(_ title: String, _ value: String, minus: @escaping () -> Void, plus: @escaping () -> Void) -> some View {
    HStack(spacing: 8) {
        Text(title).font(.pulse(size: 16)).foregroundColor(Pulse.textPrimary)
        Spacer()
        Button(action: minus) {
            Image(systemName: "minus").font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44).background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).accessibilityLabel(BW.t("Decrease"))
        Text(value).font(.pulse(size: 18, weight: .semibold)).monospacedDigit().frame(minWidth: 80)
        Button(action: plus) {
            Image(systemName: "plus").font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44).background(Pulse.surface, in: RoundedRectangle(cornerRadius: 12))
        }.buttonStyle(.plain).accessibilityLabel(BW.t("Increase"))
    }
}
