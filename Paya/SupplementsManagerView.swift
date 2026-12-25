import SwiftUI
import SwiftData

struct SupplementsManagerView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    var onSave: () -> Void

    @State private var supplements: [UserSupplement] = []

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 10) {
                    ForEach(supplements, id: \.id) { supplement in
                        SupplementEditRow(
                            supplement: supplement,
                            onDelete: {
                                UserSupplementStore.delete(supplement, context: modelContext)
                                reload()
                            },
                            onChanged: { try? modelContext.save() }
                        )
                    }

                    Button {
                        _ = UserSupplementStore.add(context: modelContext)
                        reload()
                        Haptics.success()
                    } label: {
                        HStack {
                            Image(systemName: "plus.circle.fill")
                            Text("Add supplement")
                                .font(.pulse(size: 15, weight: .semibold))
                        }
                        .foregroundColor(Pulse.hydrationText)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Pulse.hydration.opacity(0.1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationTitle("My Supplements")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) {
                        onSave()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .onAppear { reload() }
    }

    private func reload() {
        UserSupplementStore.seedIfNeeded(goal: appState.profile.goal, context: modelContext)
        supplements = UserSupplementStore.all(context: modelContext)
    }
}

struct SupplementEditRow: View {

    @Bindable var supplement: UserSupplement
    let onDelete: () -> Void
    let onChanged: () -> Void
    @State private var showSchedule = false
    @State private var tick = 0   // re-reads the summary after the schedule card closes

    /// "Məşqdən sonra · B.e, Ç, C" — when and on which days (all days when none picked).
    private var scheduleSummary: String {
        _ = tick
        let key = DoseStore.key(supplement)
        let m = DoseStore.savedMeta(key, profileId: ActiveProfile.id) ?? DoseMeta(when: DoseStore.guessWhen(supplement.timing, name: supplement.name))
        if DoseStore.savedMeta(key, profileId: ActiveProfile.id) == nil {
            return NCopy.t("Choose days and time", "Günləri və saatı seç")
        }
        let days = m.weekdays.isEmpty ? NCopy.t("every day", "hər gün")
                                      : m.weekdays.map { DoseItemCardView.dayLetter($0) }.joined(separator: ", ")
        return m.when.title + " · " + days
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                TextField("Name", text: $supplement.name)
                    .font(.pulse(size: 15, weight: .semibold))
                    .onChange(of: supplement.name) { _, _ in onChanged() }

                Toggle("", isOn: $supplement.isActive)
                    .labelsHidden()
                    .tint(Pulse.positive)
                    .onChange(of: supplement.isActive) { _, _ in onChanged() }

                Button(action: onDelete) {
                    Image(systemName: "trash")
                        .font(.pulse(.caption))
                        .foregroundColor(.red)
                        .frame(width: 44, height: 44)
                        .background(Color.red.opacity(0.08))
                        .clipShape(Circle())
                }
            }
            HStack(spacing: 8) {
                TextField("Dose (e.g. 5g)", text: $supplement.dose)
                    .font(.pulse(.caption))
                    .padding(8)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .onChange(of: supplement.dose) { _, _ in onChanged() }
                // Emin Dec 25: time, "after gym" and weekdays are picked here (was a free-text field
                // the schedule never read). Opens the same card as the dose list.
                Button { onChanged(); showSchedule = true } label: {
                    HStack(spacing: 6) {
                        Image(systemName: "clock")
                        Text(verbatim: scheduleSummary).lineLimit(1)
                        Spacer(minLength: 0)
                        Image(systemName: "chevron.right").font(.pulse(size: 11, weight: .bold))
                    }
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textPrimary)
                    .padding(8)
                    .frame(minHeight: 44)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)
            }
        }
        .sheet(isPresented: $showSchedule, onDismiss: { tick += 1 }) {
            DoseItemCardView(key: DoseStore.key(supplement), name: supplement.name, dose: supplement.dose, kind: .supplement)
        }
        .payaCard(padding: 12)
        .opacity(supplement.isActive ? 1.0 : 0.5)
    }
}//
//  SupplementsManagerView.swift
//  Paya
//
//  Created by Emin Huseynzade on 11.07.26.
//

