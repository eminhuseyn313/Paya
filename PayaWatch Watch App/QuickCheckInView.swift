import SwiftUI
import WatchKit

struct QuickCheckInView: View {

    @State private var energy: Int = 2
    @State private var soreness: Int = 1
    @State private var hasSymptom = false
    @State private var didSubmit = false

    var body: some View {
        if didSubmit {
            submittedView
        } else {
            formView
        }
    }

    // MARK: - Form
    // Emin's watch pick 11A "Bir ekran" (Dec 23): everything on one screen.
    // Energy as three battery buttons, pain as 1-5 chips with the word under them,
    // the flare / unwell tick, then Log (one scroll down on small watches).

    private var formView: some View {
        ScrollView {
            VStack(spacing: 8) {
                Text("Check-in")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.positive)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)

                // Energy
                VStack(alignment: .leading, spacing: 4) {
                    sectionLabel("ENERGY")
                    HStack(spacing: 4) {
                        energyButton(level: 1, label: String(localized: "Low"), icon: "battery.25percent")
                        energyButton(level: 2, label: String(localized: "OK"), icon: "battery.50percent")
                        energyButton(level: 3, label: String(localized: "High"), icon: "battery.100percent")
                    }
                }

                // Soreness
                VStack(alignment: .leading, spacing: 4) {
                    sectionLabel("PAIN OR SORENESS")
                    HStack(spacing: 3) {
                        ForEach(1...5, id: \.self) { level in
                            let on = soreness == level
                            Button {
                                soreness = level
                                WKInterfaceDevice.current().play(.click)
                            } label: {
                                Text("\(level)")
                                    .font(.pulse(size: 16, weight: .bold, design: .rounded))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(on ? sorenessColor(level) : WatchPulse.surface)
                                    .foregroundColor(on ? WatchPulse.onFill : WatchPulse.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .accessibilityAddTraits(on ? .isSelected : [])
                        }
                    }

                    Text(sorenessLabel)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(WatchPulse.text(on: sorenessColor(soreness)))
                        .frame(maxWidth: .infinity)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                }

                // Symptom flag
                Button {
                    hasSymptom.toggle()
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: hasSymptom ? "checkmark.square.fill" : "square")
                            .font(.pulse(size: 17, weight: .semibold))
                        // Jan 2 2027: "Flare" only for people with condition tracking on (phone sends flareEnabled).
                        Text(WatchConnectivityManager.shared.flareEnabled ? LocalizedStringKey("Flare or unwell today") : LocalizedStringKey("Unwell today"))
                            .font(.pulse(size: 13, weight: .semibold))
                            .lineLimit(2)
                            .minimumScaleFactor(0.8)
                            .multilineTextAlignment(.leading)
                        Spacer(minLength: 0)
                    }
                    .foregroundColor(hasSymptom ? WatchPulse.criticalText : WatchPulse.textSecondary)
                    .padding(.horizontal, 10)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(hasSymptom ? WatchPulse.critical.opacity(0.12) : WatchPulse.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(hasSymptom ? .isSelected : [])

                // Submit
                Button {
                    submit()
                } label: {
                    Text("Log")
                }
                .buttonStyle(.payaWatch(WatchPulse.positive))
            }
            .padding(.horizontal, 4)
        }
        .background(WatchPulse.canvas)
    }

    private func sectionLabel(_ key: LocalizedStringKey) -> some View {
        Text(key)
            .font(.pulse(size: 13, weight: .black, design: .rounded))
            .foregroundColor(WatchPulse.textTertiary)
            .tracking(0.5)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.leading, 2)
    }

    // MARK: - Submitted

    private var submittedView: some View {
        VStack(spacing: 8) {
            ZStack {
                Circle()
                    .fill(WatchPulse.positive.opacity(0.15))
                    .frame(width: 48, height: 48)
                Image(systemName: "checkmark")
                    .font(.pulse(size: 20, weight: .bold))
                    .foregroundColor(WatchPulse.positive)
            }
            Text("Logged")
                .font(.pulse(size: 15, weight: .bold, design: .rounded))
                .foregroundColor(WatchPulse.textPrimary)
            Text("Energy \(energyLabel) · Soreness \(soreness)/5")
                .font(.pulse(size: 13, weight: .medium))
                .foregroundColor(WatchPulse.textSecondary)
        }
        .padding(.top, 16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(WatchPulse.canvas)
    }

    // MARK: - Helpers

    private func energyButton(level: Int, label: String, icon: String) -> some View {
        let on = energy == level
        let color = levelColor(level)
        return Button {
            energy = level
            WKInterfaceDevice.current().play(.click)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.pulse(size: 17, weight: .semibold))
                    .foregroundColor(color)
                Text(label)
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
                    .foregroundColor(on ? WatchPulse.text(on: color) : WatchPulse.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(on ? color.opacity(0.2) : WatchPulse.surface)
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(on ? color : .clear, lineWidth: 2))
            .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    /// Each energy button keeps its own colour (same colours the selected state used before).
    private func levelColor(_ level: Int) -> Color {
        switch level {
        case 1: return WatchPulse.hydration
        case 3: return WatchPulse.positive
        default: return WatchPulse.warning
        }
    }

    private var energyLabel: String {
        switch energy {
        case 1: return String(localized: "low")
        case 3: return String(localized: "high")
        default: return String(localized: "ok")
        }
    }

    private var sorenessLabel: String {
        switch soreness {
        case 1: return String(localized: "No soreness")
        case 2: return String(localized: "A little tight")
        case 3: return String(localized: "Moderate")
        case 4: return String(localized: "Very sore")
        default: return String(localized: "Extremely sore")
        }
    }

    private func sorenessColor(_ level: Int) -> Color {
        switch level {
        case 1: return WatchPulse.positive
        case 2: return WatchPulse.recovery
        case 3: return WatchPulse.warning
        case 4: return WatchPulse.energy
        default: return WatchPulse.energy
        }
    }

    private func submit() {
        WKInterfaceDevice.current().play(.success)
        didSubmit = true

        let payload: [String: Any] = [
            "type": "quickCheckIn",
            "energy": energy,
            "soreness": soreness,
            "hasSymptom": hasSymptom,
            "timestamp": Date().timeIntervalSince1970
        ]
        WatchConnectivityManager.shared.sendCheckIn(payload)
        UserDefaults.standard.set(Date(), forKey: "morningCheckInDone")
    }
}
