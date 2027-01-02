import SwiftUI

// MARK: - Health Activities
//
// Eye care, morning light, and distraction-blocking all existed already —
// eye care and morning light as silent background notification scheduling
// (off by default, toggle buried three taps deep in Settings → Notification
// preferences), and distraction-blocking as a single unlabeled-feeling row
// under Settings → Focus. None of them had anywhere a user would actually
// discover them. This is the front door: one page, one place, that explains
// what each does and lets you turn it on right there.

struct HealthActivitiesCard: View {
    var onOpen: () -> Void

    var body: some View {
        Button(action: onOpen) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(Color(hex: "0EA5E9").opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: "figure.mind.and.body")
                        .foregroundColor(Color(hex: "0EA5E9"))
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text("Health Activities")
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(Pulse.textPrimary)
                    Text("Eye care, morning light, and blocking distractions during sessions")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress())
    }
}

/// Sağlamlıq fəaliyyətləri, rebuilt to the mock (docs/mocks/sag.html "acts"): one list of
/// five switches. The words of each row open its own page (schedule, science, numbers);
/// the switch turns it on or off right there.
struct HealthActivitiesView: View {
    @Environment(AppState.self) private var appState
    @State private var showFocusModeSettings = false
    @State private var showHeartRateMonitor = false
    @State private var showEyeCare = false
    @State private var showMorningLight = false
    @State private var showHydration = false
    private let ble = BLEHeartRateManager.shared
    private let focus = FocusModeManager.shared

    var body: some View {
        HSSheet(title: Tr.t("Health activities")) {
            HSList {
                HSToggleRow(title: Tr.t("Eye Care"),
                            sub: Tr.f("%lld / day · %@–%@", 4,
                                      HS.clock(LifestyleReminderSettings.eyeCareStartHour),
                                      HS.clock(LifestyleReminderSettings.eyeCareEndHour)),
                            isOn: category(.eyeCare), onOpen: { showEyeCare = true })
                HSDivider()
                HSToggleRow(title: Tr.t("Morning Light"),
                            sub: HS.clock(LifestyleReminderSettings.morningLightHour, LifestyleReminderSettings.morningLightMinute),
                            isOn: category(.circadian), onOpen: { showMorningLight = true })
                HSDivider()
                HSToggleRow(title: Tr.t("Hydration"),
                            sub: HS.clock(LifestyleReminderSettings.hydrationCheckHour) + " · "
                                + HS.num(Double(LifestyleReminderSettings.hydrationTargetMl) / 1000, digits: 1) + " L",
                            isOn: category(.hydration), onOpen: { showHydration = true })
                HSDivider()
                HSRow(title: Tr.t("Heart Rate Monitor"),
                      sub: ble.connectedDeviceName ?? Tr.t("Not connected"),
                      subColor: ble.connectedDeviceName != nil ? HS.good : HS.tx2,
                      action: { showHeartRateMonitor = true })
                HSDivider()
                // Jan 2 2027 (Emin's pick 12A): named for what works now until Apple approves app blocking.
                HSRow(title: PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved) ? Tr.t("Block Distractions") : NCopy.t("Workout Focus", "Məşq rejimi"),
                      sub: (PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved) ? FocusModeManager.shared.isEnabled : UserDefaults.standard.bool(forKey: "paya_fitness_focus_set")) ? Tr.t("On") : Tr.t("Off"),
                      subColor: (PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: FocusModeSettingsView.familyControlsApproved) ? FocusModeManager.shared.isEnabled : UserDefaults.standard.bool(forKey: "paya_fitness_focus_set")) ? HS.good : HS.tx2,
                      action: { showFocusModeSettings = true })
            }
        }
        .sheet(isPresented: $showFocusModeSettings) {
            FocusModeSettingsView()
        }
        .sheet(isPresented: $showHeartRateMonitor) {
            HeartRateMonitorView()
        }
        .sheet(isPresented: $showEyeCare) {
            EyeCareDetailView()
        }
        .sheet(isPresented: $showMorningLight) {
            MorningLightDetailView()
        }
        .sheet(isPresented: $showHydration) {
            HydrationDetailView()
        }
    }

    private func category(_ c: NotificationCategory) -> Binding<Bool> {
        Binding(get: { appState.profile.notificationCategoryEnabled[c.rawValue] ?? false },
                set: { appState.profile.notificationCategoryEnabled[c.rawValue] = $0 })
    }
}
