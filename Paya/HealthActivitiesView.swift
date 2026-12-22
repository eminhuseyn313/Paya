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

struct HealthActivitiesView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState
    @State private var showFocusModeSettings = false
    @State private var showHeartRateMonitor = false
    @State private var showEyeCare = false
    @State private var showMorningLight = false
    @State private var showHydration = false

    var body: some View {
        @Bindable var state = appState
        NavigationStack {
            ScrollView {
                VStack(spacing: 12) {

                    Button { showEyeCare = true } label: {
                        ActivityRow(
                            icon: "eye.fill",
                            color: Color(hex: "0EA5E9"),
                            title: "Eye Care",
                            description: Tr.f("4 reminders/day, %lld:00–%lld:00, alternating lubricating drops and the 20-20-20 rule.", LifestyleReminderSettings.eyeCareStartHour, LifestyleReminderSettings.eyeCareEndHour),
                            isOn: Binding(
                                get: { state.profile.notificationCategoryEnabled[NotificationCategory.eyeCare.rawValue] ?? false },
                                set: { state.profile.notificationCategoryEnabled[NotificationCategory.eyeCare.rawValue] = $0 }
                            )
                        )
                    }
                    .buttonStyle(PulsePress())

                    Button { showMorningLight = true } label: {
                        ActivityRow(
                            icon: "sun.max.fill",
                            color: Color(hex: "D97706"),
                            title: "Morning Light",
                            description: Tr.f("One reminder at %@ — bright light soon after waking anchors your circadian rhythm (Czeisler et al.).", morningLightLabel),
                            isOn: Binding(
                                get: { state.profile.notificationCategoryEnabled[NotificationCategory.circadian.rawValue] ?? false },
                                set: { state.profile.notificationCategoryEnabled[NotificationCategory.circadian.rawValue] = $0 }
                            )
                        )
                    }
                    .buttonStyle(PulsePress())

                    Button { showHydration = true } label: {
                        ActivityRow(
                            icon: "drop.fill",
                            color: Pulse.recovery,
                            title: "Hydration",
                            description: Tr.f("A nudge at %lld:00 if you're under 40%% of your %@L target.", LifestyleReminderSettings.hydrationCheckHour, String(format: "%.1f", Double(LifestyleReminderSettings.hydrationTargetMl) / 1000)),
                            isOn: Binding(
                                get: { state.profile.notificationCategoryEnabled[NotificationCategory.hydration.rawValue] ?? false },
                                set: { state.profile.notificationCategoryEnabled[NotificationCategory.hydration.rawValue] = $0 }
                            )
                        )
                    }
                    .buttonStyle(PulsePress())

                    Button {
                        showHeartRateMonitor = true
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Pulse.vitals.opacity(0.15))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "heart.text.square.fill")
                                    .foregroundColor(Pulse.vitals)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Heart Rate Monitor")
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Pulse.textPrimary)
                                Text("Connect a Bluetooth HR monitor to unlock the Effort Map — see which exercises actually pushed you each session")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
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

                    Button {
                        showFocusModeSettings = true
                    } label: {
                        HStack(spacing: 12) {
                            ZStack {
                                Circle()
                                    .fill(Pulse.vitals.opacity(0.15))
                                    .frame(width: 40, height: 40)
                                Image(systemName: "hand.raised.slash.fill")
                                    .foregroundColor(Pulse.vitals)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Block Distractions")
                                    .font(.pulse(size: 15, weight: .semibold))
                                    .foregroundColor(Pulse.textPrimary)
                                Text("Shield social media and other apps you choose for the duration of a training session")
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                    .fixedSize(horizontal: false, vertical: true)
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

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationTitle("Health Activities")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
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

    private var morningLightLabel: String {
        let hour = LifestyleReminderSettings.morningLightHour
        let minute = LifestyleReminderSettings.morningLightMinute
        let period = hour < 12 ? "AM" : "PM"
        let display = hour == 0 ? 12 : (hour > 12 ? hour - 12 : hour)
        return String(format: "%d:%02d %@", display, minute, period)
    }
}

private struct ActivityRow: View {
    let icon: String
    let color: Color
    let title: String
    let description: String
    var isOn: Bool

    init(icon: String, color: Color, title: String, description: String, isOn: Binding<Bool>) {
        self.icon = icon
        self.color = color
        self.title = title
        self.description = description
        self.isOn = isOn.wrappedValue
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                ZStack {
                    Circle()
                        .fill(color.opacity(0.15))
                        .frame(width: 40, height: 40)
                    Image(systemName: icon)
                        .foregroundColor(color)
                }
                Text(verbatim: Tr.t(title))
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(isOn ? "On" : "Off")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(isOn ? color : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((isOn ? color : Color.secondary).opacity(0.12))
                    .clipShape(Capsule())
                Image(systemName: "chevron.right")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            Text(verbatim: Tr.t(description))
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .payaCard(padding: 14)
    }
}
