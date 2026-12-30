import SwiftUI

// MARK: - Live workout · next exercises as a photo queue (Dec 30, Emin picked A "Sıra")
// Replaces the single "Növbəti" card under the exercise being logged. One row of round photos, one per
// exercise in today's list, using the same library pictures as the exercise cards (two frames that
// alternate, so they move like the cards do). The current exercise has a green ring, finished ones are
// faded with a tick, and a tap on any circle switches to that exercise. Under the row, one line keeps what
// the old card said: the next exercise and its last result. Nothing else changed.
// Images: small (120 pt decode size), one shared 1.2 s tick for the whole row, so it stays light.

struct LiveExerciseQueue: View {
    var vm: TrainViewModel
    let exercises: [ExerciseDefinition]
    let activeId: String
    let useLbs: Bool

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var activeIndex: Int { exercises.firstIndex { $0.id == activeId } ?? 0 }

    private var next: ExerciseDefinition? {
        exercises.dropFirst(activeIndex + 1).first { vm.exerciseStates[$0.id]?.allSetsCompleted != true }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(verbatim: NCopy.t("UP NEXT · tap to switch", "NÖVBƏTİ · toxun və keç"))
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    TimelineView(.periodic(from: .now, by: 1.2)) { ctx in
                        let frame = reduceMotion ? 0 : Int(ctx.date.timeIntervalSinceReferenceDate / 1.2) % 2
                        HStack(alignment: .top, spacing: 12) {
                            ForEach(Array(exercises.enumerated()), id: \.element.id) { i, ex in
                                circle(ex, number: i + 1, frame: frame)
                                    .id(ex.id)
                            }
                        }
                        .padding(.horizontal, 4).padding(.vertical, 6)
                    }
                }
                .onAppear { proxy.scrollTo(activeId, anchor: .center) }
                .onChange(of: activeId) { _, id in
                    withAnimation(.easeInOut(duration: 0.25)) { proxy.scrollTo(id, anchor: .center) }
                }
            }
            if let next {
                let last = vm.previousData(for: next).map {
                    LiveFormat.setValue(weightKg: $0.weightKg, reps: $0.reps, exercise: next, vm: vm, useLbs: useLbs)
                }
                Text(verbatim: [NCopy.f("Next: %@", "Növbəti: %@", Tr.exercise(next.name)),
                                last.map { NCopy.f("last %@", "son %@", $0) }].compactMap { $0 }.joined(separator: " · "))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .pulseSurface()
        .onAppear { ExerciseDatabase.shared.loadIfNeeded() }   // Dec 30: photos need the exercise library; it was only loaded when the library screen opened
    }

    private func circle(_ ex: ExerciseDefinition, number: Int, frame: Int) -> some View {
        let isActive = ex.id == activeId
        let done = vm.exerciseStates[ex.id]?.allSetsCompleted == true
        let lib = ExerciseLibraryMatcher.match(name: ex.name)
        let urls = lib?.imageURLs ?? []
        let url: URL? = urls.isEmpty ? lib?.thumbnailURL : urls[min(frame, urls.count - 1)]
        let size: CGFloat = isActive ? 66 : 56
        return Button {
            guard !isActive else { return }
            Haptics.light()
            vm.focusExercise(exerciseId: ex.id)
        } label: {
            VStack(spacing: 4) {
                ZStack(alignment: .bottomTrailing) {
                    CachedAsyncImage(url: url, contentMode: .fill,
                                     targetSize: CGSize(width: 120, height: 120),
                                     localAssetName: lib?.localIllustrationAssetName)
                        .frame(width: size, height: size)
                        .clipShape(Circle())
                        .overlay(Circle().stroke(isActive || done ? Pulse.positive : Pulse.track, lineWidth: 3))
                        .opacity(done && !isActive ? 0.45 : 1)
                    Group {
                        if done {
                            Image(systemName: "checkmark").font(.system(size: 10, weight: .black))
                        } else {
                            Text(verbatim: "\(number)").font(.pulse(size: 11, weight: .heavy))
                        }
                    }
                    .foregroundColor(.white)
                    .frame(width: 20, height: 20)
                    .background(Circle().fill(done ? Pulse.positive : Color.black.opacity(0.8)))
                }
                .frame(width: 70, height: 70)
                Text(verbatim: Tr.exercise(ex.name))
                    .font(.pulse(size: 13, weight: isActive ? .semibold : .regular))
                    .foregroundColor(isActive ? Pulse.textPrimary : Pulse.textSecondary)
                    .lineLimit(2).multilineTextAlignment(.center)
                    .frame(width: 76)
            }
            .frame(minHeight: 44)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: "\(number). \(Tr.exercise(ex.name))"))
        .accessibilityValue(Text(verbatim: done ? NCopy.t("Done", "Bitdi") : (isActive ? NCopy.t("Now", "İndi") : "")))
    }
}
