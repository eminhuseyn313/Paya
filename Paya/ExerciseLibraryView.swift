import SwiftUI

struct ExerciseLibraryView: View {

    @Environment(\.dismiss) private var dismiss

    var db: ExerciseDatabase = .shared

    @State private var filter: ExerciseDatabase.Filter = ExerciseDatabase.Filter()
    @State private var selectedExercise: Exercise? = nil
    @State private var results: [Exercise] = []
    @State private var recomputeTask: Task<Void, Never>? = nil
    @State private var prefetchedThumbnailURLs: Set<URL> = []
    @State private var byBody = false

    func recomputeResults() {
        recomputeTask?.cancel()
        recomputeTask = Task {
            // Debounce ~150ms so rapid typing/chip taps don't stack up
            try? await Task.sleep(nanoseconds: 150_000_000)
            if Task.isCancelled { return }
            let filtered = db.filtered(filter)
            if Task.isCancelled { return }
            results = filtered
        }
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()

            VStack(spacing: 0) {

                Picker("", selection: $byBody) {
                    Text(Tr.t("List")).tag(false)
                    Text(Tr.t("Body")).tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal, 16).padding(.top, 8)

                if byBody {
                    BodyExerciseBrowser(db: db) { ex in selectedExercise = ex }
                } else {
                // Search
                LibrarySearchBar(text: $filter.query)
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 6)

                // Recommended-only toggle
                RecommendedToggleRow(db: db)
                    .padding(.horizontal, 16)
                    .padding(.bottom, 6)

                // Filter chips
                LibraryFilterChips(filter: $filter, db: db)
                    .padding(.bottom, 8)

                // Header
                HStack {
                    if let error = db.loadError {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.criticalText)
                    } else {
                        Text("\(results.count) exercise\(results.count == 1 ? "" : "s")")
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
                        }
                    }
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
                                            LazyVStack(spacing: 8) {
                                                ForEach(Array(results.enumerated()), id: \.element.id) { index, exercise in
                                                    ExerciseRow(exercise: exercise) {
                                                        selectedExercise = exercise
                                                    }
                                                    .onAppear {
                                                        // Prefetch thumbnails for the next 10 rows
                                                        for offset in 1...10 {
                                                            let prefetchIndex = index + offset
                                                            guard prefetchIndex < results.count,
                                                                  let url = results[prefetchIndex].thumbnailURL else {
                                                                continue
                                                            }
                                                            guard prefetchedThumbnailURLs.insert(url).inserted else { continue }
                                                            Task {
                                                                _ = await ImageCache.shared.load(
                                                                    from: url,
                                                                    targetSize: CGSize(width: 60, height: 60)
                                                                )
                                                                prefetchedThumbnailURLs.remove(url)
                                                            }
                                                        }
                                                    }
                                                }
                                            }
                                            .padding(.horizontal, 16)
                                            .padding(.bottom, 20)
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
                    Button("Done") { dismiss() }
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
                .onChange(of: filter) { _, _ in
                    recomputeResults()
                }
                .onChange(of: db.isLoaded) { _, _ in
                    recomputeResults()
                }
                .onChange(of: db.showOnlyRecommended) { _, _ in
                    recomputeResults()
                }
    }
}

// MARK: - Recommended Toggle Row

struct RecommendedToggleRow: View {
    @Bindable var db: ExerciseDatabase

    var body: some View {
        HStack(spacing: 10) {
            Button {
                db.showOnlyRecommended.toggle()
                Haptics.light()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: db.showOnlyRecommended
                          ? "star.fill"
                          : "star")
                        .font(.pulse(.caption))
                    Text(db.showOnlyRecommended ? "Recommended only" : "Show all exercises")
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

            if db.isLoaded {
                Text(db.showOnlyRecommended
                     ? "\(db.recommendedCount) essentials"
                     : "\(db.totalCuratedCount) total")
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
                    Button("All muscles") { filter.muscle = nil }
                    Divider()
                    ForEach(db.allMuscles, id: \.self) { muscle in
                        Button(muscle.capitalized) { filter.muscle = muscle }
                    }
                } label: {
                    ChipLabel(
                        text: filter.muscle?.capitalized ?? "Muscle",
                        isActive: filter.muscle != nil
                    )
                }

                Menu {
                    Button("All equipment") { filter.equipment = nil }
                    Divider()
                    ForEach(db.allEquipment, id: \.self) { eq in
                        Button(eq.capitalized) { filter.equipment = eq }
                    }
                } label: {
                    ChipLabel(
                        text: filter.equipment?.capitalized ?? "Equipment",
                        isActive: filter.equipment != nil
                    )
                }

                Menu {
                    Button("All levels") { filter.level = nil }
                    Divider()
                    ForEach(db.allLevels, id: \.self) { level in
                        Button(level.capitalized) { filter.level = level }
                    }
                } label: {
                    ChipLabel(
                        text: filter.level?.capitalized ?? "Level",
                        isActive: filter.level != nil
                    )
                }

                Menu {
                    Button("All categories") { filter.category = nil }
                    Divider()
                    ForEach(db.allCategories, id: \.self) { cat in
                        Button(cat.capitalized) { filter.category = cat }
                    }
                } label: {
                    ChipLabel(
                        text: filter.category?.capitalized ?? "Category",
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
    @State private var showMuscles = false

    var body: some View {
        Button(action: onTap) {
            HStack(spacing: 12) {
                CachedAsyncImage(
                                    url: exercise.thumbnailURL,
                                    contentMode: .fill,
                                    targetSize: CGSize(width: 60, height: 60),
                                    localAssetName: exercise.localIllustrationAssetName
                                )
                                .frame(width: 60, height: 60)
                                .clipShape(RoundedRectangle(cornerRadius: 10))

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 4) {
                        if exercise.isRecommended {
                            Image(systemName: "star.fill")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.warning)
                        }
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
                        if let eq = exercise.equipment {
                            Text(eq.capitalized)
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
        }
        .buttonStyle(PulsePress())
        .overlay(alignment: .topTrailing) {
            Button { showMuscles = true } label: {
                Image(systemName: "figure.arms.open")
                    .font(.pulse(.bodySm))
                    .foregroundColor(Pulse.ai)
                    .frame(width: 44, height: 44)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Show muscles worked")
        }
        .sheet(isPresented: $showMuscles) {
            ExerciseMuscleSheet(name: exercise.name, muscleGroup: exercise.primaryMuscles.first ?? "")
        }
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
        Text(level.capitalized)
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
