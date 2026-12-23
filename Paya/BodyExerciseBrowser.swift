import SwiftUI

/// Tap a muscle on the body, see exercises for it, tap one to add it.
/// Used inside the program/session exercise picker.
struct BodyExerciseBrowser: View {
    var db: ExerciseDatabase = .shared
    var addedNames: Set<String> = []
    let onPick: (Exercise) -> Void

    @State private var region: BodyRegion? = nil
    @State private var showFront = true

    private var colors: [BodyRegion: Color] {
        var map: [BodyRegion: Color] = [:]
        for r in BodyRegion.allCases where BodyModel3D.isAvailable || r.isFront == showFront || r == .forearms || r == .neck {
            map[r] = (r == region) ? Pulse.hydration : Color.white.opacity(0.35)
        }
        return map
    }

    private var matches: [Exercise] {
        guard let region else { return [] }
        let list = db.exercises.filter { ex in
            MuscleActivationEngine.regions(for: ex.primaryMuscles.joined(separator: " ")).contains(region)
        }
        return list.sorted { ($0.isRecommended ? 0 : 1, $0.name) < ($1.isRecommended ? 0 : 1, $1.name) }
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 14) {
                Picker("", selection: $showFront) {
                    Text(Tr.t("Front")).tag(true)
                    Text(verbatim: DeepL10n.t("Back", az: "Arxa", tr: "Arka", ru: "Сзади")).tag(false)
                }
                .pickerStyle(.segmented)

                BodyFigure(isFront: showFront, regionColors: colors, fillOpacity: 0.6, height: 520,
                               onTapRegion: { r in
                                   region = r
                                   Haptics.select()
                               },
                               art: .own)

                Text(region.map { Tr.f("%@ exercises", Tr.t($0.displayName)) } ?? Tr.t("Tap a muscle"))
                    .font(.system(size: 17, weight: .semibold))
                    .frame(maxWidth: .infinity, alignment: .leading)

                if region != nil && matches.isEmpty {
                    Text(Tr.t("No exercises found for this muscle."))
                        .font(.system(size: 15)).foregroundColor(Pulse.textSecondary)
                }
                LazyVStack(spacing: 8) {
                    ForEach(matches.prefix(40)) { ex in
                        ExerciseRow(exercise: ex) { onPick(ex) }
                    }
                }
            }
            .padding(16)
        }
        .contentMargins(.bottom, 24, for: .scrollContent)
        .onAppear { db.loadIfNeeded() }
    }
}
