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

    /// Where the joints sit on Emin's render, the picture the shapes were drawn on
    /// (re-measured Dec 25 on the render's cut-out; the v3 fit's template widths were measured with these).
    static let templateFront: Joints = BodyFitMath.templateJointsFront
    static let templateBack: Joints = BodyFitMath.templateJointsBack

    /// Bumped when joints change, so views that read it redraw.
    private(set) var version = 0
    // Read-through caches; `version` is what views observe.
    @ObservationIgnored private var cache: [String: Joints] = [:]
    @ObservationIgnored private var profCache: [String: BodyFitMath.Profiles] = [:]
    private var running = false

    private static var pid: String { ActiveProfile.id?.uuidString ?? "none" }
    private static func key(front: Bool) -> String { "bodyfit_v3_\(pid)_\(front ? "front" : "back")" }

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

    /// Dec 25 v3: how wide each limb and the torso are along their length in this picture ("l.FA", "T" …).
    func profiles(front: Bool) -> BodyFitMath.Profiles? {
        _ = version
        let k = Self.key(front: front)
        if let p = profCache[k] { return p }
        guard let d = UserDefaults.standard.data(forKey: k),
              let raw = try? JSONDecoder().decode([String: [Double]].self, from: d) else { return nil }
        var out: BodyFitMath.Profiles = [:]
        for (key, v) in raw where key.hasPrefix("p.") && v.count == 26 {
            out[String(key.dropFirst(2))] = stride(from: 0, to: 26, by: 2).map { (lat: CGFloat(v[$0]), med: CGFloat(v[$0 + 1])) }
        }
        profCache[k] = out
        return out
    }

    /// Changes whenever this side's fit changes (new picture, new profile, detection finished).
    func fitTag(front: Bool) -> String? {
        guard joints(front: front) != nil else { return nil }
        return "\(Self.key(front: front))#\(version)"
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
            let raw = await Task.detached(priority: .utility) { Self.detect(cg, front: front) }.value ?? [:]
            if let d = try? JSONEncoder().encode(raw) { UserDefaults.standard.set(d, forKey: k) }
            cache[k] = nil
            profCache[k] = nil
        }
        version += 1
    }

    /// Call after a new picture is saved or deleted.
    func pictureChanged() {
        for f in [true, false] { UserDefaults.standard.removeObject(forKey: Self.key(front: f)) }
        cache = [:]
        profCache = [:]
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

    /// A label point (or any point drawn on Emin's render) moved onto this person, the same way as the shapes.
    func map(_ p: CGPoint, region: BodyRegion, front: Bool) -> CGPoint {
        warp(p, region: region, side: p.x < BodyArt.ownSize.width / 2 ? "l" : "r", front: front)
    }

    /// Which frame a region's shapes follow: a limb ("UA" upper arm, "FA" forearm, "TH" thigh, "CA" calf)
    /// or the torso ("T"). The neck has no traced shape and keeps the shoulder-line move.
    static func frameKey(_ r: BodyRegion) -> String? {
        switch r {
        case .frontDelts, .rearDelts, .biceps, .triceps: return "UA"
        case .forearms: return "FA"
        case .quads, .hamstrings: return "TH"
        case .calves: return "CA"
        case .neck: return nil
        default: return "T"   // chest, abs, back, lower back, glutes
        }
    }

    /// Dec 25 v3: one point of a shape drawn on Emin's render → the same spot on this person's limb or torso
    /// (same distance down the limb, same fraction across it, measured on both pictures).
    func warp(_ p: CGPoint, region: BodyRegion, side: String, front: Bool) -> CGPoint {
        guard let j = joints(front: front), !j.isEmpty else { return p }
        guard let key = Self.frameKey(region) else { return p.applying(transform(region: region, center: p, front: front)) }
        let t = front ? Self.templateFront : Self.templateBack
        // A detection that turns the limb implausibly (bad joints) leaves the shape where it was drawn.
        guard let ft = BodyFitMath.frame(t, key, side), let fp = BodyFitMath.frame(j, key, side),
              Self.similarity(ft.0, ft.1, fp.0, fp.1) != nil else { return p }
        return BodyFitMath.warp(p, key: key, side: side, tj: t,
                                tprof: front ? BodyFitMath.templateProfFront : BodyFitMath.templateProfBack,
                                pj: j, pprof: profiles(front: front) ?? [:])
    }

    /// How much the limb (or torso) is turned on this person vs Emin's render, in degrees (for fibre lines).
    func rotation(region: BodyRegion, side: String, front: Bool) -> Double {
        guard let key = Self.frameKey(region), let j = joints(front: front),
              let ft = BodyFitMath.frame(front ? Self.templateFront : Self.templateBack, key, side),
              let fp = BodyFitMath.frame(j, key, side) else { return 0 }
        var d = atan2(fp.1.y - fp.0.y, fp.1.x - fp.0.x) - atan2(ft.1.y - ft.0.y, ft.1.x - ft.0.x)
        while d > .pi { d -= 2 * .pi }
        while d < -.pi { d += 2 * .pi }
        guard abs(d) < 0.7 else { return 0 }
        return Double(d) * 180 / .pi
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

    /// Joints (2 numbers each) and, Dec 25 v3, limb / torso width profiles ("p.l.FA" …, 26 numbers each)
    /// in the 564 x 1008 picture space (y down), image-left first. nil when no person is found.
    /// Joints Vision misses or places off the body are filled from the cut-out's outline, so a pose with
    /// arms on the sides, loose hair or a heavier build still gets every joint.
    nonisolated static func detect(_ cg: CGImage, front: Bool) -> [String: [Double]]? {
        let req = VNDetectHumanBodyPoseRequest()
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        var out: Joints = [:]
        if (try? handler.perform([req])) != nil, let obs = req.results?.first,
           let pts = try? obs.recognizedPoints(.all) {
            let W = BodyArt.ownSizeW, H = BodyArt.ownSizeH
            func pt(_ n: VNHumanBodyPoseObservation.JointName) -> CGPoint? {
                guard let p = pts[n], p.confidence > 0.3 else { return nil }
                return CGPoint(x: p.location.x * W, y: (1 - p.location.y) * H)
            }
            let pairs: [(String, VNHumanBodyPoseObservation.JointName, VNHumanBodyPoseObservation.JointName)] = [
                ("S", .leftShoulder, .rightShoulder), ("E", .leftElbow, .rightElbow), ("W", .leftWrist, .rightWrist),
                ("H", .leftHip, .rightHip), ("K", .leftKnee, .rightKnee), ("A", .leftAnkle, .rightAnkle),
            ]
            // Facing the camera (front picture) the person's left side is on the image right.
            var leftOnRight = front
            for (_, a, b) in [pairs[0], pairs[3]] {
                if let p = pt(a), let q = pt(b) { leftOnRight = p.x > q.x; break }
            }
            for (k, a, b) in pairs {
                let p = pt(a), q = pt(b)
                if let p, let q {
                    let (l, r) = p.x <= q.x ? (p, q) : (q, p)   // image-left first, whichever way the person faces
                    out["l" + k] = l; out["r" + k] = r
                } else if let p {
                    out[(leftOnRight ? "r" : "l") + k] = p   // only one side found: the other is filled below
                } else if let q {
                    out[(leftOnRight ? "l" : "r") + k] = q
                }
            }
        }
        let mask = AlphaMask(cg)
        guard let j = BodyFitMath.complete(out, mask) else {
            return out.isEmpty ? nil : out.mapValues { [Double($0.x), Double($0.y)] }
        }
        var raw = j.mapValues { [Double($0.x), Double($0.y)] }
        if let mask {
            let prof = BodyFitMath.measure(j, mask, tj: front ? BodyFitMath.templateJointsFront : BodyFitMath.templateJointsBack,
                                           tprof: front ? BodyFitMath.templateProfFront : BodyFitMath.templateProfBack)
            for (k, v) in prof where v.count == 13 {
                raw["p." + k] = v.flatMap { [Double($0.lat), Double($0.med)] }
            }
        }
        return raw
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
