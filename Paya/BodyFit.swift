import SwiftUI
import Vision

/// Backlog Z1 A (Emin, 24 Dec): the muscle shapes on the own body picture were drawn once for Emin's
/// render (564 x 1008), so on another person they floated off the shoulders and arms.
/// Now Paya finds the joints in each person's picture (Apple Vision body pose, on the phone, nothing sent)
/// and moves every muscle shape and label between the joints it sits on.
/// With no joints found (e.g. loose clothes, arms hidden) the shapes stay where they were.
@MainActor @Observable
final class BodyFit {
    static let shared = BodyFit()

    /// Joint keys, image-left first: lS rS (shoulders), lE rE (elbows), lW rW (wrists), lH rH (hips), lK rK (knees), lA rA (ankles).
    typealias Joints = [String: CGPoint]

    /// Where the joints sit on Emin's render, the picture the shapes were drawn on.
    static let templateFront: Joints = [
        "lS": CGPoint(x: 172, y: 238), "rS": CGPoint(x: 392, y: 238),
        "lE": CGPoint(x: 160, y: 400), "rE": CGPoint(x: 404, y: 400),
        "lW": CGPoint(x: 140, y: 490), "rW": CGPoint(x: 424, y: 490),
        "lH": CGPoint(x: 236, y: 495), "rH": CGPoint(x: 328, y: 495),
        "lK": CGPoint(x: 236, y: 712), "rK": CGPoint(x: 332, y: 712),
        "lA": CGPoint(x: 228, y: 930), "rA": CGPoint(x: 336, y: 930),
    ]
    static let templateBack: Joints = [
        "lS": CGPoint(x: 176, y: 240), "rS": CGPoint(x: 390, y: 240),
        "lE": CGPoint(x: 166, y: 400), "rE": CGPoint(x: 400, y: 400),
        "lW": CGPoint(x: 138, y: 492), "rW": CGPoint(x: 428, y: 492),
        "lH": CGPoint(x: 243, y: 500), "rH": CGPoint(x: 321, y: 500),
        "lK": CGPoint(x: 237, y: 712), "rK": CGPoint(x: 331, y: 712),
        "lA": CGPoint(x: 229, y: 930), "rA": CGPoint(x: 335, y: 930),
    ]

    /// Bumped when joints change, so views that read it redraw.
    private(set) var version = 0
    private var cache: [String: Joints] = [:]
    private var running = false

    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static func key(front: Bool) -> String { "bodyfit_v2_\(pid)_\(front ? "front" : "back")" }

    func joints(front: Bool) -> Joints? {
        _ = version
        let k = Self.key(front: front)
        if let j = cache[k] { return j }
        guard let d = UserDefaults.standard.data(forKey: k),
              let raw = try? JSONDecoder().decode([String: [Double]].self, from: d) else { return nil }
        let j = raw.compactMapValues { $0.count == 2 ? CGPoint(x: $0[0], y: $0[1]) : nil }
        cache[k] = j
        return j
    }

    /// Finds joints for the active profile's pictures when they are missing (new picture, or one saved before this update).
    func ensure(force: Bool = false) async {
        guard !running, BodyPictureStore.hasOwn else { return }
        running = true
        defer { running = false }
        for front in [true, false] {
            let k = Self.key(front: front)
            if !force, UserDefaults.standard.data(forKey: k) != nil { continue }
            guard let cg = BodyPictureStore.image(front: front)?.cgImage else { continue }
            let found = await Task.detached(priority: .utility) { Self.detect(cg) }.value
            let raw = (found ?? [:]).mapValues { [Double($0.x), Double($0.y)] }
            if let d = try? JSONEncoder().encode(raw) { UserDefaults.standard.set(d, forKey: k) }
            cache[k] = nil
        }
        version += 1
    }

    /// Call after a new picture is saved or deleted.
    func pictureChanged() {
        for f in [true, false] { UserDefaults.standard.removeObject(forKey: Self.key(front: f)) }
        cache = [:]
        version += 1
        Task { await ensure(force: true) }
    }

    // MARK: Mapping

    /// Moves a shape (or a label point) drawn for Emin's render onto this person's joints.
    func transform(region: BodyRegion, center: CGPoint, front: Bool) -> CGAffineTransform {
        guard let j = joints(front: front), !j.isEmpty else { return .identity }
        let t = front ? Self.templateFront : Self.templateBack
        let side = center.x < BodyArt.ownSize.width / 2 ? "l" : "r"
        func mid(_ a: String, _ b: String, _ m: Joints) -> CGPoint? {
            guard let p = m[a], let q = m[b] else { return nil }
            return CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
        }
        let pair: (CGPoint?, CGPoint?, CGPoint?, CGPoint?)
        switch region {
        case .chest, .neck:
            pair = (t["lS"], t["rS"], j["lS"], j["rS"])
        case .frontDelts, .rearDelts, .biceps, .triceps:
            pair = (t[side + "S"], t[side + "E"], j[side + "S"], j[side + "E"])
        case .forearms:
            pair = (t[side + "E"], t[side + "W"], j[side + "E"], j[side + "W"])
        case .glutes:
            pair = (t["lH"], t["rH"], j["lH"], j["rH"])
        case .quads, .hamstrings:
            pair = (t[side + "H"], t[side + "K"], j[side + "H"], j[side + "K"])
        case .calves:
            pair = (t[side + "K"], t[side + "A"], j[side + "K"], j[side + "A"])
        default:   // abs, obliques, back, lower back: along the torso
            pair = (mid("lS", "rS", t), mid("lH", "rH", t), mid("lS", "rS", j), mid("lH", "rH", j))
        }
        guard let p1 = pair.0, let p2 = pair.1, let q1 = pair.2, let q2 = pair.3 else { return .identity }
        return Self.similarity(p1, p2, q1, q2) ?? .identity
    }

    func map(_ p: CGPoint, region: BodyRegion, front: Bool) -> CGPoint {
        p.applying(transform(region: region, center: p, front: front))
    }

    /// Rotate + scale + move so p1→q1 and p2→q2. nil when the result is implausible (bad detection).
    nonisolated static func similarity(_ p1: CGPoint, _ p2: CGPoint, _ q1: CGPoint, _ q2: CGPoint) -> CGAffineTransform? {
        let vx = p2.x - p1.x, vy = p2.y - p1.y, wx = q2.x - q1.x, wy = q2.y - q1.y
        let lv = hypot(vx, vy), lw = hypot(wx, wy)
        guard lv > 1, lw > 1 else { return nil }
        let s = lw / lv
        var a = atan2(wy, wx) - atan2(vy, vx)
        while a > .pi { a -= 2 * .pi }
        while a < -.pi { a += 2 * .pi }
        guard (0.45...1.8).contains(s), abs(a) < 0.7 else { return nil }
        return CGAffineTransform(translationX: -p1.x, y: -p1.y)
            .concatenating(CGAffineTransform(rotationAngle: a))
            .concatenating(CGAffineTransform(scaleX: s, y: s))
            .concatenating(CGAffineTransform(translationX: q1.x, y: q1.y))
    }

    // MARK: Vision

    /// Joints in the 564 x 1008 picture space (y down), image-left first. nil when no person is found.
    nonisolated static func detect(_ cg: CGImage) -> Joints? {
        let req = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        guard (try? handler.perform([req])) != nil,
              let obs = req.results?.first,
              let pts = try? obs.recognizedPoints(.all) else { return nil }
        let W = BodyArt.ownSizeW, H = BodyArt.ownSizeH
        func pt(_ n: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
            guard let p = pts[n], p.confidence > 0.3 else { return nil }
            return CGPoint(x: p.location.x * W, y: (1 - p.location.y) * H)
        }
        var out: Joints = [:]
        let pairs: [(String, VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
            ("S", .leftShoulder, .rightShoulder), ("E", .leftElbow, .rightElbow), ("W", .leftWrist, .rightWrist),
            ("H", .leftHip, .rightHip), ("K", .leftKnee, .rightKnee), ("A", .leftAnkle, .rightAnkle),
        ]
        for (k, a, b) in pairs {
            guard let p = pt(a), let q = pt(b) else { continue }
            let (l, r) = p.x <= q.x ? (p, q) : (q, p)   // image-left first, whichever way the person faces
            out["l" + k] = l; out["r" + k] = r
        }
        if !out.isEmpty, let mask = AlphaMask(cg) { measureWidths(&out, mask) }
        return out.isEmpty ? nil : out
    }

    // MARK: Widths (Dec 25: muscles fit thin and heavy bodies alike)

    /// Stores how wide each limb and the torso really are in this picture (from the cut-out's
    /// transparent background), as "w…" keys with the width in x. Used to make shapes as wide as the arm,
    /// leg or torso under them, so they never stick out on a slim arm or fall short on a heavy one.
    nonisolated private static func measureWidths(_ j: inout Joints, _ m: AlphaMask) {
        let limbs: [(String, String, String)] = [("wUA", "S", "E"), ("wFA", "E", "W"), ("wTH", "H", "K"), ("wCA", "K", "A")]
        for side in ["l", "r"] {
            for (key, a, b) in limbs {
                guard let p = j[side + a], let q = j[side + b] else { continue }
                let len = hypot(q.x - p.x, q.y - p.y)
                guard len > 10 else { continue }
                let mid = CGPoint(x: (p.x + q.x) / 2, y: (p.y + q.y) / 2)
                let n = CGPoint(x: -(q.y - p.y) / len, y: (q.x - p.x) / len)
                let w = m.run(from: mid, dir: n, limit: len)
                if w > len * 0.12, w < len * 0.9 { j[side + key] = CGPoint(x: w, y: 0) }
            }
        }
        if let ls = j["lS"], let rs = j["rS"], let lh = j["lH"], let rh = j["rH"] {
            let shoulders = rs.x - ls.x
            for (key, f) in [("wCH", 0.25), ("wWA", 0.75)] {
                let y = ls.y + (lh.y - ls.y) * f
                let cx = (ls.x + rs.x) / 2 + ((lh.x + rh.x) / 2 - (ls.x + rs.x) / 2) * f
                let w = m.run(from: CGPoint(x: cx, y: y), dir: CGPoint(x: 1, y: 0), limit: shoulders * 1.6)
                // Arms resting on the sides can merge with the torso: never wider than 1.15 x the shoulders.
                if w > shoulders * 0.5 { j[key] = CGPoint(x: min(w, shoulders * 1.15), y: 0) }
            }
        }
    }

    /// Width a shape should have across its limb, or nil when the picture gave no width.
    func limbWidth(region: BodyRegion, side: String, front: Bool) -> CGFloat? {
        guard let j = joints(front: front) else { return nil }
        let key: String
        switch region {
        case .frontDelts, .rearDelts, .biceps, .triceps: key = "wUA"
        case .forearms: key = "wFA"
        case .quads, .hamstrings: key = "wTH"
        case .calves: key = "wCA"
        default: return nil
        }
        return j[side + key]?.x
    }

    /// Torso width near the chest (top) or waist, and the torso's centre line x at that height.
    func torso(front: Bool, chest: Bool) -> (width: CGFloat, centerX: CGFloat)? {
        guard let j = joints(front: front), let w = j[chest ? "wCH" : "wWA"]?.x,
              let ls = j["lS"], let rs = j["rS"] else { return nil }
        return (w, (ls.x + rs.x) / 2)
    }

    /// Scales `path` across the line p→q (around its own centre) so its width there becomes `target`.
    nonisolated static func widthFit(_ path: Path, axisFrom p: CGPoint, to q: CGPoint, target: CGFloat) -> CGAffineTransform {
        let a = atan2(q.y - p.y, q.x - p.x)
        let b = path.cgPath.boundingBoxOfPath
        let c = CGPoint(x: b.midX, y: b.midY)
        let toAxis = CGAffineTransform(translationX: -c.x, y: -c.y).concatenating(CGAffineTransform(rotationAngle: -a))
        let across = path.applying(toAxis).cgPath.boundingBoxOfPath.height
        guard across > 1 else { return .identity }
        let k = min(1.7, max(0.55, target / across))
        return toAxis
            .concatenating(CGAffineTransform(scaleX: 1, y: k))
            .concatenating(CGAffineTransform(rotationAngle: a))
            .concatenating(CGAffineTransform(translationX: c.x, y: c.y))
    }

    /// Joint pair a region's shape runs along (person's joints), for `widthFit`.
    func axis(region: BodyRegion, side: String, front: Bool) -> (CGPoint, CGPoint)? {
        guard let j = joints(front: front) else { return nil }
        let pair: (String, String)
        switch region {
        case .frontDelts, .rearDelts, .biceps, .triceps: pair = (side + "S", side + "E")
        case .forearms: pair = (side + "E", side + "W")
        case .quads, .hamstrings: pair = (side + "H", side + "K")
        case .calves: pair = (side + "K", side + "A")
        default: return nil
        }
        guard let p = j[pair.0], let q = j[pair.1] else { return nil }
        return (p, q)
    }
}

/// The cut-out picture's alpha, 1 byte a pixel, for measuring how wide the body is.
nonisolated struct AlphaMask {
    let w: Int, h: Int
    private let px: [UInt8]

    init?(_ cg: CGImage) {
        let W = Int(BodyArt.ownSizeW), H = Int(BodyArt.ownSizeH)
        var buf = [UInt8](repeating: 0, count: W * H)
        let ok: Bool = buf.withUnsafeMutableBytes { raw in
            guard let ctx = CGContext(data: raw.baseAddress, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W,
                                      space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.alphaOnly.rawValue) else { return false }
            ctx.draw(cg, in: CGRect(x: 0, y: 0, width: W, height: H))
            return true
        }
        guard ok else { return nil }
        // A picture with no transparency (background kept) can't be measured.
        let opaque = buf.reduce(0) { $0 + ($1 > 127 ? 1 : 0) }
        guard opaque < W * H * 9 / 10 else { return nil }
        w = W; h = H; px = buf
    }

    /// y down, like the joints (a bitmap context keeps its top row first in memory).
    func solid(_ x: CGFloat, _ y: CGFloat) -> Bool {
        let xi = Int(x.rounded()), yi = Int(y.rounded())
        guard xi >= 0, yi >= 0, xi < w, yi < h else { return false }
        return px[yi * w + xi] > 127
    }

    /// Length of the solid run through `from` along ±dir (pixels), up to `limit` each way.
    func run(from p: CGPoint, dir d: CGPoint, limit: CGFloat) -> CGFloat {
        guard solid(p.x, p.y) else { return 0 }
        func reach(_ s: CGFloat) -> CGFloat {
            var t: CGFloat = 0
            while t < limit, solid(p.x + d.x * (t + 1) * s, p.y + d.y * (t + 1) * s) { t += 1 }
            return t
        }
        return reach(1) + reach(-1) + 1
    }
}
