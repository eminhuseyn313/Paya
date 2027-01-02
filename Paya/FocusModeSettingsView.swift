import SwiftUI
#if PAYA_FAMILY_CONTROLS
import FamilyControls
#endif

struct FocusModeSettingsView: View {
    /// QA Dec 31 (App Review 2.1): Apple has not approved the Family Controls (Screen Time) entitlement yet,
    /// so "Block apps" always failed. Set this to true once Apple approves Paya's Family Controls request;
    /// until then the "Block apps" section is hidden in Release builds. Workout Focus is not affected.
    nonisolated static let familyControlsApproved = false

    /// Debug builds keep the section, so the request can still be tried while waiting for Apple.
    private static var showBlockApps: Bool {
        #if DEBUG
        return true
        #else
        return familyControlsApproved
        #endif
    }

    @Environment(\.dismiss) private var dismiss
    @State private var manager = FocusModeManager.shared
    @State private var isRequesting = false
    @AppStorage("paya_fitness_focus_set") private var focusSet = false
    #if PAYA_FAMILY_CONTROLS
    @State private var showPicker = false
    #endif

    var body: some View {
        NavigationStack {
            Form {
                // Dec 30 (Emin: "Yol: B", "İkisi də: Bəli"): B works now, A when Apple allows it.
                fitnessFocusSection

                if Self.showBlockApps {   // QA Dec 31: hidden until Apple approves Family Controls
                Section {
                    Text(verbatim: NCopy.t("Blocks the apps you choose for as long as a workout runs in Paya. Needs Apple's approval first.",
                                           "Seçdiyin tətbiqlər məşq boyu açılmır. Əvvəl Apple icazə verməlidir."))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                } header: {
                    Text(verbatim: NCopy.t("Block apps", "Tətbiqləri bağla"))
                }

                #if PAYA_FAMILY_CONTROLS
                familyControlsSection
                #else
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Not available in this build")
                            .font(.pulse(size: 15, weight: .semibold))
                        Text("App blocking requires the FamilyControls capability, which needs a paid Apple Developer account with explicit approval from Apple.")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }
                #endif
                }
            }
            // Jan 2 2027 (Emin's pick 12A): the title names what works now.
            .navigationTitle(Self.showBlockApps ? NCopy.t("Lock apps during workouts", "Məşqdə tətbiqləri kilidlə") : NCopy.t("Workout Focus", "Məşq rejimi"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                }
            }
            #if PAYA_FAMILY_CONTROLS
            .familyActivityPicker(isPresented: $showPicker, selection: Binding(
                get: { manager.selection },
                set: { manager.selection = $0 }
            ))
            #endif
        }
    }

    // MARK: B · iOS Fitness Focus (no Apple approval needed)

    private var fitnessFocusSection: some View {
        Section {
            VStack(alignment: .leading, spacing: 10) {
                step(1, NCopy.t("Settings → Focus → + → Fitness", "Ayarlar → Focus → + → Fitness"))
                step(2, NCopy.t("Allow notifications: keep Paya. Leave out Instagram, X, TikTok: they go quiet.",
                                "Bildirişlər: Paya qalsın. Instagram, X, TikTok-u əlavə etmə, onlar susacaq."))
                step(3, NCopy.t("Turn On Automatically → When Starting a Workout (Apple Watch).",
                                "Avtomatik aç → məşq başlayanda (Apple Watch)."))
            }
            .padding(.vertical, 4)
            Button {
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
            } label: {
                Label(NCopy.t("Open Settings", "Ayarları aç"), systemImage: "gear")
                    .frame(minHeight: 44)
            }
            Toggle(NCopy.t("I set it up", "Qurdum"), isOn: $focusSet)
        } header: {
            Text(verbatim: NCopy.t("Workout Focus · works now", "Məşq rejimi · indi işləyir"))
        } footer: {
            Text(verbatim: NCopy.t("No Apple Watch: turn Fitness on in Control Center before you start.",
                                   "Saat yoxdursa: başlamazdan əvvəl Control Center-dən Fitness-i aç."))
        }
    }

    private func step(_ n: Int, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(verbatim: "\(n)")
                .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.onFill)
                .frame(width: 24, height: 24)
                .background(Circle().fill(Pulse.energy))
            Text(verbatim: text)
                .font(.pulse(size: 15)).foregroundColor(Pulse.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    #if PAYA_FAMILY_CONTROLS
    private var selectedCount: Int {
        manager.selection.applicationTokens.count + manager.selection.categoryTokens.count
    }

    @ViewBuilder
    private var familyControlsSection: some View {
        Section {
            switch manager.authorizationStatus {
            case .approved:
                Toggle("Block during sessions", isOn: Binding(
                    get: { manager.isEnabled },
                    set: { manager.isEnabled = $0 }
                ))

                Button {
                    showPicker = true
                } label: {
                    HStack {
                        Text("Choose apps to block")
                        Spacer()
                        Text(selectedCount > 0 ? "\(selectedCount) selected" : "None")
                            .foregroundColor(Pulse.textSecondary)
                    }
                }

            case .notDetermined:
                Button {
                    Task {
                        isRequesting = true
                        await manager.requestAuthorization()
                        isRequesting = false
                    }
                } label: {
                    if isRequesting {
                        HStack {
                            Spacer()
                            SwiftUI.ProgressView()
                            Spacer()
                        }
                    } else {
                        Text("Allow Screen Time Access")
                    }
                }
                .disabled(isRequesting)

                if let error = manager.lastAuthorizationError {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Couldn't get permission")
                            .font(.pulse(size: 15, weight: .semibold))
                            .foregroundColor(Color(hex: "DC2626"))
                        Text(error)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                        Text(verbatim: NCopy.t("Apple hasn't approved this for Paya yet. Use Workout Focus above until then.",
                                               "Apple hələ Paya-ya icazə verməyib. O vaxta qədər yuxarıdakı Məşq rejimini işlət."))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textSecondary)
                    }
                }

            case .denied:
                VStack(alignment: .leading, spacing: 6) {
                    Text("Screen Time access was denied.")
                        .font(.pulse(size: 15, weight: .semibold))
                    Text("Enable it in Settings → Screen Time → Paya, then come back here.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                }

            case .approvedWithDataAccess:
                Toggle("Block during sessions", isOn: Binding(
                    get: { manager.isEnabled },
                    set: { manager.isEnabled = $0 }
                ))

                Button {
                    showPicker = true
                } label: {
                    HStack {
                        Text("Choose apps to block")
                        Spacer()
                        Text(selectedCount > 0 ? "\(selectedCount) selected" : "None")
                            .foregroundColor(Pulse.textSecondary)
                    }
                }

            @unknown default:
                EmptyView()
            }
        } footer: {
            if manager.authorizationStatus == .approved {
                Text("Paya can turn this on or off but never sees which specific apps you chose — Apple keeps that private even from the app that set it up.")
            }
        }
    }
    #endif
}
