import SwiftUI

struct HeartRateMonitorView: View {

    @Environment(\.dismiss) private var dismiss
    @Environment(AppState.self) private var appState

    var ble: BLEHeartRateManager = .shared
    var hr: LiveHRManager = .shared

    @State private var showZoneEditor: Bool = false

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {

                    StatusCard(ble: ble, hr: hr)

                    if hr.currentBPM != nil {
                        LiveHRDetailsCard(hr: hr)
                    }

                    if case .connected = ble.connectionState {
                        ConnectedActionsCard(ble: ble)
                    } else {
                        ScanControlsCard(ble: ble)
                    }

                    CompatibleDevicesInfo()

                    MaxHRCard(hr: hr, appState: appState) {
                        showZoneEditor = true
                    }

                    if showZoneEditor {
                        ZonesBreakdownCard(hr: hr)
                    }

                    Spacer().frame(height: 30)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationTitle("Heart Rate Monitor")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .onAppear {
                ble.initializeIfNeeded()
                ble.attemptAutoReconnect()
            }
        }
    }
}

struct StatusCard: View {
    var ble: BLEHeartRateManager
    var hr: LiveHRManager

    var statusColor: Color {
        switch ble.connectionState {
        case .connected: return Pulse.positive
        case .connecting, .scanning: return Pulse.warning
        case .bluetoothOff, .unauthorized: return Pulse.critical
        default: return .secondary
        }
    }

    var statusText: String {
        switch ble.connectionState {
        case .idle:                             return Tr.t("Not connected")
        case .bluetoothOff:                     return Tr.t("Bluetooth is off")
        case .unauthorized:                     return Tr.t("Bluetooth permission needed")
        case .scanning:                         return "Searching..."
        case .connecting(let name):             return Tr.f("Connecting to %@...", name)
        case .connected:
            return ble.connectedDeviceName ?? "Connected"
        case .disconnected:                     return "Disconnected"
        }
    }

    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(statusColor.opacity(0.15))
                    .frame(width: 80, height: 80)
                Image(systemName: "heart.fill")
                    .font(.pulse(size: 34))
                    .foregroundColor(statusColor)
            }
            Text(statusText)
                .font(.pulse(size: 15, weight: .semibold))
            if let battery = ble.batteryLevel {
                HStack(spacing: 4) {
                    Image(systemName: battery > 20 ? "battery.100" : "battery.25")
                        .font(.pulse(.caption))
                    Text("\(battery)%")
                        .font(.pulse(.caption))
                }
                .foregroundColor(battery > 20 ? .secondary : Pulse.warning)
            }
            if let error = ble.errorMessage {
                Text(error)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.warning)
                    .multilineTextAlignment(.center)
            }
        }
        .frame(maxWidth: .infinity)
        .payaCard(padding: 20)
    }
}

struct LiveHRDetailsCard: View {
    var hr: LiveHRManager

    @State private var pulse: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: "heart.fill")
                    .font(.title)
                    .foregroundColor(Pulse.vitals)
                    .scaleEffect(pulse ? 1.15 : 1.0)
                    .animation(
                        reduceMotion ? nil : Animation.easeInOut(duration: 1.0).repeatForever(autoreverses: true),
                        value: pulse
                    )
                Text("\(hr.currentBPM ?? 0)")
                    .font(.pulse(size: 56, weight: .bold, design: .rounded))
                    .monospacedDigit()
                VStack(alignment: .leading, spacing: 0) {
                    Text("BPM")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                    if let zone = hr.currentZone {
                        Text(zone.shortName)
                            .font(.pulse(size: 15, weight: .bold))
                            .foregroundColor(Pulse.text(on: zone.color))
                    }
                }
            }
            if let zone = hr.currentZone {
                Text(zone.displayName)
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.text(on: zone.color))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 5)
                    .background(zone.color.opacity(0.12))
                    .clipShape(Capsule())
            }
        }
        .frame(maxWidth: .infinity)
        .payaCard(padding: 20)
        .onAppear { if !reduceMotion { pulse = true } }
    }
}

struct ScanControlsCard: View {
    var ble: BLEHeartRateManager

    var isScanning: Bool {
        if case .scanning = ble.connectionState { return true }
        return false
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Available devices")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                if !isScanning && ble.discoveredDevices.isEmpty {
                    Text("Tap Scan to search")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }

            if isScanning {
                HStack(spacing: 10) {
                    ProgressView()
                    Text("Searching for heart rate monitors...")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }

            if !ble.discoveredDevices.isEmpty {
                VStack(spacing: 8) {
                    ForEach(ble.discoveredDevices) { device in
                        Button {
                            ble.connect(to: device)
                        } label: {
                            HStack(spacing: 10) {
                                Circle()
                                    .fill(device.signalStrength.color)
                                    .frame(width: 8, height: 8)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(device.name)
                                        .font(.pulse(size: 15, weight: .semibold))
                                        .foregroundColor(Pulse.textPrimary)
                                    Text("Signal: \(device.signalStrength.displayName)")
                                        .font(.pulse(.caption))
                                        .foregroundColor(Pulse.textTertiary)
                                }
                                Spacer()
                                Text("Pair")
                                    .font(.pulse(size: 13, weight: .bold))
                                    .foregroundColor(Pulse.onFill)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 5)
                                    .background(Pulse.hydration)
                                    .clipShape(Capsule())
                            }
                            .padding(10)
                            .background(Pulse.surfaceElevatedFallback)
                            .clipShape(RoundedRectangle(cornerRadius: 10))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                    }
                }
            }

            Button {
                if isScanning {
                    ble.stopScan()
                } else {
                    ble.startScan()
                    Haptics.medium()
                }
            } label: {
                HStack {
                    Image(systemName: isScanning ? "stop.fill" : "magnifyingglass")
                    Text(isScanning ? Tr.t("Stop scanning") : Tr.t("Scan for devices"))
                        .font(.pulse(size: 15, weight: .semibold))
                }
                .foregroundColor(Pulse.onFill)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(isScanning
                    ? Pulse.warning
                    : Pulse.hydration)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
        .payaCard(padding: 14)
    }
}

struct ConnectedActionsCard: View {
    var ble: BLEHeartRateManager

    var body: some View {
        Button {
            ble.disconnect()
            Haptics.medium()
        } label: {
            HStack {
                Image(systemName: "xmark.circle.fill")
                Text("Disconnect and forget")
                    .font(.pulse(size: 15, weight: .semibold))
            }
            .foregroundColor(.red)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color.red.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }
}

struct CompatibleDevicesInfo: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "info.circle.fill")
                    .foregroundColor(Pulse.hydration)
                Text("Compatible with any standard BLE HR device")
                    .font(.pulse(.caption))
                Spacer()
            }
            VStack(alignment: .leading, spacing: 4) {
                CompatBullet(text: Tr.t("Coospo armbands & chest straps (HW9, HW706, H6, H808S)"))
                CompatBullet(text: Tr.t("Polar chest straps (H10, H9, OH1)"))
                CompatBullet(text: Tr.t("Wahoo TICKR series"))
                CompatBullet(text: Tr.t("Garmin HRM-Dual, HRM-Pro, HRM-Fit"))
                CompatBullet(text: Tr.t("Any device supporting BLE profile 0x180D"))
            }
            .padding(.leading, 4)
        }
        .payaCard(padding: 14)
    }
}

struct CompatBullet: View {
    var text: String
    var body: some View {
        HStack(alignment: .top, spacing: 6) {
            Text("·").foregroundColor(Pulse.textTertiary)
            Text(text)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
    }
}

struct MaxHRCard: View {
    var hr: LiveHRManager
    var appState: AppState
    var onShowZones: () -> Void

    @State private var age: Int = 33
    @State private var maxHR: Int = 187

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Your zones")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Button {
                    onShowZones()
                } label: {
                    Text("Show breakdown")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.hydrationText)
                }
            }

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Age")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    HStack {
                        Stepper("\(age)", value: $age, in: 15...90)
                            .labelsHidden()
                        Text("\(age)")
                            .font(.pulse(size: 15, weight: .bold))
                    }
                }
                Spacer()
                VStack(alignment: .trailing, spacing: 2) {
                    Text("Max HR")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                    Text("\(maxHR) BPM")
                        .font(.pulse(size: 15, weight: .bold))
                        .foregroundColor(Pulse.vitalsText)
                }
            }
            .padding(10)
            .background(Pulse.surfaceElevatedFallback)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            Text("Max HR is estimated as 220 minus your age. Override in User Profile if you know your true max.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 14)
        .onAppear {
            age = appState.profile.age
            maxHR = hr.maxHR
        }
        .onChange(of: age) { _, newAge in
            appState.profile.age = newAge   // triggers UserProfile.age setter → updates birthYear
            hr.setMaxHRFromAge(newAge)
            maxHR = hr.maxHR
        }
    }
}

struct ZonesBreakdownCard: View {
    var hr: LiveHRManager

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Zone breakdown")
                .font(.pulse(size: 15, weight: .semibold))

            ForEach(LiveHRManager.HRZone.allCases, id: \.rawValue) { zone in
                HStack(spacing: 10) {
                    Rectangle()
                        .fill(zone.color)
                        .frame(width: 4, height: 32)
                        .clipShape(Capsule())
                    VStack(alignment: .leading, spacing: 1) {
                        Text(zone.displayName)
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.text(on: zone.color))
                        Text("\(hr.bpmForPercent(zone.lowerPercent))–\(hr.bpmForPercent(zone.lowerPercent + 0.10)) BPM")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                }
            }
        }
        .payaCard(padding: 14)
    }
}//
//  HeartRateMonitorView.swift
//  Paya
//
//  Created by Emin Huseynzade on 05.07.26.
//

