import SwiftUI
import SwiftData

// A 9:16 "story" card for sharing a finished workout (Instagram / WhatsApp
// story, Messages). Rendered to an image with ImageRenderer, so it takes plain
// values only — nothing from the SwiftUI environment.
struct WorkoutShareCard: View {
    let title: String
    let dateText: String
    let volumeText: String
    let volumeUnit: String
    let headline: String?
    let imageName: String?
    let durationText: String
    let sets: Int
    let exercises: Int
    let regionColors: [BodyRegion: Color]
    let accent: Color

    static let size = CGSize(width: 360, height: 640)

    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(red: 0.03, green: 0.04, blue: 0.08),
                                    Color(red: 0.05, green: 0.07, blue: 0.14)],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [accent.opacity(0.30), .clear],
                           center: .init(x: 0.5, y: 0.28), startRadius: 10, endRadius: 280)

            // Fixed vertical budget (640pt): header 48 + hero ~270 + figures 190
            // + stats 62 + footer 34 + gaps. Nothing relies on Spacers shrinking, so
            // the hero number can never run into the figures (it used to, because the
            // anatomy artwork ignored its 204pt frame and drew 340pt tall).
            VStack(spacing: 0) {
                HStack {
                    Text("PAYA")
                        .font(.system(size: 15, weight: .heavy, design: .rounded))
                        .tracking(4)
                        .foregroundColor(.white)
                    Spacer()
                    Text(dateText)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                }
                .padding(.top, 30)

                VStack(spacing: 0) {
                    if let imageName {
                        Image(decorative: imageName)
                            .resizable()
                            .scaledToFit()
                            .frame(width: 116, height: 116)
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                            .padding(.bottom, 4)
                    }
                    if let headline {
                        Text(headline)
                            .font(.system(size: 20, weight: .heavy, design: .rounded))
                            .multilineTextAlignment(.center)
                            .foregroundColor(.white)
                            .lineLimit(2)
                            .minimumScaleFactor(0.7)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 6)
                    }
                    Text(volumeText)
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .foregroundColor(accent)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .padding(.top, 8)
                    if !volumeUnit.isEmpty {
                        Text(volumeUnit)
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundColor(Pulse.textSecondary)
                            .padding(.top, 2)
                    }
                }
                .frame(maxWidth: .infinity)
                .frame(height: imageName == nil ? 196 : 262, alignment: .center)
                .padding(.top, 8)

                if !regionColors.isEmpty {
                    HStack(spacing: 28) {
                        BodyFigureView(isFront: true, regionColors: regionColors, fillOpacity: 0.85, height: 180)
                        BodyFigureView(isFront: false, regionColors: regionColors, fillOpacity: 0.85, height: 180)
                    }
                    .frame(height: 180)
                    .padding(.top, 10)
                }

                Spacer(minLength: 10)

                HStack(spacing: 0) {
                    stat(durationText, Tr.t("Duration"))
                    stat("\(sets)", Tr.t("Sets"))
                    stat("\(exercises)", Tr.t("Exercises"))
                }
                .padding(.vertical, 10)
                .background(Color.white.opacity(0.07))
                .clipShape(RoundedRectangle(cornerRadius: 16))

                if !title.isEmpty {
                    Text(title)
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .padding(.top, 10)
                }
                Color.clear.frame(height: 24)
            }
            .padding(.horizontal, 26)
        }
        .frame(width: Self.size.width, height: Self.size.height)
        .clipped()
        .environment(\.colorScheme, .dark)
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).foregroundColor(.white)
            Text(label).font(.system(size: 13, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                .lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity)
    }
}

enum WorkoutShareRenderer {
    @MainActor
    static func image(for session: TrainingSession, data: SessionSummaryData, prefersLbs: Bool,
                      accent: Color) -> UIImage? {
        let regionColors = MuscleWork.colors(MuscleWork.sets(for: session))

        var headline: String? = nil
        var imageName: String? = nil
        if let r = LiftEquivalentEngine.equivalent(forVolumeKg: data.volumeKg, sessionId: session.id) {
            imageName = r.reference.imageName
            headline = LiftEquivalentEngine.headline(for: r)
        }

        let v = prefersLbs ? data.volumeKg * WeightUnit.lbPerKg : data.volumeKg
        let card = WorkoutShareCard(
            title: SessionTitle.name(for: session),
            dateText: session.date.formatted(.dateTime.day().month(.abbreviated).year()),
            volumeText: data.hasVolume ? Int(v.rounded()).formatted() : "—",
            volumeUnit: data.hasVolume ? Tr.f("Total %@ lifted", WeightUnit.label(prefersLbs)) : "",
            headline: headline,
            imageName: imageName,
            durationText: SessionSummaryData.clock(data.durationSec),
            sets: data.completedSets,
            exercises: data.exerciseCount,
            regionColors: regionColors,
            accent: accent
        )
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3   // 1080 × 1920 — native story resolution
        return renderer.uiImage
    }
}

/// Human-readable name of a saved session ("Full Body B"), from the user's training-day
/// config; falls back to the legacy "Session A/B/C" names. Never the bare letter code.
enum SessionTitle {
    @MainActor
    static func name(for session: TrainingSession) -> String {
        if let ctx = session.modelContext,
           let day = TrainingDayStore.allSnapshots(context: ctx).first(where: { $0.code == session.sessionType }) {
            return DayText.name(day.name)
        }
        if let type = SessionType(rawValue: session.sessionType) { return Tr.t(type.displayName) }
        return ""
    }
}
