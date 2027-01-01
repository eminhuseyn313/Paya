import SwiftUI
import SwiftData

// MARK: - Dec 30 (Emin's pick 1 A "Canlı xəritə"): the big body picture
//
// Tap the small body picture on the Məşq card → this full screen. His own Bədən şəklim photo
// (front / back), muscles recoloured by one of three modes, tap a muscle for its card.
//   Bərpa (default): Hazır ≥80% green · Bərpa olur 50–79% amber · Yorğun <50% red
//   Bu həftə set:    Az <MEV blue · İdeal MEV–MAV green · Çox >MAV orange (VolumeLandmarkEngine, last 7 days)
//   Güc:             Artır >+2% green · Sabit gray · Düşür <−2% red (MonthlyMuscleProgress, 4 weeks)
// No picture yet → the anatomy figure with the same colours and one row to make his picture.
// The card on Məşq is unchanged; the old "Muscles today" sheet stays reachable from here.

struct BodyLiveMapView: View {
    /// Today's planned moves, for the "Muscles today" link (the earlier sheet, kept).
    let todayExercises: [ExerciseDefinition]
    let dayColor: Color

    enum Mode: String, CaseIterable { case recovery, sets, strength }

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var front = true
    @State private var mode: Mode = .recovery
    @State private var selected: BodyRegion? = nil
    @State private var data = BodyLiveData.empty
    @State private var showWizard = false
    @State private var showToday = false
    @State private var shareItems: [Any]? = nil
    private var picture = BodyPictureStore.shared

    init(todayExercises: [ExerciseDefinition], dayColor: Color) {
        self.todayExercises = todayExercises
        self.dayColor = dayColor
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    Picker("", selection: $front) {
                        Text(NCopy.t("Front", "Ön")).tag(true)
                        Text(NCopy.t("Back", "Arxa")).tag(false)
                    }
                    .pickerStyle(.segmented)

                    modeChips

                    BodyFigureView(isFront: front, regionColors: colors, fillOpacity: 0.75, height: 420,
                                   onTapRegion: { r in Haptics.select(); withAnimation(.easeOut(duration: 0.2)) { selected = r } },
                                   art: .own, regionLevels: levels)
                        .frame(maxWidth: .infinity)
                        .accessibilityLabel(Text(NCopy.t("Muscle map. Tap a muscle.", "Əzələ xəritəsi. Əzələyə toxun.")))

                    legend

                    if let r = selected { muscleCard(r) }

                    if !picture.hasOwn {
                        linkRow(icon: "person.crop.rectangle.badge.plus", NCopy.t("Add your own picture", "Öz şəklini əlavə et")) { showWizard = true }
                    }
                    if !todayExercises.isEmpty {
                        linkRow(icon: "figure.strengthtraining.traditional", NCopy.t("Muscles today", "Bu günün əzələləri")) { showToday = true }
                    }
                }
                .padding(16)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(NCopy.t("My body", "Bədənim"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                        .accessibilityLabel(NCopy.t("Close", "Bağla"))
                }
                ToolbarItem(placement: .principal) {
                    HStack(spacing: 6) {
                        Text(NCopy.t("My body", "Bədənim")).font(.pulse(size: 17, weight: .semibold))
                        if PurchaseManager.paidProEnabled {   // no Pro badge while the app is free
                            Text(verbatim: "PRO").font(.pulse(size: 11, weight: .heavy)).foregroundColor(Pulse.onFill)
                                .padding(.horizontal, 6).padding(.vertical, 2).background(Capsule().fill(Pulse.energy))
                        }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button { share() } label: { Image(systemName: "square.and.arrow.up") }
                        .accessibilityLabel(NCopy.t("Share", "Paylaş"))
                }
            }
            .task { load() }
            .sheet(isPresented: $showWizard) { BodyPictureWizard() }
            .sheet(isPresented: $showToday) { TrainMuscleSheet(exercises: todayExercises, color: dayColor) }
            .sheet(isPresented: Binding(get: { shareItems != nil }, set: { if !$0 { shareItems = nil } })) {
                ShareSheet(items: shareItems ?? [])
            }
            .onChange(of: front) { _, f in
                if let s = selected, s.isFront != f { selected = data.top(front: f) }
            }
        }
    }

    // MARK: Data

    /// Last 35 days of workouts only (recovery needs days, sets the last 7, strength 28).
    private func load() {
        let since = Calendar.current.date(byAdding: .day, value: -35, to: .now) ?? .now
        let d = FetchDescriptor<TrainingSession>(predicate: #Predicate<TrainingSession> { $0.date >= since }, sortBy: [SortDescriptor(\.date)])
        let sessions = ((try? modelContext.fetch(d)) ?? []).filter(\.isCompleted)
        data = BodyLiveData.build(sessions)
        if selected == nil, let top = data.lastSessionTop {
            selected = top
            front = top.isFront
        }
    }

    // MARK: Colours per mode

    private func tint(_ r: BodyRegion) -> Color? {
        switch mode {
        case .recovery:
            let p = data.recovery[r] ?? 1
            return p >= 0.8 ? Pulse.positive : (p >= 0.5 ? Color(hex: "F5B544") : Pulse.critical)
        case .sets:
            guard let v = data.sets[r] else { return nil }
            if v.sets < v.lo { return Color(hex: "4F8CFF") }
            return v.sets > v.hi ? Pulse.energy : Pulse.positive
        case .strength:
            guard let g = data.strength[r] else { return nil }
            return g > 2 ? Pulse.positive : (g < -2 ? Pulse.critical : Pulse.textTertiary)
        }
    }

    private var colors: [BodyRegion: Color] {
        var out: [BodyRegion: Color] = [:]
        for r in BodyRegion.allCases { if let c = tint(r) { out[r] = c } }
        return out
    }

    /// The selected muscle glows fully, the others a little softer.
    private var levels: [BodyRegion: Double] {
        guard let s = selected else { return [:] }
        return Dictionary(BodyRegion.allCases.map { ($0, $0 == s ? 1.0 : 0.6) }, uniquingKeysWith: { a, _ in a })
    }

    // MARK: Pieces

    private var modeChips: some View {
        HStack(spacing: 8) {
            ForEach(Mode.allCases, id: \.self) { m in
                let on = m == mode
                Button { Haptics.select(); withAnimation(.easeOut(duration: 0.2)) { mode = m } } label: {
                    Text(verbatim: title(m)).font(.pulse(size: 14, weight: .semibold))
                        .foregroundColor(on ? Pulse.canvasFallback : Pulse.textPrimary)
                        .padding(.horizontal, 14).frame(minHeight: 44)
                        .background(Capsule().fill(on ? Pulse.textPrimary : Pulse.ink.opacity(0.08)))
                }
                .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
        }
    }

    private func title(_ m: Mode) -> String {
        switch m {
        case .recovery: return NCopy.t("Recovery", "Bərpa")
        case .sets: return NCopy.t("Sets this week", "Bu həftə set")
        case .strength: return NCopy.t("Strength", "Güc")
        }
    }

    private var legend: some View {
        let items: [(Color, String)] = {
            switch mode {
            case .recovery: return [(Pulse.positive, NCopy.t("Ready", "Hazır")), (Color(hex: "F5B544"), NCopy.t("Recovering", "Bərpa olur")),
                                    (Pulse.critical, NCopy.t("Tired", "Yorğun"))]
            case .sets: return [(Color(hex: "4F8CFF"), NCopy.t("Low", "Az")), (Pulse.positive, NCopy.t("Ideal", "İdeal")), (Pulse.energy, NCopy.t("High", "Çox"))]
            case .strength: return [(Pulse.positive, NCopy.t("Up", "Artır")), (Pulse.textTertiary, NCopy.t("Steady", "Sabit")),
                                    (Pulse.critical, NCopy.t("Down", "Düşür"))]
            }
        }()
        return HStack(spacing: 16) {
            ForEach(items.indices, id: \.self) { i in
                HStack(spacing: 6) {
                    Circle().fill(items[i].0).frame(width: 10, height: 10)
                    Text(verbatim: items[i].1).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func muscleCard(_ r: BodyRegion) -> some View {
        let rec = Int(((data.recovery[r] ?? 1) * 100).rounded())
        let v = data.sets[r]
        let g = data.strength[r]
        return VStack(alignment: .leading, spacing: 12) {
            Text(verbatim: BodyLiveData.name(r)).font(.pulse(size: 20, weight: .bold)).foregroundColor(Pulse.textPrimary)
            HStack(spacing: 12) {
                stat(NCopy.f("%lld%%", "%lld%%", rec), NCopy.t("Recovery", "Bərpa"))
                stat(v.map { "\($0.sets)" } ?? "–", v.map { NCopy.f("Sets · ideal %lld–%lld", "Set · ideal %lld–%lld", $0.lo, $0.hi) } ?? NCopy.t("Sets", "Set"))
                stat(g.map { String(format: "%+.0f%%", $0) } ?? "–", NCopy.t("Strength · 4 wk", "Güc · 4 həftədə"))   // preflight-ok: number only
            }
            if let line = line(r, rec: rec, v: v) {
                Text(verbatim: line).font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface(radius: 20, padding: 16)
        .transition(.opacity)
    }

    private func line(_ r: BodyRegion, rec: Int, v: BodyLiveData.SetInfo?) -> String? {
        if let v, v.sets < v.lo { return NCopy.f("Under-trained: %lld sets this week", "Az işlənir: bu həftə %lld set", v.sets) }
        if rec >= 100 { return NCopy.t("Fully recovered", "Tam bərpa olub") }
        if let h = data.hoursToReady[r], h > 0 { return NCopy.f("Ready in about %lld h", "Təxminən %lld saata hazır", h) }
        return nil
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 4) {
            Text(verbatim: value).font(.pulse(size: 20, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
                .lineLimit(1).minimumScaleFactor(0.7)
            Text(verbatim: label).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(2)
                .multilineTextAlignment(.center).minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, minHeight: 56)
        .padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Pulse.ink.opacity(0.05)))
    }

    private func linkRow(icon: String, _ title: String, action: @escaping () -> Void) -> some View {
        Button { Haptics.select(); action() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.energyText)
                    .frame(width: 32)
                Text(verbatim: title).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textTertiary)
            }
            .frame(minHeight: 44)
            .pulseSurface(radius: 16, padding: 12)
        }
        .buttonStyle(.plain)
    }

    private func share() {
        let poster = BodyFigureView(isFront: front, regionColors: colors, fillOpacity: 0.75, height: 600, art: .own)
            .padding(24).background(Pulse.canvasFallback)
        let r = ImageRenderer(content: poster)
        r.scale = 2
        if let img = r.uiImage { shareItems = [img] }
    }
}

// MARK: - Numbers per muscle (from the existing engines; nothing stored)

struct BodyLiveData {
    struct SetInfo { let sets: Int; let lo: Int; let hi: Int }

    var recovery: [BodyRegion: Double] = [:]      // 0...1, untrained = 1
    var hoursToReady: [BodyRegion: Int] = [:]
    var sets: [BodyRegion: SetInfo] = [:]
    var strength: [BodyRegion: Double] = [:]      // % over 4 weeks
    var lastSessionTop: BodyRegion? = nil

    static let empty = BodyLiveData()

    /// Same groups as VolumeLandmarkEngine's buckets; forearms, lower back and neck have no published landmark.
    static func bucket(_ r: BodyRegion) -> String? {
        switch r {
        case .chest: return "Chest"
        case .back: return "Back"
        case .quads: return "Quads"
        case .hamstrings: return "Hamstrings"
        case .glutes: return "Glutes"
        case .calves: return "Calves"
        case .biceps: return "Biceps"
        case .triceps: return "Triceps"
        case .abs: return "Core"
        case .frontDelts: return "Shoulders"
        case .rearDelts: return "Rear Delts"
        case .forearms, .lowerBack, .neck: return nil
        }
    }

    static func name(_ r: BodyRegion) -> String { MuscleNames.display(bucket(r) ?? r.displayName) }

    /// Hours a muscle needs after a session (same rule as the freshness map: big 72, shoulders 56, small 48; ×1.2 after 6+ sets).
    private static func baseHours(_ r: BodyRegion) -> Double {
        switch r {
        case .chest, .back, .quads, .hamstrings, .glutes, .lowerBack: return 72
        case .frontDelts, .rearDelts: return 56
        default: return 48
        }
    }

    func top(front: Bool) -> BodyRegion? {
        sets.filter { $0.key.isFront == front }.max { $0.value.sets < $1.value.sets }?.key
    }

    static func build(_ sessions: [TrainingSession], now: Date = .now) -> BodyLiveData {
        var d = BodyLiveData()
        // Recovery: last session that worked each muscle.
        var last: [BodyRegion: (Date, Double)] = [:]
        for s in sessions {
            for (r, v) in MuscleWork.sets(for: s) where v > 0 {
                if let l = last[r], l.0 >= s.date { continue }
                last[r] = (s.date, v)
            }
        }
        for r in BodyRegion.allCases {
            guard let (date, v) = last[r] else { d.recovery[r] = 1; continue }
            let need = baseHours(r) * (v > 6 ? 1.2 : 1)
            let since = now.timeIntervalSince(date) / 3600
            d.recovery[r] = min(1, max(0, since / need))
            d.hoursToReady[r] = max(0, Int((need - since).rounded(.up)))
        }
        // Sets this week vs ideal (MEV–MAV high).
        let vols = Dictionary(VolumeLandmarkEngine.weeklyVolume(sessions: sessions, now: now).map { ($0.muscleGroup, $0) },
                              uniquingKeysWith: { a, _ in a })
        for r in BodyRegion.allCases {
            guard let b = bucket(r), let lm = VolumeLandmarkEngine.landmarks[b] else { continue }
            d.sets[r] = SetInfo(sets: vols[b]?.sets ?? 0, lo: lm.mev, hi: lm.mavHigh)
        }
        // Strength over 4 weeks.
        let strength = Dictionary(MonthlyMuscleProgress.results(sessions: sessions, now: now).map { ($0.muscle, $0.changePercent) },
                                  uniquingKeysWith: { a, _ in a })
        for r in BodyRegion.allCases { if let b = bucket(r), let g = strength[b] { d.strength[r] = g } }
        // Default selection: the muscle trained most in the last session.
        if let lastSession = sessions.max(by: { $0.date < $1.date }) {
            d.lastSessionTop = MuscleWork.sets(for: lastSession).max { $0.value < $1.value }?.key
        }
        return d
    }
}
