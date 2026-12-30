import SwiftUI
import SwiftData

// MARK: - Session Days Manager
// Add/remove/rename days, assign weekday, pick color.

struct SessionDaysManagerView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    var onSave: () -> Void

    @State private var days: [TrainingDayConfig] = []
    @State private var dayToDelete: TrainingDayConfig? = nil
    @State private var fixing = false
    @State private var fixMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {

                    ForEach(days, id: \.id) { day in
                        DayConfigCard(
                            day: day,
                            canDelete: days.count > 1,
                            onDelete: { dayToDelete = day },
                            onChanged: { try? modelContext.save() }
                        )
                    }

                    Button {
                        _ = TrainingDayStore.addDay(context: modelContext)
                        reload()
                        Haptics.success()
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                            Text("Add training day")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundColor(Pulse.hydrationText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Pulse.hydration.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        Task { await fixDays() }
                    } label: {
                        HStack {
                            if fixing { ProgressView() } else { Image(systemName: "wand.and.stars") }
                            Text("Fix my days")
                                .font(.subheadline.weight(.semibold))
                        }
                        .foregroundColor(Pulse.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(fixing)

                    Text("Removes doubles and brings back your exercises from your cloud backup.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)

                    Text("New days start empty — use the composer (sliders icon on the Train tab) to add exercises from the library.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 12)

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationTitle("Training Days")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .alert("Days fixed", isPresented: Binding(
                get: { fixMessage != nil },
                set: { if !$0 { fixMessage = nil } }
            )) {
                Button("OK", role: .cancel) { fixMessage = nil }
            } message: {
                Text(fixMessage ?? "")
            }
            .alert("Delete this day?", isPresented: Binding(
                get: { dayToDelete != nil },
                set: { if !$0 { dayToDelete = nil } }
            )) {
                Button("Cancel", role: .cancel) { dayToDelete = nil }
                Button("Delete", role: .destructive) {
                    if let day = dayToDelete {
                        TrainingDayStore.delete(day, context: modelContext)
                        reload()
                        Haptics.warning()
                    }
                    dayToDelete = nil
                }
            } message: {
                Text("Its custom exercise composition will also be removed. Logged history is kept.")
            }
        }
        .onAppear { reload() }
    }

    private func fixDays() async {
        fixing = true
        let local = SessionDaysRepair.repairLocal(context: modelContext)
        let cloud = await SessionDaysRepair.restoreFromCloud(context: modelContext)
        DayNaming.applyFriendlyNames(context: modelContext)
        reload()
        fixing = false
        let doubles = local.duplicateDaysRemoved + local.duplicateSessionsRemoved
        var parts: [String] = []
        if doubles > 0 { parts.append(Tr.f("Removed %lld doubles.", doubles)) }
        if cloud.daysRestoredFromCloud > 0 { parts.append(Tr.f("Restored %lld days from your backup.", cloud.daysRestoredFromCloud)) }
        if parts.isEmpty { parts.append(cloud.cloudChecked ? Tr.t("Everything looks right.") : Tr.t("Cleaned up. Sign in to also check your cloud backup.")) }
        fixMessage = parts.joined(separator: " ")
        Haptics.success()
    }

    private func reload() {
        TrainingDayStore.seedIfNeeded(context: modelContext)
        _ = SessionDaysRepair.repairLocal(context: modelContext)
        days = TrainingDayStore.all(context: modelContext)
    }
}

// MARK: - Day Config Card

struct DayConfigCard: View {

    @Bindable var day: TrainingDayConfig
    let canDelete: Bool
    let onDelete: () -> Void
    let onChanged: () -> Void

    private let weekdays: [(Int, String)] = [
        (0, "Unassigned"), (2, "Monday"), (3, "Tuesday"), (4, "Wednesday"),
        (5, "Thursday"), (6, "Friday"), (7, "Saturday"), (1, "Sunday")
    ]

    var body: some View {
        VStack(spacing: 10) {

            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(day.color.opacity(0.15))
                        .frame(width: 44, height: 44)
                    Image(systemName: "figure.strengthtraining.traditional")
                        .font(.headline)
                        .foregroundColor(day.color)
                }

                VStack(alignment: .leading, spacing: 6) {
                    // Dec 30 (screenshot: "Full body A", "Squat-dominant" while the app says "Bütün bədən A"):
                    // the fields show the name in the app language; the saved name changes only when you type.
                    TextField(Tr.t("Name"), text: Binding(
                        get: { DayText.name(day.name) },
                        set: { new in if new != DayText.name(day.name) { day.name = new; onChanged() } }))
                        .font(.pulse(size: 16, weight: .semibold))
                    TextField(Tr.t("Focus (subtitle)"), text: Binding(
                        get: { DayText.focus(day.focus) },
                        set: { new in if new != DayText.focus(day.focus) { day.focus = new; onChanged() } }))
                        .font(.pulse(size: 14))
                        .foregroundColor(Pulse.textSecondary)
                }

                if canDelete {
                    Button(action: onDelete) {
                        Image(systemName: "trash")
                            .font(.pulse(.caption))
                            .foregroundColor(.red)
                            .frame(width: 44, height: 44)
                            .background(Color.red.opacity(0.08))
                            .clipShape(Circle())
                    }
                }
            }

            HStack(spacing: 10) {
                // Weekday picker
                Menu {
                    ForEach(weekdays, id: \.0) { value, label in
                        Button(Tr.t(label)) {
                            day.weekday = value
                            onChanged()
                        }
                    }
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "calendar")
                            .font(.pulse(.caption))
                        Text(verbatim: Tr.t(day.weekdayName))
                            .font(.pulse(size: 14))
                        Image(systemName: "chevron.down")
                            .font(.pulse(.micro))
                    }
                    .foregroundColor(Pulse.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(Capsule())
                }

                Spacer()
            }
            // Dec 30 (screenshot: colour dots ran off the right edge and pushed the card left): own row, swipeable.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 2) {
                    ForEach(TrainingDayStore.presetColors, id: \.self) { hex in
                        Button {
                            day.colorHex = hex
                            onChanged()
                        } label: {
                            Circle()
                                .fill(Color(hex: hex))
                                .frame(width: 26, height: 26)
                                .overlay(
                                    Circle().stroke(
                                        day.colorHex == hex ? Color.primary : .clear,
                                        lineWidth: 2
                                    )
                                )

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                    }
                }
            }
        }
        .payaCard(padding: 12)
    }
}//
//  SessionDaysManagerView.swift
//  Paya
//
//  Created by Emin Huseynzade on 09.07.26.
//

