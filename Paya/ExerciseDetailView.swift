import SwiftUI
import SwiftData

// MARK: - Exercise Detail View
// Shows the two exercise images (usually start/end position), full instructions,
// muscles targeted, and metadata.

struct ExerciseDetailView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    let exercise: Exercise

    @State private var currentImageIndex: Int = 0
    @State private var hasAppeared = false
    @State private var exerciseHistory: [ExerciseHistoryEntry] = []

    struct ExerciseHistoryEntry: Identifiable {
        let id = UUID()
        let date: Date
        let bestWeight: Double
        let bestReps: Int
        let totalVolume: Double
        let isPersonalBest: Bool
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvasFallback.ignoresSafeArea()
                BreathingOrb(color: Pulse.hydration, size: 200)
                    .offset(y: -300)
                    .opacity(0.25)

            ScrollView(showsIndicators: false) {
                VStack(spacing: 16) {

                    // Hərəkət A: YOUR numbers first (best set, last time, gain), then the how-to below.
                    myNumbersHero

                    // Backlog H 1A + 6A: 3D on top (muscle chips light the model), photos one tap away.
                    Exercise3DHero(name: exercise.name) {
                        ExerciseImageCarousel(
                            urls: exercise.imageURLs,
                            currentIndex: $currentImageIndex,
                            localAssetName: exercise.localIllustrationAssetName
                        )
                    }

                    if let credit = exercise.photoCredit {
                        Link(destination: credit.sourcePageURL) {
                            Text(credit.creditLine)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    // MoveKit free data (Emin Dec 24): muscles, level, push/pull, with credit.
                    MoveKitInfoCard(exerciseName: exercise.name)

                    // Header info
                    VStack(alignment: .leading, spacing: 8) {
                        Text(exercise.name)
                            .font(.pulse(size: 22, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)

                        HStack(spacing: 6) {
                            LevelBadge(level: exercise.level)
                            if let category = exercise.category as String? {
                                Text(LibraryText.value(category))
                                    .font(.pulse(.caption))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Pulse.hydration.opacity(0.12))
                                    .foregroundColor(Pulse.hydrationText)
                                    .clipShape(Capsule())
                            }
                            if let mechanic = exercise.mechanic {
                                Text(LibraryText.value(mechanic))
                                    .font(.pulse(.caption))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Pulse.positive.opacity(0.12))
                                    .foregroundColor(Pulse.positive)
                                    .clipShape(Capsule())
                            }
                            if let force = exercise.force {
                                Text(LibraryText.value(force))
                                    .font(.pulse(.caption))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Pulse.warning.opacity(0.12))
                                    .foregroundColor(Pulse.warning)
                                    .clipShape(Capsule())
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 16)

                    // Backlog H 3B: the right form and one mistake, side by side.
                    Exercise3DFormCompare(name: exercise.name)
                    // Backlog U1 A: film a set, every rep gets a colour and one tip.
                    FormCheckButton(exerciseName: exercise.name)

                    // Muscles
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Muscles worked")
                            .font(.pulse(size: 15, weight: .semibold))
                            .padding(.horizontal, 16)

                        VStack(alignment: .leading, spacing: 6) {
                            if !exercise.primaryMuscles.isEmpty {
                                HStack(alignment: .top, spacing: 6) {
                                    Text("PRIMARY")
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                        .frame(width: 62, alignment: .leading)
                                    ForEach(Array(Set(exercise.primaryMuscles)).sorted(), id: \.self) { m in                                        Text(LibraryText.value(m))
                                            .font(.pulse(size: 13, weight: .bold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Pulse.energy.opacity(0.15))
                                            .foregroundColor(Pulse.energyText)
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                }
                            }
                            if !exercise.secondaryMuscles.isEmpty {
                                HStack(alignment: .top, spacing: 6) {
                                    Text("SECONDARY")
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                        .frame(width: 62, alignment: .leading)
                                    ForEach(exercise.secondaryMuscles, id: \.self) { m in
                                        Text(LibraryText.value(m))
                                            .font(.pulse(size: 13, weight: .semibold))
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Pulse.surfaceElevatedFallback)
                                            .foregroundColor(Pulse.textPrimary)
                                            .clipShape(Capsule())
                                    }
                                    Spacer()
                                }
                            }
                            if let equipment = exercise.equipment {
                                HStack(alignment: .top, spacing: 6) {
                                    Text("EQUIPMENT")
                                        .font(.pulse(size: 13, weight: .bold))
                                        .foregroundColor(Pulse.textTertiary)
                                        .frame(width: 62, alignment: .leading)
                                    HStack(spacing: 4) {
                                        Image(systemName: "dumbbell")
                                            .font(.pulse(.caption))
                                        Text(LibraryText.value(equipment))
                                            .font(.pulse(size: 13, weight: .semibold))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Pulse.hydration.opacity(0.12))
                                    .foregroundColor(Pulse.hydrationText)
                                    .clipShape(Capsule())
                                    Spacer()
                                }
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    // Personal history — shows progression for this exercise
                    if !exerciseHistory.isEmpty {
                        personalHistorySection
                    }

                    // Instructions
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Instructions")
                            .font(.pulse(size: 15, weight: .semibold))
                            .padding(.horizontal, 16)

                        VStack(alignment: .leading, spacing: 10) {
                            ForEach(Array(exercise.instructions.enumerated()), id: \.offset) { index, step in
                                InstructionStep(number: index + 1, text: step)
                            }
                        }
                        .padding(.horizontal, 16)
                    }

                    Spacer().frame(height: 30)
                }
                .padding(.top, 8)
                .opacity(hasAppeared ? 1 : 0)
                .offset(y: hasAppeared ? 0 : 12)
            }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .principal) {
                    Text(exercise.name)
                        .font(.pulse(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                        .lineLimit(1)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .foregroundColor(Pulse.textSecondary)
                }
            }
        }
        .presentationDetents([.large])
        .onAppear {
            withAnimation(.easeOut(duration: 0.5).delay(0.1)) { hasAppeared = true }
            loadHistory()
        }
    }

    // MARK: - Personal History Section

    private var personalHistorySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "chart.line.uptrend.xyaxis")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.positive)
                Text("Your history")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(verbatim: Tr.f("%lld sessions", exerciseHistory.count))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .padding(.horizontal, 16)

            // PR highlight
            if let pr = exerciseHistory.first(where: { $0.isPersonalBest }) ?? exerciseHistory.max(by: { $0.bestWeight < $1.bestWeight }) {
                HStack(spacing: 10) {
                    Image(systemName: "trophy.fill")
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.warning)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Personal best")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.warning)
                        Text("\(formatWeight(pr.bestWeight))kg × \(pr.bestReps) reps")
                            .font(.pulse(size: 14, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .monospacedDigit()
                    }
                    Spacer()
                    Text(pr.date.formatted(.dateTime.month(.abbreviated).day()))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                .padding(12)
                .background(Pulse.warning.opacity(0.08))
                .clipShape(RoundedRectangle(cornerRadius: 12))
                .overlay(
                    RoundedRectangle(cornerRadius: 12)
                        .stroke(Pulse.warning.opacity(0.15), lineWidth: 0.5)
                )
                .padding(.horizontal, 16)
            }

            // Recent sessions
            VStack(spacing: 6) {
                ForEach(exerciseHistory.prefix(6)) { entry in
                    HStack(spacing: 10) {
                        Text(entry.date.formatted(.dateTime.month(.abbreviated).day()))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .frame(width: 50, alignment: .leading)

                        Text("\(formatWeight(entry.bestWeight))kg")
                            .font(.pulse(size: 13, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                            .monospacedDigit()
                            .frame(width: 55, alignment: .trailing)

                        Text("×\(entry.bestReps)")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                            .frame(width: 30, alignment: .leading)

                        // Volume bar
                        let maxVol = exerciseHistory.map(\.totalVolume).max() ?? 1
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Pulse.positive.opacity(0.3))
                                .frame(width: geo.size.width * min(entry.totalVolume / maxVol, 1.0))
                        }
                        .frame(height: 6)

                        if entry.isPersonalBest {
                            Image(systemName: "trophy.fill")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.warning)
                        }
                    }
                    .padding(.horizontal, 16)
                }
            }
        }
        .padding(.vertical, 8)
    }

    private func formatWeight(_ w: Double) -> String {
        w.truncatingRemainder(dividingBy: 1) == 0
            ? String(format: "%.0f", w)
            : String(format: "%.1f", w)
    }

    @ViewBuilder
    private var myNumbersHero: some View {
        if let best = exerciseHistory.max(by: { $0.bestWeight < $1.bestWeight }), let last = exerciseHistory.first {
            let oldest = exerciseHistory.last
            let gain = oldest.map { best.bestWeight - $0.bestWeight } ?? 0
            VStack(alignment: .leading, spacing: 10) {
                Text(Tr.t("Your best"))
                    .font(.pulse(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(verbatim: "\(Int(best.bestWeight.rounded())) \(Tr.t("kg")) × \(best.bestReps)")
                        .font(.pulse(size: 32, weight: .heavy, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    if gain > 0.4 {
                        Text(verbatim: "+\(Int(gain.rounded()))").font(.pulse(size: 16, weight: .bold)).foregroundColor(Pulse.positive)
                    }
                    Spacer()
                }
                Text(verbatim: Tr.f("Last time %@ · %lld kg × %lld", last.date.formatted(.dateTime.day().month(.abbreviated)),
                                    Int(last.bestWeight.rounded()), last.bestReps))
                    .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(RoundedRectangle(cornerRadius: 22).fill(Pulse.surfaceFallback))
            .padding(.horizontal, 16)
        }
    }

    private func loadHistory() {
        let exerciseName = exercise.name
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.isCompleted && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        guard let sessions = try? modelContext.fetch(descriptor) else { return }

        var entries: [ExerciseHistoryEntry] = []
        for session in sessions {
            for exerciseLog in session.exercises where TrainViewModel.normalizeExerciseName(exerciseLog.exerciseName) == TrainViewModel.normalizeExerciseName(exerciseName) {
                let completedSets = exerciseLog.sets.filter { $0.isCompleted }
                guard !completedSets.isEmpty else { continue }
                let best = completedSets.max(by: { $0.weightKg < $1.weightKg })!
                let volume = completedSets.reduce(0.0) { $0 + $1.volumeKg }
                entries.append(ExerciseHistoryEntry(
                    date: session.date,
                    bestWeight: best.weightKg,
                    bestReps: best.reps,
                    totalVolume: volume,
                    isPersonalBest: exerciseLog.isPersonalBest
                ))
            }
        }
        exerciseHistory = entries
    }
}

// MARK: - Image Carousel

struct ExerciseImageCarousel: View {
    let urls: [URL]
    @Binding var currentIndex: Int
    var localAssetName: String? = nil

    var body: some View {
        VStack(spacing: 8) {
            if let localAssetName {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Pulse.surfaceElevatedFallback)
                        .aspectRatio(1.4, contentMode: .fit)
                    Image(localAssetName)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .padding(36)
                }
                .padding(.horizontal, 16)
                Text("Original illustration — this exercise predates the photo library")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            } else if urls.isEmpty {
                ZStack {
                    RoundedRectangle(cornerRadius: 16)
                        .fill(Pulse.surfaceElevatedFallback)
                        .aspectRatio(1.4, contentMode: .fit)
                    Image(systemName: "photo.on.rectangle")
                        .font(.pulse(size: 40))
                        .foregroundColor(Pulse.textTertiary)
                }
                .padding(.horizontal, 16)
            } else {
                TabView(selection: $currentIndex) {
                    ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                        CachedAsyncImage(
                                                    url: url,
                                                    contentMode: .fit,
                                                    targetSize: CGSize(width: 600, height: 400)
                                                )
                                                .background(Pulse.surfaceElevatedFallback)
                                                .clipShape(RoundedRectangle(cornerRadius: 16))
                                                .tag(index)
                    }
                }
                .frame(height: 260)
                .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .always : .never))
                .indexViewStyle(.page(backgroundDisplayMode: .always))
                .padding(.horizontal, 16)

                if urls.count > 1 {
                    Text(currentIndex == 0 ? "Start position" : "End position")
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
    }
}

// MARK: - Instruction Step

struct InstructionStep: View {
    let number: Int
    let text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(Pulse.hydration.opacity(0.15))
                    .frame(width: 24, height: 24)
                Text("\(number)")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Pulse.hydrationText)
            }
            Text(text)
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer()
        }
    }
}//
//  ExerciseDetailView.swift
//  Paya
//
//  Created by Emin Huseynzade on 05.07.26.
//

