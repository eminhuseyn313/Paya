import SwiftUI
import SwiftData

// MARK: - Məşq C building blocks (approved prototype "C · Siyahı")
// Card: his render with today's muscles · name + focus · Hazırlıq ring → Niyə.
// One meta line, version segment Yüngül · Tam · Bərpa, chips that each act.

/// The three versions of today's workout.
enum TrainVersion: Hashable { case light, full, recovery }

/// Muscle regions trained today with their set counts (the list below shows the same numbers).
struct TrainMuscleCount: Hashable {
    let region: BodyRegion
    let sets: Int
}

enum TrainMuscles {
    static func setCounts(_ exercises: [ExerciseDefinition]) -> [TrainMuscleCount] {
        var out: [BodyRegion: Int] = [:]
        for ex in exercises {
            for r in Set(MuscleActivationEngine.regions(for: ex.muscleGroup)) { out[r, default: 0] += max(1, ex.sets) }
        }
        return out.sorted { $0.value == $1.value ? $0.key.rawValue < $1.key.rawValue : $0.value > $1.value }
            .map { TrainMuscleCount(region: $0.key, sets: $0.value) }
    }

    static func colors(_ exercises: [ExerciseDefinition], color: Color) -> [BodyRegion: Color] {
        var map: [BodyRegion: Color] = [:]
        for c in setCounts(exercises) { map[c.region] = color }
        return map
    }

    static func levels(_ exercises: [ExerciseDefinition]) -> [BodyRegion: Double] {
        let counts = setCounts(exercises)
        let top = Double(max(1, counts.first?.sets ?? 1))
        var out: [BodyRegion: Double] = [:]
        for c in counts { out[c.region] = max(0.45, Double(c.sets) / top) }
        return out
    }
}

/// Small picture of his render with today's muscles lit. Shows the side that has more work.
struct TrainDayThumb: View {
    let exercises: [ExerciseDefinition]
    let color: Color
    var height: CGFloat = 112

    var body: some View {
        let counts = TrainMuscles.setCounts(exercises)
        let front = counts.filter { $0.region.isFront }.reduce(0) { $0 + $1.sets }
        let back = counts.filter { !$0.region.isFront }.reduce(0) { $0 + $1.sets }
        return BodyFigure(isFront: front >= back,
                          regionColors: TrainMuscles.colors(exercises, color: HomeBodyHero.protoRed),
                          fillOpacity: 0.9, height: height,
                          art: .own, regionLevels: TrainMuscles.levels(exercises))
            .frame(width: height * 0.62, height: height)
            .clipped()
            .background(
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(RadialGradient(colors: [color.opacity(0.22), Color.clear], center: .center, startRadius: 4, endRadius: height * 0.7))
            )
            .contentShape(Rectangle())
    }
}

/// Hazırlıq ring with today's score (same number as Əsas).
struct TrainScoreRing: View {
    let score: Int
    var size: CGFloat = 54
    /// QA Dec 31: false when readiness has no real input: the ring stays empty and shows "—", not 72/75.
    var hasData: Bool = true

    var body: some View {
        let tint = Pulse.scoreTint(.recovery, Double(score))
        return ZStack {
            Circle().stroke(Pulse.ink.opacity(0.08), lineWidth: 5)
            Circle().trim(from: 0, to: hasData ? Double(score) / 100 : 0)
                .stroke(tint, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
            Text(verbatim: hasData ? "\(score)" : "—")
                .font(.pulse(size: 16, weight: .heavy, design: .rounded)).monospacedDigit()
                .foregroundColor(Pulse.textPrimary)
        }
        .frame(width: size, height: size)
    }
}

/// One small capsule. Every chip on the Məşq card does something when tapped.
struct TrainChip: View {
    let text: String
    var icon: String? = nil
    var tint: Color = Pulse.textSecondary
    var on = false
    let action: () -> Void

    var body: some View {
        Button { Haptics.select(); action() } label: {
            HStack(spacing: 5) {
                if let icon { Image(systemName: icon).font(.pulse(size: 12, weight: .bold)) }
                Text(verbatim: text).font(.pulse(size: 13, weight: .semibold)).lineLimit(1)
            }
            .foregroundColor(on ? Pulse.onFill : tint)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(Capsule().fill(on ? tint : tint.opacity(0.14)))
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
    }
}

/// "Niyə" sheet for the Məşq card: score, the call, its reasons, one button to make today light.
struct TrainWhySheet: View {
    let state: TodayState
    let isLight: Bool
    let makeLight: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SheetHeroRing(progress: Double(state.score) / 100,
                                  tint: Pulse.scoreTint(.recovery, Double(state.score)),
                                  big: "\(state.score)", word: state.scoreWord)
                    Text(verbatim: state.call.word)
                        .font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity, alignment: .center)
                    Text(verbatim: state.call.sentence)
                        .font(.pulse(size: 15)).foregroundColor(Pulse.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if !state.reasons.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(state.reasons, id: \.self) { r in
                                HStack(spacing: 10) {
                                    Circle().fill(Pulse.energy).frame(width: 7, height: 7)
                                    Text(verbatim: r).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                                }
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Pulse.surfaceFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                    }
                    if !isLight {
                        Button { makeLight(); dismiss() } label: {
                            Text(Tr.t("Make it light"))
                                .font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.onFill)
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .background(Capsule().fill(Pulse.energy))
                        }
                        .buttonStyle(PulsePress())
                    }
                }
                .padding(20)
            }
            .navigationTitle(Tr.t("Why"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// Full front/back view of today's muscles on his render, with a turn button and set counts.
struct TrainMuscleSheet: View {
    let exercises: [ExerciseDefinition]
    let color: Color
    @State private var front = true
    @State private var angle: Double = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let counts = TrainMuscles.setCounts(exercises)
        let first = counts.filter { $0.region.isFront }.reduce(0) { $0 + $1.sets }
        let second = counts.filter { !$0.region.isFront }.reduce(0) { $0 + $1.sets }
        return NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    BodyFigure(isFront: front,
                               regionColors: TrainMuscles.colors(exercises, color: HomeBodyHero.protoRed),
                               fillOpacity: 0.9, height: 400,
                               art: .own, regionLevels: TrainMuscles.levels(exercises))
                        .rotation3DEffect(.degrees(angle), axis: (x: 0, y: 1, z: 0), perspective: 0.5)
                        .frame(maxWidth: .infinity)
                    Button { turn() } label: {
                        Label(front ? Tr.t("Show back") : Tr.t("Show front"), systemImage: "arrow.triangle.2.circlepath")
                            .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                            .padding(.horizontal, 18).frame(minHeight: 44)
                            .background(Capsule().fill(Pulse.ink.opacity(0.08)))
                    }
                    .buttonStyle(.plain)
                    TrainMuscleChips(counts: counts, color: color)
                    // The earlier muscle map stays available here (nothing removed).
                    TodayMuscleMap(exercises: exercises, color: color)
                }
                .padding(20)
            }
            .navigationTitle(Tr.t("Muscles today"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(Tr.t("Done")) { dismiss() } } }
            .onAppear { front = first >= second }
        }
    }

    private func turn() {
        Haptics.light()
        withAnimation(.easeIn(duration: 0.18)) { angle = 90 }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.18) {
            front.toggle(); angle = -90
            withAnimation(.easeOut(duration: 0.22)) { angle = 0 }
        }
    }
}

/// "Biseps 4 · Sinə 3 …": one chip per muscle with today's set count.
struct TrainMuscleChips: View {
    let counts: [TrainMuscleCount]
    let color: Color
    var onTap: (() -> Void)? = nil

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(counts, id: \.region) { c in
                    Button { onTap?() } label: {
                        HStack(spacing: 6) {
                            Text(verbatim: Tr.t(c.region.displayName))
                            Text(verbatim: "\(c.sets)").monospacedDigit().foregroundColor(Pulse.textPrimary)
                        }
                        .font(.pulse(size: 13, weight: .semibold)).foregroundColor(color)
                        .padding(.horizontal, 12).frame(minHeight: 34)
                        .background(Capsule().fill(color.opacity(0.14)))
                        .frame(minHeight: 44)
                    }
                    .buttonStyle(.plain)
                    .disabled(onTap == nil)
                }
            }
        }
    }
}

/// Row with an icon, a title, an optional value and a chevron (Plan və Məşqçi, Hərəkət kitabxanası).
struct TrainLinkRow: View {
    let icon: String
    let tint: Color
    let title: String
    var value: String? = nil
    var dot = false
    var grouped = false   // Dec 30: inside a TrainRowGroup card (one card, hairlines between rows)
    let action: () -> Void

    var body: some View {
        Button { Haptics.select(); action() } label: {
            HStack(spacing: 12) {
                Image(systemName: icon).font(.pulse(size: 18, weight: .semibold)).foregroundColor(tint)
                    .frame(width: 30)
                Text(verbatim: title).font(.pulse(size: 16, weight: .semibold)).foregroundColor(Pulse.textPrimary)
                if dot { Circle().fill(Pulse.energy).frame(width: 8, height: 8) }
                Spacer(minLength: 4)
                if let value {
                    Text(verbatim: value).font(.pulse(size: 14)).foregroundColor(Pulse.textTertiary).monospacedDigit()
                }
                Image(systemName: "chevron.right").font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: 52)
            .modifier(TrainRowSurface(grouped: grouped))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
    }
}

/// A row draws its own card unless it sits in a TrainRowGroup.
struct TrainRowSurface: ViewModifier {
    let grouped: Bool
    func body(content: Content) -> some View {
        if grouped { content } else { content.pulseSurface(padding: 0) }
    }
}

/// Dec 30 (Emin: "Bad design still"): rows sit together in ONE card with hairlines, like the approved
/// Məşq mock and Apple Settings, instead of a tall stack of same-looking separate cards.
struct TrainRowGroup<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            Group(subviews: content) { rows in
                ForEach(Array(rows.enumerated()), id: \.offset) { i, row in
                    if i > 0 { Divider().padding(.leading, 58) }
                    row
                }
            }
        }
        .pulseSurface(padding: 0)
    }
}

/// "4 gün öncə" / "Bu gün" in the app language.
func trainAgoText(_ date: Date) -> String {
    let cal = Calendar.current
    let days = cal.dateComponents([.day], from: cal.startOfDay(for: date), to: cal.startOfDay(for: .now)).day ?? 0
    if days <= 0 { return Tr.t("Today") }
    let lang = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
    let f = RelativeDateTimeFormatter()
    f.dateTimeStyle = .named
    f.unitsStyle = .full
    if lang != "system" { f.locale = Locale(identifier: lang) }
    return f.localizedString(from: DateComponents(day: -days))
}

/// Canlı məşq D+F hero: his render with the worked muscles glowing, name, "Set n / N", muscle.
/// Tap opens the full front/back view.
struct TrainLiveHero: View {
    let exercise: ExerciseDefinition
    let setNumber: Int
    let setTotal: Int
    let color: Color
    @State private var showMap = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        // Dec 30 (Emin: "Böyük şəkil: Böyük"): the exercise's own library photos, big, the two frames
        // alternating like the exercise cards. A tap still opens the muscle map. No photo → the old card.
        let lib = ExerciseLibraryMatcher.match(name: exercise.name)
        let urls = lib?.imageURLs ?? []
        Group {
            if !urls.isEmpty || lib?.thumbnailURL != nil || lib?.localIllustrationAssetName != nil {
                bigPhoto(lib: lib, urls: urls)
            } else {
                smallCard
            }
        }
        .onAppear { ExerciseDatabase.shared.loadIfNeeded() }   // Dec 30: photos need the exercise library; it was only loaded when the library screen opened
    }

    private func bigPhoto(lib: Exercise?, urls: [URL]) -> some View {
        Button { Haptics.light(); showMap = true } label: {
            ZStack(alignment: .bottomLeading) {
                TimelineView(.periodic(from: .now, by: 1.2)) { ctx in
                    let frame = (reduceMotion || urls.count < 2) ? 0 : Int(ctx.date.timeIntervalSinceReferenceDate / 1.2) % 2
                    let url: URL? = urls.isEmpty ? lib?.thumbnailURL : urls[min(frame, urls.count - 1)]
                    CachedAsyncImage(url: url, contentMode: .fill,
                                     targetSize: CGSize(width: 400, height: 300),
                                     localAssetName: lib?.localIllustrationAssetName)
                        .frame(maxWidth: .infinity)
                        .frame(height: 220)
                        .clipped()
                }
                LinearGradient(colors: [.clear, .black.opacity(0.65)], startPoint: .center, endPoint: .bottom)
                    .allowsHitTesting(false)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: Tr.exercise(exercise.name))
                        .font(.pulse(size: 22, weight: .bold, design: .rounded)).foregroundColor(.white)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text(verbatim: "\(Tr.f("Set %lld / %lld", setNumber, setTotal)) · \(MuscleNames.display(exercise.muscleGroup)) · \(exercise.repRange.display)")
                        .font(.pulse(size: 14, weight: .semibold)).monospacedDigit().foregroundColor(.white.opacity(0.9))
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                .padding(14)
            }
            .frame(height: 220)
            .background(Pulse.ink.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .accessibilityLabel(Text(verbatim: "\(Tr.exercise(exercise.name)), \(Tr.f("Set %lld / %lld", setNumber, setTotal))"))
        .sheet(isPresented: $showMap) { TrainMuscleSheet(exercises: [exercise], color: color) }
    }

    private var smallCard: some View {
        Button { Haptics.light(); showMap = true } label: {
            HStack(spacing: 14) {
                TrainDayThumb(exercises: [exercise], color: color, height: 96)
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Tr.exercise(exercise.name))
                        .font(.pulse(size: 18, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                        .lineLimit(2).minimumScaleFactor(0.8)
                    Text(verbatim: Tr.f("Set %lld / %lld", setNumber, setTotal))
                        .font(.pulse(size: 15, weight: .semibold)).monospacedDigit().foregroundColor(Pulse.energyText)
                    Text(verbatim: "\(MuscleNames.display(exercise.muscleGroup)) · \(exercise.repRange.display)")
                        .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(12)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Pulse.surfaceFallback))
            .contentShape(Rectangle())
        }
        .buttonStyle(PulsePress())
        .sheet(isPresented: $showMap) { TrainMuscleSheet(exercises: [exercise], color: color) }
    }
}
