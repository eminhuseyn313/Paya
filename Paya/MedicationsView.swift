import SwiftUI
import SwiftData

// MARK: - Medications Card (Health tab entry point)

struct MedicationsCard: View {
    @Environment(\.modelContext) private var modelContext
    @State private var medications: [Medication] = []
    @State private var showFullView = false

    var dueCount: Int {
        medications.filter { MedicationStore.isDueToday($0, context: modelContext) }.count
    }

    var body: some View {
        Button {
            showFullView = true
        } label: {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Pulse.vitals.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: "pills.fill")
                        .foregroundColor(Pulse.vitals)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Medications")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    if medications.isEmpty {
                        Text("Track treatment schedule & adherence")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    } else if dueCount > 0 {
                        Text("\(dueCount) due today")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.warning)
                    } else {
                        Text("\(medications.count) tracked — all caught up")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
                Spacer()
                if dueCount > 0 {
                    Text("\(dueCount)")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.onFill)
                        .frame(width: 20, height: 20)
                        .background(Pulse.warning)
                        .clipShape(Circle())
                }
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
        .onAppear { medications = MedicationStore.active(context: modelContext) }
        .sheet(isPresented: $showFullView, onDismiss: {
            medications = MedicationStore.active(context: modelContext)
        }) {
            MedicationsView()
        }
    }
}

// MARK: - Medications View (full list)

struct MedicationsView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @State private var medications: [Medication] = []
    @State private var showAddSheet = false
    @State private var refreshTrigger = 0
    @State private var nearestPharmacy: OverpassService.Place? = nil

    var body: some View {
        NavigationStack {
            List {
                Section { MedicalDisclaimerFooter(kind: .medication).listRowInsets(EdgeInsets()) }
                    .listRowBackground(Color.clear)
                if !medications.isEmpty {
                    // Real supply tracking (pills remaining, refill dates)
                    // doesn't exist yet — this is a plain convenience, not
                    // triggered by a "running low" detection this app can't
                    // do yet. OpenStreetMap Overpass, free, no key.
                    if let pharmacy = nearestPharmacy {
                        Button {
                            if let url = URL(string: "https://www.openstreetmap.org/?mlat=\(pharmacy.latitude)&mlon=\(pharmacy.longitude)#map=17/\(pharmacy.latitude)/\(pharmacy.longitude)") {
                                UIApplication.shared.open(url)
                            }
                        } label: {
                            HStack {
                                SettingsIcon(icon: "cross.case.fill", color: Color(hex: "059669"))
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Nearest pharmacy")
                                        .foregroundColor(.primary)
                                    Text(pharmacy.name + Tr.f(" — %.1f km away", pharmacy.distanceMeters / 1000))
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textSecondary)
                                }
                                Spacer()
                                Image(systemName: "arrow.up.right")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textSecondary)
                            }
                        }
                    }
                }
                if medications.isEmpty {
                    Section {
                        VStack(spacing: 10) {
                            Image(systemName: "pills")
                                .font(.pulse(size: 32))
                                .foregroundColor(.secondary.opacity(0.4))
                            Text("No medications tracked yet")
                                .font(.pulse(.bodySm))
                                .foregroundColor(Pulse.textTertiary)
                            // Jan 2 2027: biologic / DMARD / flare wording only with condition tracking on (ConditionGate).
                            Text(verbatim: ConditionGate.isOnNow
                                 ? Tr.t("Add a biologic, DMARD, or any other treatment on a schedule — Paya will remind you when it's due and let you check whether it correlates with your flares.")
                                 : Tr.t("Add any medicine or supplement on a schedule — Paya will remind you when it's due."))
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 20)
                    }
                    .listRowBackground(Color.clear)
                } else {
                    Section {
                        ForEach(medications) { medication in
                            MedicationRow(medication: medication, refreshTrigger: $refreshTrigger)
                        }
                        .onDelete { indices in
                            for i in indices {
                                MedicationStore.delete(medications[i], context: modelContext)
                            }
                            reload()
                        }
                    }
                }
            }
            .navigationTitle("Medications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showAddSheet = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel("Add medication")
                }
            }
            .sheet(isPresented: $showAddSheet, onDismiss: reload) {
                AddMedicationSheet()
            }
            .onAppear(perform: reload)
        }
        .task {
            guard let coords = await WeatherService.shared.currentCoordinates() else { return }
            let pharmacies = await OverpassService.nearbyPharmacies(latitude: coords.latitude, longitude: coords.longitude)
            nearestPharmacy = pharmacies.first
        }
    }

    private func reload() {
        medications = MedicationStore.all(context: modelContext)
    }
}

private struct MedicationRow: View {
    let medication: Medication
    @Binding var refreshTrigger: Int
    @Environment(\.modelContext) private var modelContext

    var takenToday: Bool {
        MedicationStore.takenToday(medication, context: modelContext)
    }
    var isDue: Bool {
        MedicationStore.isDueToday(medication, context: modelContext)
    }
    var nextDue: Date? {
        MedicationStore.nextDueDate(medication, context: modelContext)
    }

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(medication.name)
                    .font(.pulse(size: 15, weight: .semibold))
                Text("\(medication.dose) · \(medication.frequency.displayName)")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                if let nextDue, medication.frequency != .asNeeded {
                    Text(takenToday ? Tr.t("Taken today") : (isDue ? Tr.t("Due now") : Tr.f("Next due %@", nextDue.formatted(.relative(presentation: .named)))))
                        .font(.pulse(.caption))
                        .foregroundColor(takenToday ? Pulse.positive : (isDue ? Pulse.warning : .secondary))
                }
            }
            Spacer()
            Button {
                MedicationStore.logDose(medication, context: modelContext)
                refreshTrigger += 1
                Haptics.success()
            } label: {
                Image(systemName: takenToday ? "checkmark.circle.fill" : "circle")
                    .font(.title2)
                    .foregroundColor(takenToday ? Pulse.positive : .secondary)
                    .frame(width: 44, height: 44)
            }
            .disabled(takenToday)
            .accessibilityLabel(takenToday ? Tr.t("Already taken today") : Tr.f("Mark %@ as taken", medication.name))
        }
        .padding(.vertical, 4)
        .id(refreshTrigger)
    }
}

private struct AddMedicationSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext

    @State private var name = ""
    @State private var dose = ""
    @State private var frequency: MedicationFrequency = .daily   // Jan 2 2027 (expert review): most medicines are daily

    var body: some View {
        NavigationStack {
            Form {
                Section("Medication") {
                    TextField("Name (e.g. Vitamin D, Ibuprofen)", text: $name)   // Jan 2 2027: neutral example
                    TextField("Dose (e.g. 40mg)", text: $dose)
                }
                Section("Schedule") {
                    Picker("Frequency", selection: $frequency) {
                        ForEach(MedicationFrequency.allCases) { freq in
                            Text(freq.displayName).tag(freq)
                        }
                    }
                }
            }
            .navigationTitle("Add Medication")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Save") {
                        let trimmedName = name.trimmingCharacters(in: .whitespacesAndNewlines)
                        guard !trimmedName.isEmpty else { return }
                        MedicationStore.add(name: trimmedName, dose: dose, frequency: frequency, context: modelContext)
                        dismiss()
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}
