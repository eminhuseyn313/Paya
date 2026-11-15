import SwiftUI

// MARK: - Session Share Card
// Low-effort version of the social-accountability gap flagged in the
// report: a shareable image export instead of a full social graph, so we
// can see if there's demand before building anything heavier.

struct SessionShareCard: View {
    var session: TrainingSession
    var profileName: String
    var profileColor: Color
    var data: SessionSummaryData
    var prefersLbs: Bool = false

    private var sessionType: SessionType? {
        SessionType(rawValue: session.sessionType)
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 20) {
                HStack {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(profileColor)
                            .frame(width: 10, height: 10)
                        Text("Paya")
                            .font(.pulse(size: 15, weight: .bold, design: .rounded))
                            .foregroundColor(.white.opacity(0.9))
                    }
                    Spacer()
                    Text(session.date.formatted(.dateTime.day().month(.abbreviated)))
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.6))
                }

                Spacer(minLength: 0)

                VStack(alignment: .leading, spacing: 6) {
                    Text(Tr.t(sessionType?.focus ?? "Training Session"))
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(profileColor.opacity(0.95))
                    Text(SessionTitle.name(for: session))
                        .font(.pulse(size: 34, weight: .heavy, design: .rounded))
                        .foregroundColor(.white)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                HStack(spacing: 0) {
                    statBlock(value: SessionSummaryData.clock(data.durationSec), unit: Tr.t("Duration"))
                    Spacer()
                    statBlock(value: "\(data.completedSets)", unit: Tr.t("Sets"))
                    Spacer()
                    statBlock(value: Int(prefersLbs ? data.volumeKg * 2.20462 : data.volumeKg).formatted(),
                              unit: Tr.f("Total %@ lifted", Tr.t(prefersLbs ? "lbs" : "kg")))
                }

                if let rpe = session.subjectiveRPE {
                    HStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .font(.pulse(size: 12))
                            .foregroundColor(profileColor)
                        Text(Tr.f("RPE %lld/10 · %lld exercises", rpe, data.exerciseCount))
                            .font(.pulse(size: 13, weight: .medium))
                            .foregroundColor(.white.opacity(0.7))
                    }
                } else {
                    Text(Tr.f("%lld exercises", data.exerciseCount))
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(.white.opacity(0.7))
                }
            }
            .padding(28)
        }
        .frame(width: 360, height: 460)
        .background(
            LinearGradient(
                colors: [Color(hex: "0B0D12"), profileColor.opacity(0.35)],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
    }

    @ViewBuilder
    private func statBlock(value: String, unit: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.pulse(size: 26, weight: .bold, design: .rounded))
                .foregroundColor(.white)
                .monospacedDigit()
            Text(unit)
                .font(.pulse(size: 11, weight: .medium))
                .foregroundColor(.white.opacity(0.55))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
    }
}

// MARK: - Renderer

enum SessionShareRenderer {
    @MainActor
    static func render(session: TrainingSession, data: SessionSummaryData, prefersLbs: Bool,
                       profileName: String, profileColor: Color) -> UIImage? {
        let card = SessionShareCard(session: session, profileName: profileName, profileColor: profileColor,
                                    data: data, prefersLbs: prefersLbs)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        return renderer.uiImage
    }
}
