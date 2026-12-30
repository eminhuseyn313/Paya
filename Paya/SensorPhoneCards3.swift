import ARKit
import AuthenticationServices
import CryptoKit
import HealthKit
import RealityKit
import SwiftUI

// MARK: - N19 Body scan view (ARKit body tracking)
//
// Rear camera, stand 2–3 m away, arms a little out. ARKit's body skeleton gives shoulder and hip
// joint positions; we average 3 seconds and save shoulder width, hip width and their ratio.
// Joint centres are not skin edges, so the centimetres are approximate. The ratio (V-shape) is
// the steadier number to follow. Needs an iPhone with A12 chip or newer. Nothing is saved but
// the three numbers; no picture or video is kept.

struct BodyScanView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var model = BodyScanModel()

    var body: some View {
        ZStack {
            if ARBodyTrackingConfiguration.isSupported {
                BodyARView(model: model).ignoresSafeArea()
            } else {
                Color.black.ignoresSafeArea()
                Text(NCopy.t("This iPhone can't track the body", "Bu iPhone bədəni izləyə bilmir"))
                    .font(.pulse(size: 17, weight: .semibold)).foregroundColor(.white).padding()
            }
            VStack {
                HStack {
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 17, weight: .bold)).frame(width: 44, height: 44)
                            .background(Circle().fill(.black.opacity(0.5))).foregroundColor(.white)
                    }
                    .accessibilityLabel(NCopy.t("Close", "Bağla"))
                }
                .padding()
                Spacer()
                VStack(spacing: 8) {
                    if let r = model.result {
                        Text(verbatim: String(format: "%.2f", r.ratio)).font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
                        Text(verbatim: NCopy.f("Shoulders %@ cm · hips %@ cm", "Çiyin %@ sm · bud %@ sm",
                                               String(Int(r.shoulder.rounded())), String(Int(r.hip.rounded()))))
                            .font(.pulse(size: 15, weight: .medium))
                        if let prev = model.previousRatio {
                            Text(verbatim: NCopy.f("Last time %@", "Keçən dəfə %@", String(format: "%.2f", prev)))
                                .font(.pulse(size: 13, weight: .medium)).opacity(0.8)
                        }
                    } else {
                        Text(model.tracking ? NCopy.f("Hold still · %lld", "Tərpənmə · %lld", model.countdown)
                                            : NCopy.t("Stand 2–3 m away, whole body in view", "2–3 m uzaqda dur, bütün bədən görünsün"))
                            .font(.pulse(size: 17, weight: .semibold)).multilineTextAlignment(.center)
                    }
                }
                .foregroundColor(.white)
                .padding(18)
                .frame(maxWidth: .infinity)
                .background(RoundedRectangle(cornerRadius: 22).fill(.black.opacity(0.6)))
                .padding()
            }
        }
    }
}

@MainActor
@Observable
final class BodyScanModel {
    struct Result { let shoulder: Double; let hip: Double; var ratio: Double { hip > 0 ? shoulder / hip : 0 } }
    var tracking = false
    var countdown = 3
    var result: Result?
    var previousRatio: Double? = {
        guard let e = BodyScanStore.all().last, e.hipCm > 0 else { return nil }
        return e.shoulderCm / e.hipCm
    }()
    @ObservationIgnored private var samples: [(Double, Double)] = []
    @ObservationIgnored private var started: Date?

    func feed(shoulder: Double, hip: Double) {
        guard result == nil, shoulder > 0.15, shoulder < 0.8, hip > 0.1, hip < 0.7 else { return }
        if started == nil { started = Date() }
        tracking = true
        samples.append((shoulder, hip))
        let t = Date().timeIntervalSince(started!)
        countdown = max(0, 3 - Int(t))
        if t >= 3, samples.count >= 20 {
            let s = samples.map(\.0).sorted()[samples.count / 2] * 100
            let h = samples.map(\.1).sorted()[samples.count / 2] * 100
            result = Result(shoulder: s, hip: h)
            BodyScanStore.add(.init(date: Date(), shoulderCm: s, hipCm: h))
        }
    }

    func lost() { if result == nil { tracking = false; samples = []; started = nil; countdown = 3 } }
}

private struct BodyARView: UIViewRepresentable {
    let model: BodyScanModel

    func makeCoordinator() -> Coordinator { Coordinator(model: model) }

    func makeUIView(context: Context) -> ARView {
        let v = ARView(frame: .zero, cameraMode: .ar, automaticallyConfigureSession: false)
        let cfg = ARBodyTrackingConfiguration()
        cfg.automaticSkeletonScaleEstimationEnabled = true
        v.session.delegate = context.coordinator
        v.session.run(cfg)
        return v
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: Coordinator) { uiView.session.pause() }

    final class Coordinator: NSObject, ARSessionDelegate {
        let model: BodyScanModel
        init(model: BodyScanModel) { self.model = model }

        func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
            guard let body = anchors.compactMap({ $0 as? ARBodyAnchor }).first else { return }
            let sk = body.skeleton
            func pos(_ name: String) -> SIMD3<Float>? {
                guard let m = sk.modelTransform(for: ARSkeleton.JointName(rawValue: name)) else { return nil }
                return SIMD3(m.columns.3.x, m.columns.3.y, m.columns.3.z)
            }
            guard let ls = pos("left_shoulder_1_joint"), let rs = pos("right_shoulder_1_joint"),
                  let lh = pos("left_upLeg_joint"), let rh = pos("right_upLeg_joint") else { return }
            let sh = Double(simd_distance(ls, rs)), hp = Double(simd_distance(lh, rh))
            let tracked = body.isTracked
            Task { @MainActor in
                if tracked { self.model.feed(shoulder: sh, hip: hp) } else { self.model.lost() }
            }
        }
    }
}

// MARK: - N20 AirPods Pro 3 / Powerbeats Pro 2 pulse without a Watch

/// When "AirPods nəbzi" is on and no Watch is connected, a Paya workout also runs an iPhone
/// workout session (iOS 17+). Heart-rate headphones send their pulse into it, and the live pulse
/// pill reads it. The phone's workout is thrown away at the end (the session is saved by Paya
/// as before), so Apple Health gets no second copy.
@MainActor
final class PhoneWorkoutHR {
    static let shared = PhoneWorkoutHR()
    static let enabledKey = "paya_airpods_hr"

    fileprivate(set) var bpm: Int?
    fileprivate(set) var bpmDate: Date?
    /// The live session lives in an iOS 26 class: an iPhone workout builder exists only from iOS 26.
    private var runner: AnyObject?

    var freshBPM: Int? {
        guard let b = bpm, let d = bpmDate, Date().timeIntervalSince(d) < 20 else { return nil }
        return b
    }

    func startIfNeeded() {
        guard UserDefaults.standard.bool(forKey: Self.enabledKey), runner == nil,
              !WatchSessionManager.shared.isConnected, HKHealthStore.isHealthDataAvailable() else { return }
        if #available(iOS 26.0, *) {
            let r = PhoneWorkoutRunner(owner: self)
            if r.start() { runner = r }
        }
    }

    func stop() {
        if #available(iOS 26.0, *), let r = runner as? PhoneWorkoutRunner { r.stop() }
        runner = nil; bpm = nil
    }

    fileprivate func failed() { runner = nil }
}

@available(iOS 26.0, *)
@MainActor
private final class PhoneWorkoutRunner: NSObject, HKLiveWorkoutBuilderDelegate, HKWorkoutSessionDelegate {
    private weak var owner: PhoneWorkoutHR?
    private var session: HKWorkoutSession?
    private var builder: HKLiveWorkoutBuilder?

    init(owner: PhoneWorkoutHR) { self.owner = owner }

    func start() -> Bool {
        let store = HealthKitManager.shared.healthStore
        let cfg = HKWorkoutConfiguration()
        cfg.activityType = .traditionalStrengthTraining
        cfg.locationType = .indoor
        do {
            let s = try HKWorkoutSession(healthStore: store, configuration: cfg)
            let b = s.associatedWorkoutBuilder()
            b.dataSource = HKLiveWorkoutDataSource(healthStore: store, workoutConfiguration: cfg)
            s.delegate = self
            b.delegate = self
            session = s; builder = b
            let now = Date()
            s.startActivity(with: now)
            b.beginCollection(withStart: now) { _, _ in }
            return true
        } catch {
            return false
        }
    }

    func stop() {
        guard let s = session else { return }
        s.end()
        let b = builder
        b?.endCollection(withEnd: Date()) { _, _ in b?.discardWorkout() }
        session = nil; builder = nil
    }

    nonisolated func workoutBuilder(_ workoutBuilder: HKLiveWorkoutBuilder, didCollectDataOf collectedTypes: Set<HKSampleType>) {
        let hr = HKQuantityType(.heartRate)
        guard collectedTypes.contains(hr),
              let q = workoutBuilder.statistics(for: hr)?.mostRecentQuantity() else { return }
        let v = Int(q.doubleValue(for: HKUnit.count().unitDivided(by: .minute())).rounded())
        Task { @MainActor in self.owner?.bpm = v; self.owner?.bpmDate = Date() }
    }
    nonisolated func workoutBuilderDidCollectEvent(_ workoutBuilder: HKLiveWorkoutBuilder) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didChangeTo toState: HKWorkoutSessionState,
                                    from fromState: HKWorkoutSessionState, date: Date) {}
    nonisolated func workoutSession(_ workoutSession: HKWorkoutSession, didFailWithError error: Error) {
        Task { @MainActor in self.session = nil; self.builder = nil; self.owner?.failed() }
    }
}

// MARK: - N24 Fitbit / Pixel Watch HRV straight from Google Health

/// Google Health API (the Fitbit Web API's replacement, health.googleapis.com/v4). Its scopes
/// are Restricted: until Google reviews Paya, only accounts added as "test users" in your Google
/// Cloud project can sign in. Paste the iOS OAuth client ID once; sign-in uses PKCE in a
/// browser sheet; the token stays on this phone. The value is RMSSD (Fitbit's HRV), which is a
/// different number from Apple's SDNN, so it is shown on its own and not mixed into readiness.
/// UNVERIFIED: the list path below follows Google's dataTypes/dataPoints naming; the exact scope
/// URL and path could not be read from Google's pages here, so test with your account first.
@MainActor
@Observable
final class GoogleHealthHRV {
    static let shared = GoogleHealthHRV()
    var clientId: String = UserDefaults.standard.string(forKey: "paya_gh_client_id") ?? "" {
        didSet { UserDefaults.standard.set(clientId, forKey: "paya_gh_client_id") }
    }
    private(set) var lastHRV: Double? = UserDefaults.standard.object(forKey: "paya_gh_hrv") as? Double
    private(set) var status: String = ""
    @ObservationIgnored private var auth: ASWebAuthenticationSession?
    @ObservationIgnored private let anchor = AnchorProvider()

    /// Window for the sign-in sheet (kept outside the @Observable class).
    private final class AnchorProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
        func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
            MainActor.assumeIsolated {
                UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first ?? ASPresentationAnchor()
            }
        }
    }

    static let scope = "https://www.googleapis.com/auth/health_metrics_and_measurements.readonly"
    var connected: Bool { KeychainLite.get("paya_gh_refresh") != nil }

    /// "123-abc.apps.googleusercontent.com" → "com.googleusercontent.apps.123-abc"
    private var redirectScheme: String {
        clientId.components(separatedBy: ".").reversed().joined(separator: ".")
    }

    func connect() {
        guard !clientId.isEmpty else { status = NCopy.t("Paste the client ID first", "Əvvəl client ID-ni yapışdır"); return }
        let verifier = Self.randomString(64)
        let challenge = Data(SHA256.hash(data: Data(verifier.utf8))).base64URL
        var c = URLComponents(string: "https://accounts.google.com/o/oauth2/v2/auth")!
        c.queryItems = [
            .init(name: "client_id", value: clientId),
            .init(name: "redirect_uri", value: "\(redirectScheme):/oauth2redirect"),
            .init(name: "response_type", value: "code"),
            .init(name: "scope", value: Self.scope),
            .init(name: "code_challenge", value: challenge),
            .init(name: "code_challenge_method", value: "S256"),
            .init(name: "access_type", value: "offline"),
            .init(name: "prompt", value: "consent"),
        ]
        guard let url = c.url else { return }
        let s = ASWebAuthenticationSession(url: url, callbackURLScheme: redirectScheme) { [weak self] cb, err in
            guard let cb, err == nil,
                  let code = URLComponents(url: cb, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "code" })?.value else {
                Task { @MainActor in self?.status = NCopy.t("Sign-in cancelled", "Giriş dayandırıldı") }
                return
            }
            Task { @MainActor in await self?.exchange(code: code, verifier: verifier) }
        }
        s.presentationContextProvider = anchor
        s.prefersEphemeralWebBrowserSession = true
        auth = s
        s.start()
    }

    private func exchange(code: String, verifier: String) async {
        let body = ["code": code, "client_id": clientId, "code_verifier": verifier,
                    "redirect_uri": "\(redirectScheme):/oauth2redirect", "grant_type": "authorization_code"]
        guard let json = await Self.post("https://oauth2.googleapis.com/token", body),
              let refreshToken = json["refresh_token"] as? String else {
            status = NCopy.t("Google didn't accept the sign-in", "Google girişi qəbul etmədi"); return
        }
        KeychainLite.set("paya_gh_refresh", refreshToken)
        await self.refresh()
    }

    func refresh() async {
        guard let rt = KeychainLite.get("paya_gh_refresh") else { return }
        guard let tok = await Self.post("https://oauth2.googleapis.com/token",
                                        ["client_id": clientId, "refresh_token": rt, "grant_type": "refresh_token"]),
              let access = tok["access_token"] as? String else {
            status = NCopy.t("Sign in again", "Yenidən daxil ol"); return
        }
        var req = URLRequest(url: URL(string: "https://health.googleapis.com/v4/users/me/dataTypes/daily-heart-rate-variability/dataPoints?pageSize=7")!)
        req.setValue("Bearer \(access)", forHTTPHeaderField: "Authorization")
        guard let r = try? await URLSession.shared.data(for: req),
              (r.1 as? HTTPURLResponse)?.statusCode == 200,
              let obj = try? JSONSerialization.jsonObject(with: r.0) else {
            status = NCopy.t("No HRV from Google yet", "Google-dan hələ nəbz dəyişkənliyi (HRV) gəlmədi"); return
        }
        if let v = Self.findNumber("averageHeartRateVariabilityMilliseconds", in: obj) {
            lastHRV = v
            UserDefaults.standard.set(v, forKey: "paya_gh_hrv")
            status = ""
        } else {
            status = NCopy.t("No HRV from Google yet", "Google-dan hələ nəbz dəyişkənliyi (HRV) gəlmədi")
        }
    }

    func disconnect() { KeychainLite.delete("paya_gh_refresh"); lastHRV = nil; UserDefaults.standard.removeObject(forKey: "paya_gh_hrv") }

    private static func findNumber(_ key: String, in obj: Any) -> Double? {
        if let d = obj as? [String: Any] {
            if let v = d[key] as? Double { return v }
            for v in d.values { if let f = findNumber(key, in: v) { return f } }
        } else if let a = obj as? [Any] {
            for v in a.reversed() { if let f = findNumber(key, in: v) { return f } }   // newest last in a list
        }
        return nil
    }

    private static func post(_ url: String, _ form: [String: String]) async -> [String: Any]? {
        var req = URLRequest(url: URL(string: url)!)
        req.httpMethod = "POST"
        req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        req.httpBody = form.map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")" }
            .joined(separator: "&").data(using: .utf8)
        guard let r = try? await URLSession.shared.data(for: req) else { return nil }
        return (try? JSONSerialization.jsonObject(with: r.0)) as? [String: Any]
    }

    private static func randomString(_ n: Int) -> String {
        let chars = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return String((0..<n).map { _ in chars.randomElement()! })
    }
}

private extension Data {
    var base64URL: String {
        base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

/// Tiny Keychain wrapper for the Google refresh token (never in UserDefaults).
enum KeychainLite {
    static func set(_ k: String, _ v: String) {
        delete(k)
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrAccount: k, kSecValueData: Data(v.utf8),
                                  kSecAttrAccessible: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly]
        SecItemAdd(q as CFDictionary, nil)
    }
    static func get(_ k: String) -> String? {
        var out: AnyObject?
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrAccount: k, kSecReturnData: true,
                                  kSecMatchLimit: kSecMatchLimitOne]
        let ok = SecItemCopyMatching(q as CFDictionary, &out)
        guard ok == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }
    static func delete(_ k: String) {
        let q: [CFString: Any] = [kSecClass: kSecClassGenericPassword, kSecAttrAccount: k]
        SecItemDelete(q as CFDictionary)
    }
}

struct GoogleHealthHRVView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var g = GoogleHealthHRV.shared

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let v = g.lastHRV {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: "\(Int(v.rounded()))").font(.system(size: 52, weight: .bold, design: .rounded)).monospacedDigit()
                            Text(verbatim: "ms").font(.pulse(size: 17, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                        }
                        .foregroundColor(Pulse.textPrimary)
                        Text(NCopy.t("Fitbit heart variability (RMSSD), last night", "Fitbit nəbz dəyişkənliyi (RMSSD), dünən gecə"))
                            .font(.pulse(size: 14, weight: .medium)).foregroundColor(Pulse.textSecondary)
                    }
                    if !g.connected {
                        Text(NCopy.t("Needs a Google Cloud project with the Google Health API, an iOS OAuth client, and your Google account added as a test user. Until Google reviews Paya, only test users can sign in.",
                                     "Google Cloud layihəsi (Google Health API), iOS OAuth client və test istifadəçisi kimi əlavə olunmuş Google hesabın lazımdır. Google Paya-nı yoxlayana qədər yalnız test istifadəçiləri daxil ola bilər."))
                            .font(.pulse(size: 14, weight: .medium)).foregroundColor(Pulse.textSecondary)
                        TextField(NCopy.t("iOS client ID", "iOS client ID"), text: $g.clientId)
                            .textInputAutocapitalization(.never).autocorrectionDisabled()
                            .font(.pulse(size: 16))
                            .padding(12).background(RoundedRectangle(cornerRadius: 12).fill(Pulse.surfaceElevated))
                    }
                    if !g.status.isEmpty {
                        Text(verbatim: g.status).font(.pulse(size: 14, weight: .semibold)).foregroundColor(Pulse.warning)
                    }
                    Button {
                        if g.connected { Task { await g.refresh() } } else { g.connect() }
                    } label: {
                        Text(g.connected ? NCopy.t("Refresh", "Yenilə") : NCopy.t("Sign in with Google", "Google ilə daxil ol"))
                            .font(.pulse(size: 17, weight: .bold)).frame(maxWidth: .infinity, minHeight: 52)
                    }
                    .buttonStyle(.borderedProminent).tint(Pulse.positive)
                    if g.connected {
                        Button(NCopy.t("Disconnect", "Ayır")) { g.disconnect() }
                            .frame(maxWidth: .infinity, minHeight: 44)
                    }
                }
                .padding(20)
            }
            .background(Pulse.canvas.ignoresSafeArea())
            .navigationTitle(NCopy.t("Fitbit HRV", "Fitbit nəbz dəyişkənliyi"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(NCopy.t("Close", "Bağla")) { dismiss() } } }
        }
        .task { if g.connected { await g.refresh() } }
    }
}
