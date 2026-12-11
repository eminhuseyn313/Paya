import SwiftUI

// MARK: - Inactivity nudge settings card
// One toggle (off by default). When on: how long you can sit before a nudge,
// and the hours the nudges may appear. Quiet hours from Notification
// preferences are respected automatically; nudges are at least 2 hours apart.

struct InactivityNudgeCard: View {

    @Environment(AppState.self) private var appState

    @State private var enabled = InactivityNudge.isEnabled
    @State private var idleMinutes = InactivityNudge.config.idleMinutes
    @State private var startDate = InactivityNudgeCard.date(fromMinute: InactivityNudge.config.activeStartMinute)
    @State private var endDate = InactivityNudgeCard.date(fromMinute: InactivityNudge.config.activeEndMinute)
    @State private var permissionDenied = false

    private let tint = Color(hex: "0EA5E9")

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            header
            if enabled {
                settings
            }
            if permissionDenied {
                Text(Tr.t("Turn on notifications for Paya in iPhone Settings to use this."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.criticalText)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 4)
    }

    // MARK: Pieces

    private var header: some View {
        HStack {
            SettingsIcon(icon: "figure.walk", color: tint)
            VStack(alignment: .leading, spacing: 2) {
                Text(Tr.t("Movement nudge"))
                Text(Tr.t("A gentle reminder to stand up after sitting for a while"))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            Toggle("", isOn: Binding(
                get: { enabled },
                set: { newValue in handleToggle(newValue) }
            ))
            .labelsHidden()
            .tint(tint)
        }
    }

    private var settings: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(Tr.t("Nudge me after sitting for"))
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textSecondary)
            Picker("", selection: Binding(
                get: { idleMinutes },
                set: { newValue in
                    idleMinutes = newValue
                    save()
                }
            )) {
                ForEach(InactivityNudgeConfig.allowedIdleMinutes, id: \.self) { minutes in
                    Text(Tr.f("%lld min", minutes)).tag(minutes)
                }
            }
            .pickerStyle(.segmented)
            .frame(minHeight: 44)

            hoursRow(title: Tr.t("Active from"), selection: $startDate)
            hoursRow(title: Tr.t("Active until"), selection: $endDate)

            Text(Tr.t("Quiet hours are respected. At most one nudge every 2 hours."))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    private func hoursRow(title: String, selection: Binding<Date>) -> some View {
        HStack {
            Text(title)
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textSecondary)
            Spacer()
            DatePicker("", selection: selection, displayedComponents: .hourAndMinute)
                .labelsHidden()
                .frame(minHeight: 44)
                .onChange(of: selection.wrappedValue) { _, _ in save() }
        }
    }

    // MARK: Actions

    private func handleToggle(_ newValue: Bool) {
        if !newValue {
            enabled = false
            permissionDenied = false
            InactivityNudge.isEnabled = false
            Task { await InactivityNudge.cancelAll() }
            return
        }
        Task {
            let granted = await NotificationManager.shared.requestAuthorization()
            guard granted else {
                enabled = false
                permissionDenied = true
                InactivityNudge.isEnabled = false
                return
            }
            // Step counts are already part of Paya's Health permission; this is a no-op if answered.
            await HealthKitManager.shared.requestAuthorization()
            permissionDenied = false
            enabled = true
            InactivityNudge.isEnabled = true
            save()
        }
    }

    private func save() {
        var c = InactivityNudge.config
        c.idleMinutes = idleMinutes
        c.activeStartMinute = Self.minute(from: startDate)
        c.activeEndMinute = Self.minute(from: endDate)
        InactivityNudge.config = c
        guard enabled else { return }
        Task { await InactivityNudge.refresh(profile: appState.profile) }
    }

    // MARK: Minute <-> Date helpers

    private static func date(fromMinute minute: Int) -> Date {
        let comps = DateComponents(hour: minute / 60, minute: minute % 60)
        return Calendar.current.date(from: comps) ?? Date()
    }

    private static func minute(from date: Date) -> Int {
        let c = Calendar.current.dateComponents([.hour, .minute], from: date)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}
