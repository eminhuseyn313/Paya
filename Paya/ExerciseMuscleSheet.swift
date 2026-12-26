import SwiftUI

// Shows which muscles an exercise works: red = main, yellow = helper.
// Uses MuscleWork's movement rules (a guide from EMG studies and anatomy, not a measurement).
struct ExerciseMuscleSheet: View {
    let name: String
    let muscleGroup: String
    @Environment(\.dismiss) private var dismiss

    private var weights: MuscleWork.Weights { MuscleWork.weights(name: name, muscleGroup: muscleGroup) }

    private var colors: [BodyRegion: Color] {
        weights.mapValues { $0 >= 1 ? MuscleWork.mostColor : MuscleWork.fewColor }
    }

    private func names(main: Bool) -> String {
        weights.filter { ($0.value >= 1) == main }
            .keys.map { Tr.t($0 == .back ? "Back muscles" : $0.displayName) }
            .sorted().joined(separator: ", ")
    }

    var body: some View {
        VStack(spacing: 14) {
            Text(verbatim: name)
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.top, 20)

            HStack(spacing: 20) {
                BodyFigureView(isFront: true, regionColors: colors, fillOpacity: 0.7, height: BodyArt.ownAvailable ? 250 : 280, art: .own)
                BodyFigureView(isFront: false, regionColors: colors, fillOpacity: 0.7, height: BodyArt.ownAvailable ? 250 : 280, art: .own)
            }

            VStack(alignment: .leading, spacing: 6) {
                legend(color: MuscleWork.mostColor, label: "Main", muscles: names(main: true))
                if !names(main: false).isEmpty {
                    legend(color: MuscleWork.fewColor, label: "Helper", muscles: names(main: false))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 20)

            Spacer(minLength: 0)
        }
        .presentationDetents([.large])
    }

    private func legend(color: Color, label: LocalizedStringKey, muscles: String) -> some View {
        HStack(alignment: .top, spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10).padding(.top, 4)
            (Text(label).fontWeight(.semibold) + Text(verbatim: "  " + muscles))
                .font(.subheadline)
                .foregroundColor(Pulse.textSecondary)
        }
    }
}
