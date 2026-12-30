import SwiftUI
import SwiftData

// MARK: - Mobility Store

enum MobilityStore {
    @MainActor
    static func todaysCheckIn(context: ModelContext) -> MobilityCheckIn? {
        let pid = ActiveProfile.id
        let startOfDay = Calendar.current.startOfDay(for: .now)
        let descriptor = FetchDescriptor<MobilityCheckIn>(
            predicate: #Predicate { $0.date >= startOfDay && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date, order: .reverse)]
        )
        return (try? context.fetch(descriptor))?.first
    }

    @MainActor
    static func recent(daysBack: Int, context: ModelContext) -> [MobilityCheckIn] {
        let pid = ActiveProfile.id
        let cutoff = Calendar.current.date(byAdding: .day, value: -daysBack, to: .now) ?? .now
        let descriptor = FetchDescriptor<MobilityCheckIn>(
            predicate: #Predicate { $0.date >= cutoff && $0.profileId == pid },
            sortBy: [SortDescriptor(\.date)]
        )
        return (try? context.fetch(descriptor)) ?? []
    }

    @MainActor
    static func save(shoulder: Int, hip: Int, ankle: Int, context: ModelContext) {
        let checkIn = MobilityCheckIn(shoulderScore: shoulder, hipScore: hip, ankleScore: ankle)
        checkIn.profileId = ActiveProfile.id
        context.insert(checkIn)
        try? context.save()
    }
}

// MARK: - Mobility Check-In Banner (offered once/day, before a session)

struct MobilityCheckInBanner: View {
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Pulse.recovery.opacity(0.15))
                        .frame(width: 36, height: 36)
                    Image(systemName: "figure.flexibility")
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.recovery)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: NCopy.t("Quick mobility check", "Sürətli hərəkətlilik yoxlaması"))
                        .font(.pulse(size: 15, weight: .semibold))
                    Text(verbatim: NCopy.t("10 seconds: shoulders, hips, ankles", "10 saniyə: çiyin, omba, topuq"))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .padding(12)
            .background(Pulse.recovery.opacity(0.06))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(Pulse.recovery.opacity(0.2), lineWidth: 1))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }
}

// MARK: - Mobility Check-In Sheet

struct MobilityCheckInSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var onSaved: () -> Void = {}

    // Dec 30 (Emin picked B): one test per screen, three big answers, saves itself after the third.
    // Same three tests and same scores as before; nothing removed.
    @State private var step = 0
    @State private var scores: [Int] = []

    // Dec 27 (Emin: English on this sheet, "it should be aze"): every word in the app's language.
    private var labels: [String] { [NCopy.t("Stiff", "Sərt"), NCopy.t("OK", "Normal"), NCopy.t("Great", "Əla")] }

    private var tests: [(area: String, icon: String, test: String)] {
        [
            (NCopy.t("Shoulders", "Çiyinlər"), "figure.arms.open",
             NCopy.t("Raise both arms overhead. Do they go straight up without arching your back?",
                     "İki qolunu başının üstünə qaldır. Belini əymədən qollar düz qalxır?")),
            (NCopy.t("Hips", "Omba"), "figure.walk",
             NCopy.t("Stand on one leg for 5 seconds, then squat halfway. Any pinching or stiffness?",
                     "5 saniyə bir ayaq üstə dur, sonra yarım çömbəl. Sıxılma və ya gərginlik var?")),
            (NCopy.t("Ankles", "Topuqlar"), "figure.step.training",
             NCopy.t("Rock onto your toes, then onto your heels. Smooth or stiff?",
                     "Ayaq barmaqlarına, sonra dabanlarına yırğalan. Rahatdır, yoxsa sərt?")),
        ]
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                // Progress: 3 dots
                HStack(spacing: 8) {
                    ForEach(0..<tests.count, id: \.self) { i in
                        Capsule()
                            .fill(i <= step ? Pulse.recovery : Pulse.track)
                            .frame(width: i == step ? 22 : 8, height: 8)
                    }
                }
                .padding(.top, 8)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: NCopy.f("Test %lld of %lld", "%lld / %lld test", min(step, tests.count - 1) + 1, tests.count)))

                Spacer(minLength: 0)

                if step < tests.count {
                    let t = tests[step]
                    VStack(spacing: 14) {
                        Image(systemName: t.icon)
                            .font(.system(size: 64, weight: .regular))
                            .foregroundColor(Pulse.recovery)
                            .frame(height: 80)
                        Text(verbatim: t.area)
                            .font(.pulse(size: 24, weight: .bold, design: .rounded))
                            .foregroundColor(Pulse.textPrimary)
                        Text(verbatim: t.test)
                            .font(.pulse(size: 17))
                            .foregroundColor(Pulse.textSecondary)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 24)
                    }
                    .id(step)
                    .transition(reduceMotion ? .opacity : .asymmetric(insertion: .move(edge: .trailing).combined(with: .opacity),
                                                                      removal: .move(edge: .leading).combined(with: .opacity)))
                }

                Spacer(minLength: 0)

                VStack(spacing: 10) {
                    ForEach(1...3, id: \.self) { score in
                        Button { answer(score) } label: {
                            Text(verbatim: labels[score - 1])
                                .font(.pulse(size: 17, weight: .bold))
                                .foregroundColor(Pulse.textPrimary)
                                .frame(maxWidth: .infinity, minHeight: 56)
                                .background(RoundedRectangle(cornerRadius: 16).fill(Pulse.surfaceElevatedFallback))
                        }
                        .buttonStyle(PulsePress())
                    }
                }
                .padding(.horizontal, 20)
                .padding(.bottom, 12)
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
            .navigationTitle(NCopy.t("Mobility check", "Hərəkətlilik yoxlaması"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    if step > 0 {
                        Button(NCopy.t("Back", "Geri")) { back() }
                    } else {
                        Button(NCopy.t("Skip", "Keç")) { dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func answer(_ score: Int) {
        Haptics.light()
        if scores.count > step { scores[step] = score } else { scores.append(score) }
        if step + 1 < tests.count {
            withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { step += 1 }
        } else {
            let get: (Int) -> Int = { i in i < scores.count ? scores[i] : 2 }
            MobilityStore.save(shoulder: get(0), hip: get(1), ankle: get(2), context: modelContext)
            Haptics.success()
            onSaved()
            dismiss()
        }
    }

    private func back() {
        guard step > 0 else { return }
        withAnimation(reduceMotion ? nil : .easeInOut(duration: 0.25)) { step -= 1 }
    }
}
