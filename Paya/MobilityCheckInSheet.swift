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
    var onSaved: () -> Void = {}

    @State private var shoulder: Int? = nil
    @State private var hip: Int? = nil
    @State private var ankle: Int? = nil

    // Dec 27 (Emin: English on this sheet, "it should be aze"): every word in the app's language.
    private var labels: [String] { [NCopy.t("Stiff", "Gərgin"), NCopy.t("OK", "Normal"), NCopy.t("Great", "Əla")] }

    private var tests: [(area: String, icon: String, test: String)] {
        [
            (NCopy.t("Shoulders", "Çiyinlər"), "figure.arms.open",
             NCopy.t("Raise both arms overhead. Do they go straight up without arching your back?",
                     "İki qolunu başının üstünə qaldır. Belini əymədən düz qalxır?")),
            (NCopy.t("Hips", "Omba"), "figure.walk",
             NCopy.t("Stand on one leg for 5 seconds, then squat halfway. Any pinching or stiffness?",
                     "5 saniyə bir ayaq üstə dur, sonra yarım çömbəl. Sıxılma və ya gərginlik var?")),
            (NCopy.t("Ankles", "Topuqlar"), "figure.step.training",
             NCopy.t("Rock onto your toes, then onto your heels. Smooth or stiff?",
                     "Ayaq barmaqlarına, sonra dabanlarına yırğalan. Rahatdır, yoxsa gərgin?")),
        ]
    }

    var body: some View {
        NavigationStack {
            // Dec 27: the medium sheet cut the first line and put "Keç" over the title; now it scrolls at full height.
            ScrollView {
            VStack(spacing: 24) {
                ratingRow(title: tests[0].area, icon: tests[0].icon, test: tests[0].test, selection: $shoulder)
                ratingRow(title: tests[1].area, icon: tests[1].icon, test: tests[1].test, selection: $hip)
                ratingRow(title: tests[2].area, icon: tests[2].icon, test: tests[2].test, selection: $ankle)
            }
            .padding(.top, 12)
            }
            .safeAreaInset(edge: .bottom) {

                Button {
                    MobilityStore.save(
                        shoulder: shoulder ?? 2,
                        hip: hip ?? 2,
                        ankle: ankle ?? 2,
                        context: modelContext
                    )
                    onSaved()
                    dismiss()
                } label: {
                    Text(verbatim: NCopy.t("Save", "Saxla"))
                        .font(.pulse(size: 17, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Pulse.recovery)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                }
                .disabled(shoulder == nil || hip == nil || ankle == nil)
                .opacity(shoulder == nil || hip == nil || ankle == nil ? 0.5 : 1)
                .padding(.horizontal, 16)
                .padding(.bottom, 8)
            }
            .navigationTitle(NCopy.t("Mobility check", "Hərəkətlilik yoxlaması"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(NCopy.t("Skip", "Keç")) { dismiss() }
                }
            }
        }
        .presentationDetents([.large])
    }

    private func ratingRow(title: String, icon: String, test: String, selection: Binding<Int?>) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon).foregroundColor(Pulse.textTertiary)
                Text(verbatim: title).font(.pulse(size: 17, weight: .semibold))
            }
            Text(verbatim: test)
                .font(.pulse(size: 15))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                ForEach(1...3, id: \.self) { score in
                    Button {
                        selection.wrappedValue = score
                        Haptics.light()
                    } label: {
                        Text(verbatim: labels[score - 1])
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(selection.wrappedValue == score ? Pulse.onFill : .primary)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .frame(minHeight: 44)
                            .background(selection.wrappedValue == score ? Pulse.recovery : Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .buttonStyle(PulsePress())
                }
            }
        }
        .padding(.horizontal, 20)
    }
}
