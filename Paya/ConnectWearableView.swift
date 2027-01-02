import SwiftUI

// MARK: - Connect Wearable View
// Guides user through connecting supported wearables via Apple Health.

struct ConnectWearableView: View {

    @Environment(\.dismiss) private var dismiss

    var biometrics: BiometricStore

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    WearableHeaderCard()

                    DetectedSourcesCard(sources: biometrics.sourcesDetected)

                    FitbitSyncGuideCard()   // Z9: Google Health → Apple Health

                    LiveWorkoutCapabilityCard()

                    AmazfitWalkthroughCard()

                    OtherWearablesCard()

                    HowItWorksCard()

                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, 16)
                .padding(.top, 8)
            }
            .navigationTitle("Connect Wearable")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }
                        .fontWeight(.semibold)
                }
            }
            .background(Pulse.canvasFallback.ignoresSafeArea())
        }
    }
}

// MARK: - Header

struct WearableHeaderCard: View {
    var body: some View {
        VStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(Color(hex: "2563EB").opacity(0.12))
                    .frame(width: 72, height: 72)
                Image(systemName: "applewatch.watchface")
                    .font(.pulse(size: 36))
                    .foregroundColor(Color(hex: "2563EB"))
            }
            Text("Connect through Apple Health")
                .font(.title3.bold())
            Text("Paya can read supported metrics after a device or companion app writes them to Apple Health. Available metrics and sync timing vary by device.")
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textTertiary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .payaCard(padding: 20)
    }
}

// MARK: - Detected Sources

struct DetectedSourcesCard: View {
    var sources: Set<BiometricSource>

    var sortedSources: [BiometricSource] {
        Array(sources).sorted { $0.displayName < $1.displayName }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundColor(Color(hex: "059669"))
                Text("Detected in Apple Health")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }

            if sortedSources.isEmpty {
                HStack(spacing: 10) {
                    Image(systemName: "info.circle")
                        .foregroundColor(Pulse.textTertiary)
                    Text("No wearable data yet. Follow the walkthrough below to connect your device.")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(12)
                .background(Pulse.surfaceElevatedFallback)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                VStack(spacing: 8) {
                    ForEach(sortedSources, id: \.self) { source in
                        HStack(spacing: 10) {
                            Image(systemName: source.icon)
                                .foregroundColor(Color(hex: "2563EB"))
                                .frame(width: 24)
                            Text(source.displayName)
                                .font(.pulse(size: 15, weight: .semibold))
                            Spacer()
                            Image(systemName: "checkmark")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Color(hex: "059669"))
                        }
                        .padding(10)
                        .background(Pulse.surfaceElevatedFallback)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
        .payaCard(padding: 16)
    }
}

// MARK: - Live workout capability

struct LiveWorkoutCapabilityCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Label("Live workout coaching", systemImage: "applewatch.watchface")
                .font(.pulse(size: 15, weight: .semibold))
                .foregroundColor(Color(hex: "2563EB"))

            Text("Live session tracking and wrist-motion coaching are available while a Paya workout is running on Apple Watch. Data imported from other wearables through Apple Health does not provide live exercise tracking.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 16)
    }
}

// MARK: - Amazfit Walkthrough

struct AmazfitWalkthroughCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "watch.analog")
                    .foregroundColor(Color(hex: "B45309"))
                Text("Amazfit / Zepp")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
                Text("3 steps")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(Capsule())
            }

            VStack(alignment: .leading, spacing: 10) {
                WalkthroughStep(
                    number: 1,
                    title: Tr.t("Open the Zepp app"),
                    detail: Tr.t("Make sure your watch is synced. If not installed, download 'Zepp' from the App Store.")
                )
                WalkthroughStep(
                    number: 2,
                    title: Tr.t("Go to Profile → Apps → Health"),
                    detail: Tr.t("Tap on Apple Health integration.")
                )
                WalkthroughStep(
                    number: 3,
                    title: Tr.t("Choose what to share"),
                    detail: Tr.t("Paya can use sleep, heart rate, heart rate variability, and steps. Enable only what you’re comfortable sharing; change access anytime in Apple Health settings.")
                )
            }

            Button {
                if let url = URL(string: "zepplife://") {
                    UIApplication.shared.open(url) { success in
                        if !success {
                            if let appstoreURL = URL(string: "https://apps.apple.com/app/id1495558352") {
                                UIApplication.shared.open(appstoreURL)
                            }
                        }
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "arrow.up.right.square.fill")
                    Text("Open Zepp app")
                        .font(.pulse(size: 15, weight: .semibold))
                }
                .foregroundColor(Color.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(Color(hex: "B45309"))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
        .payaCard(padding: 16)
    }
}

struct WalkthroughStep: View {
    var number: Int
    var title: String
    var detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ZStack {
                Circle()
                    .fill(Color(hex: "B45309").opacity(0.15))
                    .frame(width: 28, height: 28)
                Text("\(number)")
                    .font(.pulse(size: 13, weight: .bold))
                    .foregroundColor(Color(hex: "B45309"))
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.pulse(size: 15, weight: .semibold))
                Text(detail)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
    }
}

// MARK: - Other Wearables

struct OtherWearablesCard: View {

    private let wearables: [(BiometricSource, String)] = [
        (.fitbit, Tr.t("Fitbit Air: Google Health app → Apps and services → Apple Health → allow steps, sleep, workouts and heart rate. HRV is not shared yet, so Paya uses resting heart rate and sleep for recovery.")),
        (.whoop, Tr.t("Set up automatically via WHOOP app")),
        (.oura, Tr.t("Oura app → Settings → Integrations → Apple Health")),
        (.garmin, Tr.t("Garmin Connect → Settings → Apple Health")),
        (.polar, Tr.t("Polar Flow → Settings → Apple Health")),
        (.withings, Tr.t("Withings app → Profile → Apple Health"))
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "figure.walk")
                    .foregroundColor(Color(hex: "059669"))
                Text("Other wearables")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }

            VStack(spacing: 8) {
                ForEach(wearables, id: \.0) { pair in
                    HStack(spacing: 10) {
                        Image(systemName: pair.0.icon)
                            .foregroundColor(Color(hex: "2563EB"))
                            .frame(width: 24)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(pair.0.displayName)
                                .font(.pulse(size: 15, weight: .semibold))
                            Text(pair.1)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .lineLimit(2)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .payaCard(padding: 16)
    }
}

// MARK: - How It Works

struct HowItWorksCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "lock.shield.fill")
                    .foregroundColor(Color(hex: "059669"))
                Text("How Paya uses your data")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }

            VStack(alignment: .leading, spacing: 10) {
                InfoBullet(
                    icon: "brain.head.profile",
                    text: ConditionGate.isOnNow   // Jan 2 2027: flare wording only with condition tracking on
                        ? Tr.t("Paya learns what is normal for you over 14 days. Then it can spot changes that may point to a flare.")
                        : Tr.t("Paya learns what is normal for you over 14 days. Then it can spot changes in your recovery.")
                )
                InfoBullet(
                    icon: "iphone.and.arrow.forward",
                    text: Tr.t("All processing happens on-device. Your biometrics never leave your iPhone.")
                )
                InfoBullet(
                    icon: "waveform.path.ecg",
                    text: ConditionGate.isOnNow
                        ? Tr.t("The more you log, the smarter it gets. Flare-day tags help the model learn your unique pattern.")
                        : Tr.t("The more you log, the smarter it gets.")
                )
            }
        }
        .payaCard(padding: 16)
    }
}

struct InfoBullet: View {
    var icon: String
    var text: String

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(Color(hex: "2563EB"))
                .frame(width: 20)
            Text(text)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
