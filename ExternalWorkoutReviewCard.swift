import SwiftUI

struct ExternalWorkoutReviewCard: View {
    let session: TrainingSession
    let matchingDay: DaySnapshot?
    let onMatch: (DaySnapshot) -> Void
    let onKeepGeneric: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "applewatch")
                    .foregroundStyle(Pulse.energy)
                Text("Workout found")
                    .font(.pulse(size: 16, weight: .bold))
                    .foregroundStyle(Pulse.textPrimary)
                Spacer()
                Text("REVIEW")
                    .font(.pulse(size: 10, weight: .bold, design: .rounded))
                    .foregroundStyle(Pulse.textTertiary)
            }

            Text("\(session.sessionType) · \(session.date.formatted(date: .abbreviated, time: .shortened))")
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundStyle(Pulse.textPrimary)

            HStack(spacing: 14) {
                Label("\(session.durationMinutes) min", systemImage: "clock")
                if let heartRate = session.sessionAvgHR {
                    Label("\(heartRate) bpm avg", systemImage: "heart.fill")
                }
            }
            .font(.pulse(size: 12, weight: .medium))
            .foregroundStyle(Pulse.textSecondary)

            Text("This workout was recorded outside Paya. Confirm if it matches your planned session.")
                .font(.pulse(size: 12))
                .foregroundStyle(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 10) {
                if let matchingDay {
                    Button {
                        onMatch(matchingDay)
                    } label: {
                        Text("Count as \(matchingDay.name)")
                            .font(.pulse(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 11)
                            .background(Pulse.energy)
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(.plain)
                }

                Button {
                    onKeepGeneric()
                } label: {
                    Text(matchingDay == nil ? "Got it" : "Keep generic")
                        .font(.pulse(size: 13, weight: .semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 11)
                        .background(Pulse.surfaceElevatedFallback)
                        .foregroundStyle(Pulse.textSecondary)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(14)
        .background(Pulse.surfaceFallback)
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay {
            RoundedRectangle(cornerRadius: 16)
                .stroke(Pulse.energy.opacity(0.22), lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
    }
}
