import SwiftUI

// MARK: - Backlog U2 A (Emin, Dec 24): machine settings as a row on the exercise card
// Seat height, pin, grip… saved once per exercise and shown every time the exercise comes up.
// Kept on the device per profile (UserDefaults), like other small per-exercise preferences.

struct MachineSetting: Codable, Hashable, Identifiable {
    var id = UUID()
    var label: String
    var value: String
}

@MainActor
enum MachineSettingsStore {
    private static var key: String { "machine_settings_\(ActiveProfile.id?.uuidString ?? "default")" }
    private static func norm(_ name: String) -> String { name.lowercased().trimmingCharacters(in: .whitespaces) }

    private static func all() -> [String: [MachineSetting]] {
        guard let d = UserDefaults.standard.data(forKey: key),
              let m = try? JSONDecoder().decode([String: [MachineSetting]].self, from: d) else { return [:] }
        return m
    }
    static func get(_ exercise: String) -> [MachineSetting] { all()[norm(exercise)] ?? [] }
    static func set(_ exercise: String, _ items: [MachineSetting]) {
        var m = all()
        let clean = items.map { MachineSetting(id: $0.id, label: $0.label.trimmingCharacters(in: .whitespaces),
                                               value: $0.value.trimmingCharacters(in: .whitespaces)) }
            .filter { !$0.label.isEmpty && !$0.value.isEmpty }
        m[norm(exercise)] = clean.isEmpty ? nil : clean
        if let d = try? JSONEncoder().encode(m) { UserDefaults.standard.set(d, forKey: key) }
    }

    /// Settings make sense where something is adjusted: machines, cables, racks and benches.
    static func offersSettings(_ exercise: String) -> Bool {
        switch ExerciseEquipmentTag.classify(exercise) {
        case .machine, .cable, .barbell: return true
        default: return false
        }
    }
}

/// The row under the exercise name: one chip per saved setting, or one small "add" chip.
struct MachineSettingsRow: View {
    let exerciseName: String
    @State private var items: [MachineSetting] = []
    @State private var editing = false

    var body: some View {
        Group {
            if !items.isEmpty || MachineSettingsStore.offersSettings(exerciseName) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        Image(systemName: "slider.horizontal.3")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(Pulse.textTertiary)
                            .accessibilityHidden(true)
                        if items.isEmpty {
                            chip(NCopy.t("+ Machine setting", "+ Aparat ayarı"), quiet: true)
                        } else {
                            ForEach(items) { s in chip("\(s.label) \(s.value)", quiet: false) }
                        }
                    }
                    .padding(.horizontal, 14)
                }
            } else {
                // Keeps .onAppear running when there is nothing to show (an empty Group never appears).
                Color.clear.frame(width: 1, height: 1)
            }
        }
        .onAppear { items = MachineSettingsStore.get(exerciseName) }
        .onChange(of: exerciseName) { _, n in items = MachineSettingsStore.get(n) }
        .sheet(isPresented: $editing, onDismiss: { items = MachineSettingsStore.get(exerciseName) }) {
            MachineSettingsSheet(exerciseName: exerciseName)
                .presentationDetents([.medium, .large])
        }
    }

    private func chip(_ text: String, quiet: Bool) -> some View {
        Button { Haptics.light(); editing = true } label: {
            Text(verbatim: text)
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(quiet ? Pulse.textSecondary : Pulse.textPrimary)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(Capsule().fill(Pulse.ink.opacity(quiet ? 0.05 : 0.08)))
        }
        .buttonStyle(.plain)
        .accessibilityHint(Text(verbatim: NCopy.t("Edit machine settings", "Aparat ayarlarını dəyiş")))
    }
}

struct MachineSettingsSheet: View {
    let exerciseName: String
    @Environment(\.dismiss) private var dismiss
    @State private var items: [MachineSetting] = []

    private let presets: [(String, String)] = [
        ("Seat", "Oturacaq"), ("Pin", "Pin"), ("Back pad", "Söykənəcək"),
        ("Foot position", "Ayaq yeri"), ("Grip", "Tutuş"), ("Angle", "Bucaq"), ("Rack height", "Dayaq hündürlüyü")
    ]

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach($items) { $s in
                        HStack(spacing: 10) {
                            Text(verbatim: s.label).font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                            Spacer(minLength: 8)
                            if Int(s.value) != nil {
                                Button { bump($s, -1) } label: { Image(systemName: "minus").frame(width: 44, height: 44) }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(Text(verbatim: NCopy.t("Less", "Az")))
                            }
                            TextField(NCopy.t("Value", "Dəyər"), text: $s.value)
                                .multilineTextAlignment(.center)
                                .font(.pulse(size: 17, weight: .semibold))
                                .frame(width: 72, height: 44)
                            if Int(s.value) != nil {
                                Button { bump($s, 1) } label: { Image(systemName: "plus").frame(width: 44, height: 44) }
                                    .buttonStyle(.borderless)
                                    .accessibilityLabel(Text(verbatim: NCopy.t("More", "Çox")))
                            }
                        }
                    }
                    .onDelete { items.remove(atOffsets: $0) }
                }
                Section {
                    let used = Set(items.map(\.label))
                    let left = presets.map { NCopy.t($0.0, $0.1) }.filter { !used.contains($0) }
                    FlowChips(left) { label in
                        items.append(MachineSetting(label: label, value: label == NCopy.t("Grip", "Tutuş") ? NCopy.t("wide", "geniş") : "1"))
                    }
                } header: {
                    Text(verbatim: NCopy.t("Add", "Əlavə et"))
                }
            }
            .navigationTitle(Text(verbatim: Tr.exercise(exerciseName)))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button { MachineSettingsStore.set(exerciseName, items); Haptics.success(); dismiss() } label: {
                        Text(verbatim: NCopy.t("Save", "Saxla")).fontWeight(.semibold)
                    }
                }
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Text(verbatim: NCopy.t("Cancel", "Ləğv et")) }
                }
            }
        }
        .onAppear { items = MachineSettingsStore.get(exerciseName) }
    }

    private func bump(_ s: Binding<MachineSetting>, _ d: Int) {
        guard let v = Int(s.wrappedValue.value) else { return }
        s.wrappedValue.value = String(max(0, v + d))
        Haptics.light()
    }
}

/// Small wrapping row of tappable chips.
private struct FlowChips: View {
    let labels: [String]
    let tap: (String) -> Void
    init(_ labels: [String], tap: @escaping (String) -> Void) { self.labels = labels; self.tap = tap }

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(labels, id: \.self) { l in
                    Button { tap(l) } label: {
                        Text(verbatim: "+ " + l)
                            .font(.pulse(size: 14, weight: .semibold))
                            .foregroundColor(Pulse.textPrimary)
                            .padding(.horizontal, 12)
                            .frame(minHeight: 44)
                            .background(Capsule().fill(Pulse.ink.opacity(0.08)))
                    }
                    .buttonStyle(.borderless)
                }
            }
        }
    }
}
