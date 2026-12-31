import SwiftUI
import SwiftData
import CoreImage.CIFilterBuiltins

// MARK: - Backlog wave 3: shared pieces
//
// Emin's wave 3 picks (Dec 23): 1B partner side by side, 2B shared timer on two phones,
// 3B training age timeline, 4A fatigue body map with week buttons, 5A common mistakes list,
// 6A share a plan by link and QR, 7A month calendar with split icons.
// Strings live in BacklogWave1.xcstrings (az / en / tr / ru), looked up with BW.t.

enum W3 {
    static func t(_ key: String) -> String { BW.t(key) }
    static func f(_ key: String, _ args: CVarArg...) -> String { String(format: BW.t(key), arguments: args) }

    /// The in-app language code ("az", "en", "tr", "ru"), for data tables that carry their own text.
    static var lang: String {
        let l = UserDefaults.standard.string(forKey: "paya_language") ?? "system"
        let code = l == "system" ? (Locale.preferredLanguages.first ?? "en") : l
        if code.hasPrefix("az") { return "az" }   // Dec 25: only Azerbaijani and English
        return "en"
    }
}

// MARK: - Split kind (calendar icons)

/// What a day was or will be: push, pull, legs, full body, cardio or rest. Replaces the
/// A / B / C letters on the new month calendar (no jargon).
enum SplitKind: String, CaseIterable, Identifiable {
    case push, pull, legs, full, cardio, rest
    var id: String { rawValue }

    var icon: String {
        switch self {
        case .push: return "arrow.up.forward"
        case .pull: return "arrow.down.backward"
        case .legs: return "figure.step.training"
        case .full: return "figure.strengthtraining.traditional"
        case .cardio: return "heart.fill"
        case .rest: return "moon.zzz.fill"
        }
    }

    var color: Color {
        switch self {
        case .push: return Color(hex: "FF7A45")
        case .pull: return Color(hex: "60A5FA")
        case .legs: return Color(hex: "A594F9")
        case .full: return Color(hex: "4ADE80")
        case .cardio: return Color(hex: "2DD4BF")
        case .rest: return Color(hex: "6B7280")
        }
    }

    var title: String {
        switch self {
        case .push: return W3.t("Push")
        case .pull: return W3.t("Pull")
        case .legs: return W3.t("Legs")
        case .full: return W3.t("Full body")
        case .cardio: return W3.t("Cardio")
        case .rest: return W3.t("Rest")
        }
    }

    private static let pushWords = ["chest", "shoulder", "delt", "tricep", "push", "pec"]
    private static let pullWords = ["back", "lat", "bicep", "rear", "pull", "row", "trap"]
    private static let legWords = ["quad", "hamstring", "glute", "calf", "calves", "leg", "squat"]

    /// Classifies by muscle group names (English, as stored).
    static func from(muscles: [String]) -> SplitKind? {
        var push = 0, pull = 0, legs = 0
        for m in muscles.map({ $0.lowercased() }) where !m.isEmpty {
            if pullWords.contains(where: { m.contains($0) }) { pull += 1 }      // first, so "rear delts" counts as pull
            else if pushWords.contains(where: { m.contains($0) }) { push += 1 }
            else if legWords.contains(where: { m.contains($0) }) { legs += 1 }
        }
        let total = push + pull + legs
        guard total > 0 else { return nil }
        let top = max(push, pull, legs)
        // One side clearly leads (70%+): that side. Otherwise it's a full-body day.
        guard Double(top) / Double(total) >= 0.7 else { return .full }
        if top == push { return .push }
        if top == pull { return .pull }
        return .legs
    }

    /// Classifies a planned day from its focus text, e.g. "Push · Pull · Legs + Arms".
    static func from(focus: String) -> SplitKind? {
        let f = focus.lowercased()
        let hits = [pushWords.contains(where: { f.contains($0) }), pullWords.contains(where: { f.contains($0) }), legWords.contains(where: { f.contains($0) })]
        switch hits.filter({ $0 }).count {
        case 0: return f.contains("cardio") || f.contains("run") ? .cardio : nil
        case 1: return hits[0] ? .push : hits[1] ? .pull : .legs
        default: return .full
        }
    }

    static func from(session s: TrainingSession) -> SplitKind {
        guard GymWeek.isGym(s) else { return .cardio }
        if let k = from(muscles: s.exercises.map(\.muscleGroup)) { return k }
        if let k = from(muscles: s.exercises.map(\.exerciseName)) { return k }
        return .full
    }
}

// MARK: - Payload (link + QR)

/// Compact JSON → zlib → base64url, so a workout or a plan fits in one QR code.
enum W3Payload {
    static func encode<T: Encodable>(_ value: T) -> String? {
        guard let json = try? JSONEncoder().encode(value),
              let z = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        return z.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    /// QA Dec 31 (security): a crafted paya://plan or paya://partner link could hold a huge text or a
    /// "zip bomb" that unpacks to hundreds of MB and crash or freeze the app. Real links are a few KB.
    static let maxLinkBytes = 64 * 1024        // packed text in the link
    static let maxUnpackedBytes = 1024 * 1024  // JSON after unpacking

    static func decode<T: Decodable>(_ type: T.Type, from s: String) -> T? {
        guard !s.isEmpty, s.utf8.count <= maxLinkBytes else { return nil }   // QA Dec 31
        var b = s.replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b.count % 4 != 0 { b += "=" }
        guard let z = Data(base64Encoded: b),
              let json = try? (z as NSData).decompressed(using: .zlib) as Data,
              json.count <= maxUnpackedBytes else { return nil }   // QA Dec 31: reject bigger
        return try? JSONDecoder().decode(type, from: json)
    }

    static func url(host: String, payload: String) -> URL? {
        var c = URLComponents()
        c.scheme = "paya"
        c.host = host
        c.path = "/import"
        c.queryItems = [URLQueryItem(name: "d", value: payload)]
        return c.url
    }
}

enum W3QR {
    static func image(_ s: String) -> UIImage? {
        let f = CIFilter.qrCodeGenerator()
        f.message = Data(s.utf8)
        f.correctionLevel = "L"
        guard let out = f.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        return UIImage(cgImage: cg)
    }
}

struct W3QRCard: View {
    let url: URL
    let caption: String

    var body: some View {
        VStack(spacing: 12) {
            if let img = W3QR.image(url.absoluteString) {
                Image(uiImage: img)
                    .interpolation(.none)
                    .resizable()
                    .scaledToFit()
                    .frame(maxWidth: 240)
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16).fill(Color.white))
                    .accessibilityLabel(Text(W3.t("QR code")))
            } else {
                // Too much for one QR code (very long plans): the link below still carries everything.
                Text(verbatim: DeepL10n.t("Too long for a QR code. Send the link.",
                                          az: "QR kod üçün çox uzundur. Linki göndər.",
                                          tr: "QR kod için çok uzun. Bağlantıyı gönder.",
                                          ru: "Слишком длинно для QR-кода. Отправь ссылку."))
                    .font(.pulse(size: 14, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .multilineTextAlignment(.center)
            }
            Text(verbatim: caption)
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
                .multilineTextAlignment(.center)
            ShareLink(item: url) {
                Label(W3.t("Share link"), systemImage: "square.and.arrow.up")
                    .font(.pulse(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity, minHeight: 48)
            }
            .buttonStyle(.borderedProminent)
            .tint(Pulse.energy)
        }
    }
}

// MARK: - Incoming links (paya://partner/import, paya://plan/import)

enum Wave3Inbox {
    enum Kind: String { case partner, plan }
    private static let key = "wave3_pending_link"

    /// Called first thing from PayaApp.onOpenURL. Returns true when the link was ours.
    static func receive(_ url: URL) -> Bool {
        guard url.scheme == "paya", let host = url.host, let kind = Kind(rawValue: host),
              let d = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first(where: { $0.name == "d" })?.value,
              !d.isEmpty else { return false }
        // QA Dec 31: our link, but too big to be real: swallow it (never store megabytes in settings).
        guard d.utf8.count <= W3Payload.maxLinkBytes else { return true }
        UserDefaults.standard.set("\(kind.rawValue)|\(d)", forKey: key)
        NotificationCenter.default.post(name: .payaWave3LinkReceived, object: nil)
        return true
    }

    static func take() -> (kind: Kind, payload: String)? {
        guard let s = UserDefaults.standard.string(forKey: key), let bar = s.firstIndex(of: "|"),
              let kind = Kind(rawValue: String(s[..<bar])) else { return nil }
        return (kind, String(s[s.index(after: bar)...]))
    }

    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

extension Notification.Name {
    static let payaWave3LinkReceived = Notification.Name("payaWave3LinkReceived")
}

/// Root modifier: shows the import sheet for a partner's workout or a friend's plan.
/// Wiring: PayaApp root view gets `.wave3LinkHandler()` (one line).
struct Wave3LinkHandler: ViewModifier {
    @State private var pending: Pending?

    struct Pending: Identifiable {
        let id = UUID()
        let kind: Wave3Inbox.Kind
        let payload: String
    }

    func body(content: Content) -> some View {
        content
            .onAppear { load() }
            .onReceive(NotificationCenter.default.publisher(for: .payaWave3LinkReceived)) { _ in load() }
            .sheet(item: $pending, onDismiss: { Wave3Inbox.clear() }) { p in
                switch p.kind {
                case .partner: PartnerImportSheet(payload: p.payload)
                case .plan: PlanImportSheet(payload: p.payload)
                }
            }
    }

    private func load() {
        guard let t = Wave3Inbox.take() else { return }
        pending = Pending(kind: t.kind, payload: t.payload)
    }
}

extension View {
    func wave3LinkHandler() -> some View { modifier(Wave3LinkHandler()) }
}
