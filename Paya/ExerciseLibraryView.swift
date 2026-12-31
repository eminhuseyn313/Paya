import SwiftUI
import Combine

struct ExerciseLibraryView: View {

    @Environment(\.dismiss) private var dismiss

    var db: ExerciseDatabase = .shared

    @State private var filter: ExerciseDatabase.Filter = ExerciseDatabase.Filter()
    @State private var selectedExercise: Exercise? = nil
    @State private var results: [Exercise] = []
    @State private var recomputeTask: Task<Void, Never>? = nil
    /// Prefetch + scroll bookkeeping. A plain class, so changing it never redraws the list
    /// (the old @State Set redrew every row each time one photo started or finished loading).
    @State private var memo = LibraryScrollMemo()
    @State private var byBody = false
    @AppStorage("paya_library_big_cards") private var bigCards = true
    @State private var muscleCounts: [String: Int] = [:]
    @State private var headerHidden = false   // Dec 25: filters slide away while scrolling down

    func recomputeResults() {
        recomputeTask?.cancel()
        recomputeTask = Task {
            // Debounce ~150ms so rapid typing/chip taps don't stack up
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            let filtered = db.filtered(filter)
            if Task.isCancelled { return }
            // Dec 27: exercises starred on their page come first.
            let favs = Set(ExerciseExtras.favourites)
            results = favs.isEmpty ? filtered
                : filtered.filter { favs.contains($0.name.lowercased()) } + filtered.filter { !favs.contains($0.name.lowercased()) }
        }
    }

    /// Warms the image cache for the next rows at the exact size each row draws
    /// (big cards: both photos at card size; compact rows: one 60 pt thumbnail).
    /// The old code fetched 60 pt thumbnails even in big-card mode, which the cards never use.
    private func prefetch(after index: Int) {
        // Dec 30 (Emin: "loading is very slow"): look further ahead, and fetch 3D clips early too.
        let ahead = bigCards ? 8 : 12
        let size = bigCards ? ExerciseBigCard.photoSize : CGSize(width: 60, height: 60)
        if memo.requested.count > 1_500 { memo.requested.removeAll() }
        for offset in 1...ahead {
            let i = index + offset
            guard i < results.count else { break }
            let ex = results[i]
            let urls: [URL]
            if bigCards {
                urls = Array(ex.imageURLs.prefix(2))
            } else if ex.localIllustrationAssetName == nil, let thumb = ex.thumbnailURL {
                urls = [thumb]
            } else {
                urls = []
            }
            for url in urls {
                guard memo.requested.insert("\(url.absoluteString)|\(Int(size.width))").inserted else { continue }
                Task { _ = await ImageCache.shared.load(from: url, targetSize: size) }
            }
            // A card with no photo or drawing shows its 3D picture. Its clip downloads here, a few cards
            // before it scrolls in, so the card only has to take the picture (one at a time, on screen).
            if urls.isEmpty, ex.localIllustrationAssetName == nil, offset <= 4,
               memo.requested.insert("3d|" + ex.name).inserted,
               let clip = Exercise3DStore.shared.exercise(for: ex.name),
               !Exercise3DStore.shared.isReady(clip) {
                Task(priority: .utility) { _ = await Exercise3DStore.shared.download(clip) }
            }
        }
    }

    /// Search and filters hide after ~40 pt of scrolling down and come back after ~40 pt up
    /// (or near the top). State changes only when the flag really flips, so scrolling itself
    /// never redraws the list. Flips right after a flip are ignored: hiding the header resizes
    /// the list, which moves the offset a little and used to bounce the header in and out.
    private func updateHeader(offset new: CGFloat) {
        let now = Date()
        let hide: Bool
        if new < 40 {
            memo.anchorY = new
            hide = false
        } else if now.timeIntervalSince(memo.lastFlip) < 0.4 {
            memo.anchorY = new
            return
        } else if headerHidden {
            memo.anchorY = max(memo.anchorY, new)
            guard memo.anchorY - new > 40 else { return }
            memo.anchorY = new
            hide = false
        } else {
            memo.anchorY = min(memo.anchorY, new)
            guard new - memo.anchorY > 40 else { return }
            memo.anchorY = new
            hide = true
        }
        guard hide != headerHidden else { return }
        memo.lastFlip = now
        withAnimation(.easeOut(duration: 0.2)) { headerHidden = hide }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()

            VStack(spacing: 0) {

                Picker("", selection: $byBody) {
                    Text(Tr.t("Muscle cards")).tag(false)
                    Text(Tr.t("Body map")).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.top, 8)

                if byBody {
                    BodyExerciseBrowser(db: db) { ex in selectedExercise = ex }
                } else {
                // Dec 25 (Emin): search, filters and muscle tiles slide away while scrolling down
                // and come back on the first scroll up.
                if !headerHidden {
                // Search
                LibrarySearchBar(text: $filter.query)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                // Filter chips
                LibraryFilterChips(filter: $filter, db: db)
                    .padding(.bottom, 4)

                // Swipe left / right to pick the muscle, then browse its exercises below.
                MuscleSwipeBar(muscles: db.allMuscles, selected: $filter.muscle, counts: muscleCounts)
                    .fixedSize(horizontal: false, vertical: true)
                }

                // Header
                HStack {
                    if let error = db.loadError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.criticalText)
                    } else {
                        // One count line: "58 exercises · Biceps".
                        Text(verbatim: filter.muscle.map { Tr.f("%lld exercises · %@", results.count, LibraryText.value($0)) }
                             ?? Tr.f("%lld exercises", results.count))
                            .font(.pulse(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                    if !filter.isEmpty {
                        Button {
                            filter = ExerciseDatabase.Filter()
                            Haptics.light()
                        } label: {
                            Text("Clear all")
                                .font(.pulse(size: 13, weight: .semibold))
                                .foregroundColor(Pulse.aiText)
                                .frame(minHeight: 44)
                        }
                    }
                    // Two small switches replace two full-width rows.
                    Button {
                        db.showOnlyRecommended.toggle()
                        Haptics.light()
                    } label: {
                        Image(systemName: db.showOnlyRecommended ? "checkmark.seal.fill" : "checkmark.seal")
                            .font(.pulse(size: 17, weight: .semibold))
                            .foregroundColor(db.showOnlyRecommended ? Pulse.warning : Pulse.textSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(db.showOnlyRecommended ? Tr.t("Recommended only") : Tr.t("Show all exercises"))
                    Button {
                        bigCards.toggle()
                        Haptics.light()
                    } label: {
                        Image(systemName: bigCards ? "list.bullet" : "rectangle.grid.1x2")
                            .font(.pulse(size: 17, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary)
                            .frame(width: 44, height: 44)
                    }
                    .accessibilityLabel(bigCards ? Tr.t("Compact list") : Tr.t("Big cards"))
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 4)

                // Results
                if results.isEmpty {
                    LibraryEmptyState(
                        filter: filter,
                        hasError: db.loadError != nil,
                        isLoading: db.isLoading
                    )
                } else {
                    ScrollView {
                                            LazyVStack(spacing: bigCards ? HomeSpace.cardGap : HomeSpace.gridGap) {   // Dec 30 spacing rule (was 14 / 8)
                                                ForEach(Array(results.enumerated()), id: \.element.id) { index, exercise in
                                                    Group {
                                                        if bigCards {
                                                            ExerciseBigCard(exercise: exercise) { selectedExercise = exercise }
                                                        } else {
                                                            ExerciseRow(exercise: exercise) { selectedExercise = exercise }
                                                        }
                                                    }
                                                    .onAppear { prefetch(after: index) }
                                                }
                                            }
                                            .padding(.horizontal, 16)
                                            .padding(.bottom, 20)
                                        }
                                        .onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y } action: { _, new in
                                            updateHeader(offset: new)
                                        }
                }
                }
            }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text("Exercise Library")
                        .font(.pulse(size: 17, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            .sheet(item: $selectedExercise) { exercise in
                ExerciseDetailView(exercise: exercise)
            }
        }
        .onAppear {
                    db.loadIfNeeded()
                    recomputeResults()
                }
                // Re-run once the database finishes loading (counts were 0 when it loaded late).
                .task(id: db.isLoaded) {
                    muscleCounts = db.muscleCounts()
                }
                .onChange(of: filter) { _, _ in
                    recomputeResults()
                }
                .onChange(of: db.isLoaded) { _, _ in
                    recomputeResults()
                }
                .onChange(of: db.showOnlyRecommended) { _, _ in
                    recomputeResults()
                    muscleCounts = db.muscleCounts()   // Dec 31: tile counts followed the old switch ("Bud xarici · 1")
                }
    }
}

// MARK: - Recommended Toggle Row

struct RecommendedToggleRow: View {
    @Bindable var db: ExerciseDatabase
    /// Dec 31: off where a count line below already shows the number ("cəmi 1116" and "1116 hərəkət" twice).
    var showsCount = true

    var body: some View {
        HStack(spacing: 10) {
            Button {
                db.showOnlyRecommended.toggle()
                Haptics.light()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: db.showOnlyRecommended ? "checkmark.seal.fill" : "checkmark.seal")
                        .font(.pulse(.caption))
                    Text(db.showOnlyRecommended ? Tr.t("Recommended only") : Tr.t("Show all exercises"))
                        .font(.pulse(size: 13, weight: .semibold))
                }
                .foregroundColor(db.showOnlyRecommended ? Pulse.onFill : .primary)
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .frame(minHeight: 44)
                .background(db.showOnlyRecommended
                    ? Pulse.warning
                    : Pulse.surfaceFallback)
                .clipShape(Capsule())
            }

            if db.isLoaded && showsCount {
                Text(db.showOnlyRecommended
                     ? Tr.f("%lld essentials", db.recommendedCount)
                     : Tr.f("%lld total", db.totalCuratedCount))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            Spacer()
        }
    }
}

// MARK: - Search Bar

struct LibrarySearchBar: View {
    @Binding var text: String
    @FocusState private var isFocused: Bool

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .foregroundColor(Pulse.textTertiary)
            TextField("Search exercises, muscles, equipment", text: $text)
                .focused($isFocused)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
            if !text.isEmpty {
                Button {
                    text = ""
                } label: {
                    Image(systemName: "xmark.circle.fill")
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .payaCard(padding: 10)
    }
}

// MARK: - Filter Chips

struct LibraryFilterChips: View {
    @Binding var filter: ExerciseDatabase.Filter
    var db: ExerciseDatabase

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                Menu {
                    Button(Tr.t("All muscles")) { filter.muscle = nil }
                    Divider()
                    ForEach(db.allMuscles, id: \.self) { muscle in
                        Button(LibraryText.value(muscle)) { filter.muscle = muscle }
                    }
                } label: {
                    ChipLabel(
                        text: filter.muscle.map { LibraryText.value($0) } ?? Tr.t("Muscle"),
                        isActive: filter.muscle != nil
                    )
                }

                Menu {
                    Button(Tr.t("All equipment")) { filter.equipment = nil }
                    Divider()
                    ForEach(db.allEquipment, id: \.self) { eq in
                        Button(LibraryText.value(eq)) { filter.equipment = eq }
                    }
                } label: {
                    ChipLabel(
                        text: filter.equipment.map { LibraryText.value($0) } ?? Tr.t("Equipment"),
                        isActive: filter.equipment != nil
                    )
                }

                Menu {
                    Button(Tr.t("All levels")) { filter.level = nil }
                    Divider()
                    ForEach(db.allLevels, id: \.self) { level in
                        Button(LibraryText.value(level)) { filter.level = level }
                    }
                } label: {
                    ChipLabel(
                        text: filter.level.map { LibraryText.value($0) } ?? Tr.t("Level"),
                        isActive: filter.level != nil
                    )
                }

                Menu {
                    Button(Tr.t("All categories")) { filter.category = nil }
                    Divider()
                    ForEach(db.allCategories, id: \.self) { cat in
                        Button(LibraryText.value(cat)) { filter.category = cat }
                    }
                } label: {
                    ChipLabel(
                        text: filter.category.map { LibraryText.value($0) } ?? Tr.t("Category"),
                        isActive: filter.category != nil
                    )
                }
            }
            .padding(.horizontal, 16)
        }
    }
}

struct ChipLabel: View {
    var text: String
    var isActive: Bool

    var body: some View {
        HStack(spacing: 4) {
            Text(text)
                .font(.pulse(size: 13, weight: .semibold))
            Image(systemName: "chevron.down")
                .font(.pulse(size: 13, weight: .bold))
        }
        .foregroundColor(isActive ? Pulse.onFill : Pulse.textPrimary)
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(isActive ? Pulse.ai : Pulse.surfaceFallback)
        .clipShape(Capsule())
    }
}

// MARK: - Row

struct ExerciseRow: View {
    let exercise: Exercise
    var isAdded: Bool = false
    var onTap: () -> Void
    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                Exercise3DThumbnail(name: exercise.name,
                                    hasPicture: !(exercise.thumbnailURL == nil && exercise.localIllustrationAssetName == nil)) {
                Group {
                    if exercise.thumbnailURL == nil && exercise.localIllustrationAssetName == nil {
                        MusclePlaceholder(muscle: exercise.primaryMuscles.first ?? "")
                    } else {
                        // Muscle icon sits underneath so a failed or blank image is never an empty box.
                        ZStack {
                            MusclePlaceholder(muscle: exercise.primaryMuscles.first ?? "")
                            CachedAsyncImage(
                                url: exercise.thumbnailURL,
                                contentMode: .fill,
                                targetSize: CGSize(width: 60, height: 60),
                                localAssetName: exercise.localIllustrationAssetName
                            )
                        }
                    }
                }
                }
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(exercise.name)
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                    }

                    Text(exercise.primaryMusclesLabel)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(1)

                    HStack(spacing: 4) {
                        LevelBadge(level: exercise.level)
                        if exercise.isRecommended { RecommendedBadge() }
                        if let eq = exercise.equipment {
                            Text(LibraryText.value(eq))
                                .font(.pulse(.caption))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Pulse.surfaceElevatedFallback)
                                .foregroundColor(Pulse.textTertiary)
                                .clipShape(Capsule())
                        }
                    }
                }

                Spacer()

                if isAdded {
                    Label(Tr.t("In today's workout"), systemImage: "checkmark.circle.fill")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.positive)
                } else {
                    Image(systemName: "chevron.right")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
            .payaCard(padding: 10)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }
}

struct LevelBadge: View {
    let level: String

    var color: Color {
        switch level.lowercased() {
        case "beginner":     return Pulse.positive
        case "intermediate": return Pulse.warning
        case "expert":       return Pulse.energy
        default:             return .secondary
        }
    }

    var body: some View {
        Text(LibraryText.value(level))
            .font(.pulse(size: 13, weight: .bold))
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.15))
            .foregroundColor(color)
            .clipShape(Capsule())
    }
}

// MARK: - Empty State

struct LibraryEmptyState: View {
    let filter: ExerciseDatabase.Filter
    let hasError: Bool
    let isLoading: Bool

    var body: some View {
        VStack(spacing: 14) {
            Spacer()
            if isLoading {
                ProgressView()
                    .scaleEffect(1.4)
                Text("Loading exercises…")
                    .font(.pulse(.headline))
                    .foregroundColor(Pulse.textTertiary)
            } else if hasError {
                Image(systemName: "exclamationmark.triangle")
                    .font(.pulse(size: 44))
                    .foregroundColor(Pulse.textTertiary)
                Text("Couldn't load exercises")
                    .font(.pulse(.headline))
                Text("Make sure exercises.json is added to the Paya target in Xcode.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            } else if !filter.query.isEmpty || !filter.isEmpty {
                Image(systemName: "magnifyingglass")
                    .font(.pulse(size: 44))
                    .foregroundColor(Pulse.textTertiary)
                Text("No exercises match")
                    .font(.pulse(.headline))
                Text("Try clearing some filters, or toggle 'Show all exercises'.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 40)
            }
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }
}


// MARK: - Muscle picker (swipe left / right) and big exercise card

struct MuscleSwipeBar: View {
    let muscles: [String]
    @Binding var selected: String?
    var counts: [String: Int] = [:]

    private func icon(_ m: String) -> String { MuscleStyle.symbol(m) }

    /// Each muscle gets its own colour so the cards are easy to tell apart at a glance.
    private func tint(_ m: String) -> Color { MuscleStyle.tint(m) }

    private func card(_ title: String, _ symbol: String, count: Int?, color: Color, isOn: Bool, action: @escaping () -> Void) -> some View {
        Button(action: { Haptics.select(); action() }) {
            VStack(alignment: .leading, spacing: 8) {
                Image(systemName: symbol)
                    .font(.pulse(size: 24, weight: .semibold))
                    .foregroundColor(isOn ? Pulse.onFill : color)
                Spacer(minLength: 0)
                Text(verbatim: title)
                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(isOn ? Pulse.onFill : Pulse.textPrimary)
                    .lineLimit(1).minimumScaleFactor(0.7)
                if let count {
                    Text(verbatim: "\(count)")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(isOn ? Pulse.onFill.opacity(0.7) : Pulse.textSecondary)
                }
            }
            .padding(12)
            .frame(width: 116, height: 112, alignment: .leading)
            .background(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .fill(isOn ? AnyShapeStyle(color) : AnyShapeStyle(color.opacity(0.14)))
            )
            .overlay(
                RoundedRectangle(cornerRadius: 20, style: .continuous)
                    .stroke(color.opacity(isOn ? 0 : 0.35), lineWidth: 1)
            )
            .scaleEffect(isOn ? 1.0 : 0.96)
            .animation(.spring(response: 0.3, dampingFraction: 0.75), value: isOn)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: title))
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: 10) {
                    card(Tr.t("All"), "square.grid.2x2", count: nil, color: Pulse.textSecondary, isOn: selected == nil) { selected = nil }
                        .id("all")
                    ForEach(muscles, id: \.self) { m in
                        card(LibraryText.value(m), icon(m), count: counts[m], color: tint(m), isOn: selected == m) { selected = m }
                            .id(m)
                    }
                }
                .padding(.horizontal, 16)
                .scrollTargetLayout()
            }
            .scrollTargetBehavior(.viewAligned)
            .onChange(of: selected) { _, new in
                withAnimation { proxy.scrollTo(new ?? "all", anchor: .center) }
            }
        }
    }
}

struct ExerciseBigCard: View {
    let exercise: Exercise
    var onTap: () -> Void
    @State private var frame = 0
    @State private var onScreen = false
    /// One shared timer for every card (was a new timer per card on every redraw, which froze scrolling).
    /// Dec 30 (Emin: "Just once GIF works, then stop. But it should be constantly working while scrolling"):
    /// `.common` run-loop mode, so the pictures keep moving while the list scrolls. Only the few cards on
    /// screen change frame (onScreen), and both pictures are already decoded, so a tick is cheap.
    static let ticker = Timer.publish(every: 1.2, on: .main, in: .common).autoconnect()
    /// Size the card photos are decoded at (also used by the library's prefetch).
    static let photoSize = CGSize(width: 420, height: 252)

    /// The exercise database has two photos per move (start and end position).
    /// Fading between them every ~1 s shows the movement. They are photos, not a real GIF.
    /// Worked out once per card (was rebuilt about 10 times on every redraw).
    private let urls: [URL]

    init(exercise: Exercise, onTap: @escaping () -> Void) {
        self.exercise = exercise
        self.onTap = onTap
        self.urls = Array(exercise.imageURLs.prefix(2))
    }

    /// Dec 25: still 3D picture on top for moves with a 3D model and no picture (Exercise3DThumbnail.swift).
    private var demo: some View {
        Exercise3DThumbnail(name: exercise.name,
                            hasPicture: !(urls.isEmpty && exercise.localIllustrationAssetName == nil)) {
            photoDemo
        }
    }

    @ViewBuilder private var photoDemo: some View {
        ZStack {
            if !(urls.isEmpty && exercise.localIllustrationAssetName == nil) {
                MusclePlaceholder(muscle: exercise.primaryMuscles.first ?? "", iconSize: 56)
            }
            if urls.isEmpty && exercise.localIllustrationAssetName == nil {
                MusclePlaceholder(muscle: exercise.primaryMuscles.first ?? "", iconSize: 56)
            } else if urls.isEmpty {
                CachedAsyncImage(url: nil, contentMode: .fill, targetSize: Self.photoSize,
                                 localAssetName: exercise.localIllustrationAssetName)
            } else {
                ForEach(Array(urls.enumerated()), id: \.offset) { i, u in
                    CachedAsyncImage(url: u, contentMode: .fill, targetSize: Self.photoSize)
                        .opacity(i == frame % urls.count ? 1 : 0)
                }
            }
            if urls.count > 1 {
                VStack {
                    Spacer()
                    HStack(spacing: 5) {
                        ForEach(0..<urls.count, id: \.self) { i in
                            Capsule().fill(Pulse.ink.opacity(i == frame % urls.count ? 0.95 : 0.35))
                                .frame(width: i == frame % urls.count ? 18 : 6, height: 6)
                        }
                    }
                    .padding(.bottom, 10)
                }
            }
        }
        .animation(.easeInOut(duration: 0.35), value: frame)
    }

    var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 0) {
                demo
                    .frame(maxWidth: .infinity)
                    .frame(height: 230)
                    .clipped()

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Text(exercise.name)
                            .font(.pulse(size: 18, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .multilineTextAlignment(.leading)
                            .lineLimit(2)
                        if exercise.isRecommended { RecommendedBadge() }
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right")
                            .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)
                    }
                    HStack(spacing: 8) {
                        Text(exercise.primaryMusclesLabel)
                            .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                        if let eq = exercise.equipment {
                            Text("·").foregroundColor(Pulse.textTertiary)
                            Text(LibraryText.value(eq))
                                .font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary).lineLimit(1)
                        }
                        Spacer(minLength: 0)
                        LevelBadge(level: exercise.level)
                    }
                }
                .padding(14)
            }
            .background(Pulse.surfaceFallback)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onAppear { onScreen = true }
        .onDisappear { onScreen = false }
        .onReceive(Self.ticker) { _ in if onScreen, urls.count > 1 { frame += 1 } }
    }
}


// MARK: - Library text (translated values) and silhouette placeholder

/// The exercise database stores level / category / equipment / muscle as raw English words.
/// Every one of them goes through here so the screen is translated, never half English.
/// Muscle names live under their own keys ("muscle.Back") so they never collide with UI words
/// that share the English text ("Back" = the Back button = "Geri").
enum MuscleName {
    static func t(_ raw: String) -> String {
        let k = "muscle." + raw
        let v = Tr.t(k)
        return v == k ? Tr.t(raw) : v
    }
}

enum LibraryText {
    static func value(_ raw: String?) -> String {
        guard let raw, !raw.isEmpty else { return Tr.t("Unknown") }
        let cap = raw.capitalized
        let v = MuscleName.t(cap)
        return v == cap ? Tr.t(cap) : v
    }
}

/// One colour and one symbol per muscle group; shared by the swipe cards and the placeholder.
enum MuscleStyle {
    static func symbol(_ m: String) -> String {
        let k = m.lowercased()
        if k.contains("chest") || k.contains("pector") { return "figure.strengthtraining.traditional" }
        if k.contains("shoulder") || k.contains("delt") { return "figure.arms.open" }
        if k.contains("bicep") || k.contains("tricep") || k.contains("forearm") { return "figure.boxing" }
        if k.contains("quad") || k.contains("ham") || k.contains("glute") || k.contains("calf") || k.contains("calves") || k.contains("abduct") || k.contains("adduct") { return "figure.run" }
        if k.contains("ab") || k.contains("core") { return "figure.core.training" }
        if k.contains("lat") || k.contains("back") || k.contains("trap") { return "figure.rower" }
        return "figure.mixed.cardio"
    }

    static func tint(_ m: String) -> Color {
        let k = m.lowercased()
        if k.contains("chest") || k.contains("pector") { return Pulse.vitals }
        if k.contains("shoulder") || k.contains("delt") { return Pulse.energy }
        if k.contains("bicep") || k.contains("tricep") || k.contains("forearm") { return Pulse.ai }
        if k.contains("quad") || k.contains("ham") || k.contains("glute") || k.contains("calf") || k.contains("calves") { return Pulse.nutrition }
        if k.contains("ab") || k.contains("core") { return Pulse.warning }
        return Pulse.hydration
    }
}

/// Shown instead of a blank box when an exercise has no photo or drawing.
struct MusclePlaceholder: View {
    let muscle: String
    var iconSize: CGFloat = 28

    var body: some View {
        ZStack {
            MuscleStyle.tint(muscle).opacity(0.14)
            Image(systemName: MuscleStyle.symbol(muscle))
                .font(.pulse(size: iconSize, weight: .semibold))
                .foregroundColor(MuscleStyle.tint(muscle))
        }
    }
}

/// Small text badge for "recommended" (a star reads as "favourite", which it is not).
struct RecommendedBadge: View {
    var body: some View {
        // Blue seal, not green: green already means "beginner level".
        Label(Tr.t("Recommended"), systemImage: "checkmark.seal.fill")
            .font(.pulse(size: 13, weight: .semibold))
            .foregroundColor(Pulse.aiText)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(Pulse.ai.opacity(0.16))
            .clipShape(Capsule())
    }
}

// MARK: - Dec 25: scroll performance helpers

/// Bookkeeping the library needs while scrolling that must NOT redraw anything.
final class LibraryScrollMemo {
    /// Photo requests already started ("url|size"), so each is fetched once.
    var requested = Set<String>()
    /// Scroll offset where the current up/down run started (header show/hide).
    var anchorY: CGFloat = 0
    var lastFlip = Date.distantPast

    /// The header's new hidden state after a scroll to `new`, or nil when it stays as it is.
    /// Hides after ~40 pt down, shows after ~40 pt up or near the top; ignores flips right after a flip
    /// (hiding the header resizes the list and nudges the offset). Shared by the library and "Hərəkət seç".
    func headerState(offset new: CGFloat, hidden: Bool) -> Bool? {
        let now = Date()
        let hide: Bool
        if new < 40 {
            anchorY = new
            hide = false
        } else if now.timeIntervalSince(lastFlip) < 0.4 {
            anchorY = new
            return nil
        } else if hidden {
            anchorY = max(anchorY, new)
            guard anchorY - new > 40 else { return nil }
            anchorY = new
            hide = false
        } else {
            anchorY = min(anchorY, new)
            guard new - anchorY > 40 else { return nil }
            anchorY = new
            hide = true
        }
        guard hide != hidden else { return nil }
        lastFlip = now
        return hide
    }
}
