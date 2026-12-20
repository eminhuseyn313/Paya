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

    private var formView: some View {
        ScrollView {
            VStack(spacing: 10) {
                Text("Check-in")
                    .font(.pulse(size: 15, weight: .bold, design: .rounded))
                    .foregroundColor(WatchPulse.textPrimary)

                // Energy
                VStack(spacing: 4) {
                    Text("ENERGY")
                        .font(.pulse(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(WatchPulse.textTertiary)
                        .tracking(0.5)

                    HStack(spacing: 8) {
                        energyButton(level: 1, label: String(localized: "Low"), icon: "battery.25percent")
                        energyButton(level: 2, label: String(localized: "OK"), icon: "battery.50percent")
                        energyButton(level: 3, label: String(localized: "High"), icon: "battery.100percent")
                    }
                }

                // Soreness
                VStack(spacing: 4) {
                    Text("PAIN OR SORENESS")
                        .font(.pulse(size: 13, weight: .black, design: .rounded))
                        .foregroundColor(WatchPulse.textTertiary)
                        .tracking(0.5)

                    HStack(spacing: 4) {
                        ForEach(1...5, id: \.self) { level in
                            Button {
                                soreness = level
                                WKInterfaceDevice.current().play(.click)
                            } label: {
                                Text("\(level)")
                                    .font(.pulse(size: 14, weight: .bold, design: .rounded))
                                    .frame(maxWidth: .infinity, minHeight: 44)
                                    .background(soreness == level ? sorenessColor(level).opacity(0.2) : WatchPulse.surface)
                                    .foregroundColor(soreness == level ? WatchPulse.text(on: sorenessColor(level)) : WatchPulse.textSecondary)
                                    .clipShape(RoundedRectangle(cornerRadius: 10))
                                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(soreness == level ? sorenessColor(level) : .clear, lineWidth: 2))
                            }
                            .buttonStyle(.plain)
                        }
                    }

                    Text(sorenessLabel)
                        .font(.pulse(size: 13, weight: .medium))
                        .foregroundColor(WatchPulse.textSecondary)
                }

                // Symptom flag
                Button {
                    hasSymptom.toggle()
                    WKInterfaceDevice.current().play(.click)
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: hasSymptom ? "checkmark.circle.fill" : "circle")
                            .font(.pulse(size: 13))
                        Text("Flare or unwell today")
                            .font(.pulse(size: 13, weight: .medium))
                    }
                    .foregroundColor(hasSymptom ? WatchPulse.criticalText : WatchPulse.textSecondary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(hasSymptom ? WatchPulse.critical.opacity(0.1) : WatchPulse.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                .buttonStyle(.plain)

                // Submit
                Button {
                    submit()
                } label: {
                    Text("Log")
                        .font(.pulse(size: 15, weight: .bold, design: .rounded))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(WatchPulse.positive)
            }
            .padding(.horizontal, 4)
        }
        .background(WatchPulse.canvas)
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
        .background(WatchPulse.canvas)
    }

    // MARK: - Helpers

    private func energyButton(level: Int, label: String, icon: String) -> some View {
        Button {
            energy = level
            WKInterfaceDevice.current().play(.click)
        } label: {
            VStack(spacing: 2) {
                Image(systemName: icon)
                    .font(.pulse(size: 14))
                Text(label)
                    .font(.pulse(size: 13, weight: .bold, design: .rounded))
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)
            .background(energy == level ? energyColor.opacity(0.2) : WatchPulse.surface)
            .foregroundColor(energy == level ? WatchPulse.text(on: energyColor) : WatchPulse.textSecondary)
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
    }

    private var energyColor: Color {
        switch energy {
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
