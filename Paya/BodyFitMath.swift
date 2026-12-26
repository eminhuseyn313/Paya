import CoreGraphics

/// Backlog Z1 · body fit v3 (Dec 25). Emin: "do not fix for only me but for everybody, my wife's picture
/// should be fitting as well or any fat person".
///
/// v2 moved each muscle as one rigid piece between two joints and stretched it to one measured width,
/// so a forearm drawn for Emin's straight arm floated beside a bent or heavier arm, and arms resting on
/// the torso made the torso look twice as wide. v3 measures each limb and the torso along its whole length
/// in the person's cut-out (13 cross-sections, outer and inner edge separately), on Emin's render too,
/// and maps every point of every shape from "x% across Emin's forearm at 40% down" to the same spot
/// on this person's forearm. Arms touching the torso are cut at the arm, a limb with no measurable width
/// borrows the other side's (or the build's), and joints Vision missed are filled from the outline.
/// Mirrors /home/user/bodyfit-sim/fit.py (the simulation it was tuned on). Pure maths, no UI.
nonisolated enum BodyFitMath {
    typealias Joints = [String: CGPoint]
    /// 13 cross-sections at u = -0.1, 0.0 … 1.1 along a limb (joint a → joint b) or the torso
    /// (shoulder centre → hip centre): how far the outline is on the outer (lat) and inner (med) side.
    /// For the torso "lat" is the image-left side and "med" the image-right side.
    typealias Profile = [(lat: CGFloat, med: CGFloat)]
    typealias Profiles = [String: Profile]

    static let samples: [CGFloat] = (0..<13).map { -0.1 + 0.1 * CGFloat($0) }

    nonisolated struct Limb { let key: String; let a: String; let b: String; let mn: CGFloat; let mx: CGFloat; let leg: Bool }
    static let limbs: [Limb] = [
        Limb(key: "UA", a: "S", b: "E", mn: 0.12, mx: 0.62, leg: false),
        Limb(key: "FA", a: "E", b: "W", mn: 0.10, mx: 0.65, leg: false),
        Limb(key: "TH", a: "H", b: "K", mn: 0.18, mx: 0.85, leg: true),
        Limb(key: "CA", a: "K", b: "A", mn: 0.12, mx: 0.62, leg: true),
    ]

    // Typical proportions of a body's height (head top to soles), measured on the template render.
    static let fSH: CGFloat = 0.194
    static let fEL: CGFloat = 0.375
    static let fWR: CGFloat = 0.495
    static let fHIP: CGFloat = 0.480
    static let fKN: CGFloat = 0.722
    static let fAN: CGFloat = 0.943
    static let fDELT: CGFloat = 0.25
    static let rUA: CGFloat = 0.180   // segment length / height
    static let rFA: CGFloat = 0.120
    static let rTH: CGFloat = 0.242
    static let rCA: CGFloat = 0.221
    static let rARMW: CGFloat = 0.050
    static let rWRW: CGFloat = 0.029

    // MARK: Template (Emin's render, where the shapes were drawn), measured with the same code.

    static let templateJointsFront: [String: CGPoint] = [
        "lS": CGPoint(x: 172, y: 238), "rS": CGPoint(x: 392, y: 238), "lE": CGPoint(x: 155, y: 400), "rE": CGPoint(x: 408, y: 400), "lW": CGPoint(x: 140, y: 508), "rW": CGPoint(x: 423, y: 508), "lH": CGPoint(x: 236, y: 495), "rH": CGPoint(x: 328, y: 495), "lK": CGPoint(x: 219, y: 712), "rK": CGPoint(x: 345, y: 712), "lA": CGPoint(x: 205, y: 910), "rA": CGPoint(x: 360, y: 910),
    ]
    private static let rawProfFront: [String: [CGFloat]] = [
        "l.UA": [1.0, 45.0, 3.0, 43.0, 8.2, 37.8, 12.8, 33.2, 13.8, 32.2, 13.5, 32.5, 14.5, 31.5, 16.0, 30.0, 16.5, 29.2, 17.5, 27.2, 20.0, 24.0, 22.2, 22.2, 23.0, 22.0],
        "l.FA": [22.0, 22.8, 22.2, 22.5, 22.8, 22.5, 23.2, 22.5, 23.2, 22.2, 22.2, 21.0, 20.8, 18.8, 19.2, 16.5, 17.8, 14.8, 16.2, 13.2, 14.8, 12.2, 13.2, 13.5, 12.2, 16.5],
        "l.TH": [41.2, 44.9, 44.0, 46.1, 46.8, 47.8, 48.5, 49.6, 48.5, 51.3, 48.2, 51.5, 49.2, 49.2, 48.5, 46.2, 42.0, 42.2, 33.2, 36.2, 28.5, 31.0, 27.8, 27.0, 28.5, 24.0],
        "l.CA": [27.0, 30.8, 27.5, 27.0, 29.2, 24.0, 31.5, 24.8, 32.0, 26.2, 30.0, 24.8, 26.8, 20.8, 23.0, 17.2, 19.2, 15.0, 16.5, 14.5, 16.5, 16.0, 21.5, 17.5, 28.2, 18.5],
        "r.UA": [1.0, 46.0, 3.0, 44.0, 8.0, 39.0, 12.2, 34.8, 13.5, 33.5, 13.8, 33.2, 14.8, 32.2, 16.2, 30.8, 17.5, 28.8, 18.8, 26.0, 21.0, 23.2, 23.5, 21.5, 24.8, 21.0],
        "r.FA": [22.2, 21.0, 23.0, 21.0, 23.8, 21.0, 24.0, 21.0, 23.8, 20.5, 23.0, 19.2, 21.8, 17.5, 20.0, 15.5, 18.0, 13.8, 16.2, 12.5, 15.0, 12.0, 13.8, 13.2, 12.5, 15.8],
        "r.TH": [40.2, 44.9, 43.2, 46.1, 46.2, 47.8, 48.0, 49.6, 48.2, 51.3, 48.2, 51.5, 49.2, 49.2, 48.5, 46.0, 42.0, 41.5, 33.2, 35.5, 28.5, 30.8, 27.8, 27.0, 28.5, 24.0],
        "r.CA": [27.8, 30.8, 27.8, 27.2, 29.2, 24.5, 31.5, 25.0, 32.0, 26.2, 30.0, 25.0, 26.8, 21.5, 23.2, 18.2, 19.5, 16.0, 16.2, 15.2, 16.0, 16.5, 20.8, 18.0, 27.2, 18.8],
        "T": [61.8, 62.2, 67.9, 67.3, 76.3, 74.9, 82.5, 81.1, 86.7, 85.5, 87.1, 86.3, 81.8, 81.5, 78.0, 77.8, 78.8, 78.2, 80.2, 80.0, 84.0, 84.0, 90.0, 90.0, 94.0, 94.0],
    ]
    static let templateJointsBack: [String: CGPoint] = [
        "lS": CGPoint(x: 176, y: 240), "rS": CGPoint(x: 390, y: 240), "lE": CGPoint(x: 158, y: 400), "rE": CGPoint(x: 405, y: 400), "lW": CGPoint(x: 145, y: 508), "rW": CGPoint(x: 420, y: 508), "lH": CGPoint(x: 236, y: 500), "rH": CGPoint(x: 328, y: 500), "lK": CGPoint(x: 223, y: 712), "rK": CGPoint(x: 341, y: 712), "lA": CGPoint(x: 212, y: 910), "rA": CGPoint(x: 352, y: 910),
    ]
    private static let rawProfBack: [String: [CGFloat]] = [
        "l.UA": [5.0, 43.0, 7.0, 41.0, 12.0, 36.0, 16.0, 32.0, 16.8, 31.2, 16.5, 31.5, 17.2, 30.8, 18.5, 29.5, 19.0, 28.5, 19.8, 26.8, 21.8, 24.2, 23.5, 22.5, 24.0, 22.0],
        "l.FA": [22.5, 22.8, 23.5, 22.2, 24.0, 21.8, 24.0, 21.2, 23.8, 20.8, 23.0, 20.2, 21.8, 19.2, 20.0, 17.2, 18.2, 15.2, 16.5, 13.8, 14.8, 12.5, 13.8, 12.8, 13.2, 14.2],
        "l.TH": [40.5, 45.1, 44.5, 46.1, 48.5, 47.4, 50.0, 48.7, 49.8, 50.0, 49.8, 50.1, 50.2, 48.3, 50.8, 46.0, 46.2, 42.0, 36.0, 36.5, 29.8, 33.0, 29.0, 29.5, 29.0, 25.5],
        "l.CA": [29.0, 32.2, 29.0, 29.2, 30.0, 25.0, 32.5, 22.8, 34.5, 23.0, 34.2, 23.5, 31.8, 22.2, 28.0, 19.5, 24.0, 16.8, 20.0, 14.5, 17.0, 14.2, 20.8, 15.8, 30.2, 16.2],
        "r.UA": [4.0, 42.0, 6.0, 40.0, 10.8, 35.2, 14.5, 31.5, 15.5, 30.5, 15.8, 30.2, 16.8, 29.2, 17.8, 28.2, 18.0, 27.5, 18.8, 26.0, 21.0, 24.0, 23.5, 22.5, 24.8, 22.0],
        "r.FA": [23.2, 22.8, 23.8, 22.5, 24.0, 22.2, 24.0, 21.8, 23.8, 21.5, 23.0, 21.0, 21.8, 19.5, 20.0, 17.2, 18.0, 15.2, 16.2, 14.0, 14.8, 13.2, 13.2, 14.0, 12.2, 16.0],
        "r.TH": [40.5, 45.1, 44.5, 46.1, 48.2, 47.4, 49.5, 48.7, 49.2, 50.0, 49.2, 50.1, 49.8, 48.3, 50.2, 45.8, 46.0, 41.5, 36.0, 36.2, 29.8, 33.0, 29.0, 29.5, 29.0, 25.5],
        "r.CA": [29.0, 33.0, 29.0, 29.5, 29.8, 25.0, 32.0, 22.8, 34.0, 23.0, 33.8, 23.5, 31.2, 22.2, 27.5, 19.5, 23.8, 17.0, 20.0, 15.0, 17.0, 14.5, 20.8, 15.5, 30.2, 15.5],
        "T": [77.8, 64.8, 92.0, 68.8, 86.7, 75.6, 80.8, 81.4, 84.9, 85.4, 85.8, 85.7, 81.3, 80.8, 78.0, 77.8, 79.0, 79.0, 80.8, 80.8, 84.5, 84.5, 91.2, 91.2, 96.5, 96.5],
    ]

    static let templateProfFront: Profiles = rawProfFront.mapValues { BodyFitMath.pairs($0) }
    static let templateProfBack: Profiles = rawProfBack.mapValues { BodyFitMath.pairs($0) }

    private static func pairs(_ v: [CGFloat]) -> Profile {
        stride(from: 0, to: v.count - 1, by: 2).map { (lat: v[$0], med: v[$0 + 1]) }
    }

    // MARK: Small helpers

    static func mid(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
    static func sub(_ a: CGPoint, _ b: CGPoint) -> CGPoint { CGPoint(x: a.x - b.x, y: a.y - b.y) }
    static func dist(_ a: CGPoint, _ b: CGPoint) -> CGFloat { hypot(a.x - b.x, a.y - b.y) }
    static func unit(_ v: CGPoint) -> (CGPoint, CGFloat) {
        let l = hypot(v.x, v.y)
        return l > 0 ? (CGPoint(x: v.x / l, y: v.y / l), l) : (CGPoint(x: 0, y: 1), 0)
    }

    static func reach(_ m: AlphaMask, _ p: CGPoint, _ d: CGPoint, _ limit: CGFloat) -> CGFloat {
        var t: CGFloat = 0
        while t < limit, m.solid(p.x + d.x * (t + 1), p.y + d.y * (t + 1)) { t += 1 }
        return t
    }

    /// Extent of the solid run through (or, within `search`, nearest to) b along +n and -n:
    /// (hi, lo, hi ran into the limit, lo ran into the limit). nil when nothing solid is near.
    static func edges(_ m: AlphaMask, _ b: CGPoint, _ n: CGPoint, _ limit: CGFloat, _ search: CGFloat) -> (CGFloat, CGFloat, Bool, Bool)? {
        let neg = CGPoint(x: -n.x, y: -n.y)
        if m.solid(b.x, b.y) {
            let hi = reach(m, b, n, limit), lo = reach(m, b, neg, limit)
            return (hi, lo, hi >= limit, lo >= limit)
        }
        var k: CGFloat = 1
        while k <= search {
            for sg: CGFloat in [1, -1] {
                let s = CGPoint(x: b.x + n.x * k * sg, y: b.y + n.y * k * sg)
                guard m.solid(s.x, s.y) else { continue }
                if sg > 0 {
                    let r = reach(m, s, n, limit)
                    return (k + r, -k, r >= limit, false)
                }
                let r = reach(m, s, neg, limit)
                return (-k, k + r, false, r >= limit)
            }
            k += 1
        }
        return nil
    }

    /// Solid runs (3 px or longer) across row y, left to right.
    static func runs(_ m: AlphaMask, _ y: CGFloat) -> [(CGFloat, CGFloat)] {
        let yi = Int(y.rounded())
        guard yi >= 0, yi < m.h else { return [] }
        let row = CGFloat(yi)
        var out: [(CGFloat, CGFloat)] = []
        var x = 0
        while x < m.w {
            if m.solid(CGFloat(x), row) {
                let s = x
                while x < m.w, m.solid(CGFloat(x), row) { x += 1 }
                if x - s >= 3 { out.append((CGFloat(s), CGFloat(x - 1))) }
            }
            x += 1
        }
        return out
    }

    /// Top and bottom row of the body in the cut-out.
    static func vextent(_ m: AlphaMask) -> (CGFloat, CGFloat)? {
        var first = -1, last = -1
        for y in 0..<m.h {
            var c = 0
            for x in 0..<m.w where m.solid(CGFloat(x), CGFloat(y)) {
                c += 1
                if c >= 3 { break }
            }
            if c >= 3 {
                if first < 0 { first = y }
                last = y
            }
        }
        return first < 0 ? nil : (CGFloat(first), CGFloat(last))
    }

    /// Linear fill over the samples that failed, constant at the ends. nil when none is valid.
    static func fill(_ v: [CGFloat], _ ok: [Bool]) -> [CGFloat]? {
        let idx = v.indices.filter { ok[$0] }
        guard !idx.isEmpty else { return nil }
        var out = v
        for i in v.indices where !ok[i] {
            let lo = idx.last(where: { $0 < i }), hi = idx.first(where: { $0 > i })
            if let lo, let hi {
                out[i] = v[lo] + (v[hi] - v[lo]) * CGFloat(i - lo) / CGFloat(hi - lo)
            } else if let lo {
                out[i] = v[lo]
            } else if let hi {
                out[i] = v[hi]
            }
        }
        return out
    }

    static func smooth(_ v: [CGFloat]) -> [CGFloat] {
        let n = v.count
        return (0..<n).map { i in (v[max(0, i - 1)] + 2 * v[i] + v[min(n - 1, i + 1)]) / 4 }
    }

    static func centreX(_ j: Joints) -> CGFloat {
        var xs: [CGFloat] = []
        if let a = j["lS"], let b = j["rS"] { xs.append((a.x + b.x) / 2) }
        if let a = j["lH"], let b = j["rH"] { xs.append((a.x + b.x) / 2) }
        return xs.isEmpty ? 282 : xs.reduce(0, +) / CGFloat(xs.count)
    }

    /// +1 when the normal n points away from the body's centre line (the outer side of this limb).
    static func latSign(_ n: CGPoint, _ p: CGPoint, _ q: CGPoint, _ cx: CGFloat) -> CGFloat {
        n.x * (mid(p, q).x - cx) >= 0 ? 1 : -1
    }

    static func interp(_ prof: Profile, _ u: CGFloat) -> (CGFloat, CGFloat) {
        guard prof.count == 13 else { return (0, 0) }
        let x = (min(1.1, max(-0.1, u)) + 0.1) / 0.1
        let i = min(11, max(0, Int(x.rounded(.down))))
        let f = x - CGFloat(i)
        let a = prof[i], b = prof[i + 1]
        return (a.lat + (b.lat - a.lat) * f, a.med + (b.med - a.med) * f)
    }

    // MARK: Measuring

    nonisolated private struct Raw {
        var lat: [CGFloat], med: [CGFloat], okL: [Bool], okM: [Bool]
        let ln: CGFloat
        var widths: [CGFloat] { (0..<13).map { lat[$0] + med[$0] } }
        var okW: [Bool] { (0..<13).map { okL[$0] && okM[$0] } }
    }

    /// Per side and limb ("l.UA" …): 13 (outer, inner) extents. A scan that runs into the torso or the other
    /// leg is cut there; a limb with no usable width borrows the other side's, else the template's × girth.
    static func limbProfiles(_ j: Joints, _ m: AlphaMask, template: Profiles?, girth: CGFloat,
                             sRatio: ((String) -> CGFloat?)?) -> Profiles {
        let cx = centreX(j)
        var raw: [String: Raw] = [:]
        for side in ["l", "r"] {
            for limb in limbs {
                guard let p = j[side + limb.a], let q = j[side + limb.b] else { continue }
                let (ax, ln) = unit(sub(q, p))
                guard ln >= 10 else { continue }
                let n = CGPoint(x: -ax.y, y: ax.x)
                let sg = latSign(n, p, q, cx)
                let ld = CGPoint(x: n.x * sg, y: n.y * sg)
                var r = Raw(lat: Array(repeating: 0, count: 13), med: Array(repeating: 0, count: 13),
                            okL: Array(repeating: false, count: 13), okM: Array(repeating: false, count: 13), ln: ln)
                for (i, u) in samples.enumerated() {
                    let b = CGPoint(x: p.x + ax.x * u * ln, y: p.y + ax.y * u * ln)
                    // Near the joints only a scan that starts on the body counts.
                    let search: CGFloat = (u >= 0.05 && u <= 0.95) ? 0.25 * ln : 0
                    guard let e = edges(m, b, ld, 0.9 * ln, search) else { continue }
                    let hi = e.0
                    var lo = e.1
                    var clamped = false
                    if limb.leg {
                        // Legs touching: the inner edge stops at the line between the two legs.
                        let o = limb.key == "TH" ? "K" : "A", t0 = limb.key == "TH" ? "H" : "K"
                        if let lt0 = j["l" + t0], let rt0 = j["r" + t0], let lo0 = j["l" + o], let ro0 = j["r" + o] {
                            let top = mid(lt0, rt0), bot = mid(lo0, ro0)
                            let f: CGFloat = bot.y == top.y ? 0 : (b.y - top.y) / (bot.y - top.y)
                            let mxl = top.x + (bot.x - top.x) * f
                            if abs(ld.x) > 0.3 {
                                let t = (b.x - mxl) / ld.x
                                if t > 0, lo > t { lo = t; clamped = true }
                            }
                        }
                    }
                    let w = hi + lo
                    r.okL[i] = !e.2 && hi < limb.mx * ln && hi > -0.3 * ln
                    r.okM[i] = (clamped || !e.3) && w <= limb.mx * ln && lo > -0.3 * ln
                    if w < limb.mn * ln { r.okL[i] = false; r.okM[i] = false }
                    r.lat[i] = hi
                    r.med[i] = lo
                }
                raw[side + "." + limb.key] = r
            }
        }
        var out: Profiles = [:]
        for (k, r) in raw {
            let lat = fill(r.lat, r.okL)
            var width = fill(r.widths, r.okW)
            let other = (k.hasPrefix("l") ? "r" : "l") + String(k.dropFirst())
            if width == nil, let o = raw[other], o.ln > 0, let w2 = fill(o.widths, o.okW) {   // the other arm or leg
                width = w2.map { $0 * r.ln / o.ln }
            }
            if width == nil, let tl = template?[k], tl.count == 13 {   // the template's, scaled to this build
                let s = sRatio?(k) ?? 1
                width = tl.map { ($0.lat + $0.med) * s * girth }
            }
            let L: [CGFloat]
            if let lat { L = lat } else if let width { L = width.map { $0 / 2 } } else { continue }
            let W = width ?? L.map { 2 * $0 }
            let M = (0..<13).map { i in max(r.okM[i] ? r.med[i] : W[i] - L[i], 0.25 * W[i] - L[i]) }
            let sl = smooth(L), sm = smooth(M)
            out[k] = (0..<13).map { (lat: sl[$0], med: sm[$0]) }
        }
        return out
    }

    /// Where the scan base + d·t (t > 0) crosses this side's arm: (t, the arm's inner extent there).
    static func armAxisHit(_ j: Joints, _ side: String, _ base: CGPoint, _ d: CGPoint, _ prof: Profiles) -> (CGFloat, CGFloat)? {
        var segs: [(String, CGPoint, CGPoint, CGFloat)] = []
        if let s = j[side + "S"], let e = j[side + "E"] { segs.append(("UA", s, e, 1)) }
        if let e = j[side + "E"], let w = j[side + "W"] {
            segs.append(("FA", e, CGPoint(x: w.x + (w.x - e.x) * 0.4, y: w.y + (w.y - e.y) * 0.4), 1.4))
        }
        for (key, a, b, ext) in segs {
            let r = sub(b, a)
            let den = d.x * r.y - d.y * r.x
            if abs(den) < 1e-6 { continue }
            let w0 = sub(a, base)
            let t = (w0.x * r.y - w0.y * r.x) / den
            let v = (w0.x * d.y - w0.y * d.x) / den
            if t > 0, v >= 0, v <= 1 {
                let medv = prof[side + "." + key].map { interp($0, v * ext).1 } ?? 0
                return (t, medv)
            }
        }
        return nil
    }

    /// The torso's half widths along shoulder centre → hip centre. Arms resting on the sides are cut off
    /// at the arm's inner edge, so a heavy or relaxed pose no longer doubles the chest width.
    static func torsoProfile(_ j: Joints, _ m: AlphaMask, _ prof: Profiles, template: Profile?, tsw: CGFloat?) -> Profile? {
        guard let ls = j["lS"], let rs = j["rS"], let lh = j["lH"], let rh = j["rH"] else { return nil }
        let p = mid(ls, rs), q = mid(lh, rh)
        let (ax, ln) = unit(sub(q, p))
        guard ln > 1 else { return nil }
        let n = CGPoint(x: -ax.y, y: ax.x)
        let sw = dist(rs, ls)
        let plus = n.x * (ls.x - p.x) > 0 ? "l" : "r"
        let minus = plus == "l" ? "r" : "l"
        var A = [CGFloat](repeating: 0, count: 13), B = [CGFloat](repeating: 0, count: 13)
        var okA = [Bool](repeating: false, count: 13), okB = [Bool](repeating: false, count: 13)
        for (i, u) in samples.enumerated() {
            let b = CGPoint(x: p.x + ax.x * u * ln, y: p.y + ax.y * u * ln)
            guard let e = edges(m, b, n, 1.5 * sw, 0.2 * sw) else { continue }
            var hi = e.0, lo = e.1
            var cA = false, cB = false
            if let h = armAxisHit(j, plus, b, n, prof), hi > h.0 - h.1 { hi = h.0 - h.1; cA = true }
            if let h = armAxisHit(j, minus, b, CGPoint(x: -n.x, y: -n.y), prof), lo > h.0 - h.1 { lo = h.0 - h.1; cB = true }
            okA[i] = (cA || !e.2) && hi > 0.12 * sw
            okB[i] = (cB || !e.3) && lo > 0.12 * sw
            A[i] = hi
            B[i] = lo
        }
        var fa = fill(A, okA), fb = fill(B, okB)
        if fa == nil && fb == nil {
            guard let tp = template, tp.count == 13 else { return nil }
            let st: CGFloat = tsw.map { $0 > 0 ? sw / $0 : 1 } ?? 1
            fa = tp.map { $0.lat * st }
            fb = tp.map { $0.med * st }
        }
        guard let a = fa ?? fb, let c = fb ?? fa else { return nil }
        let sa = smooth(a), sc = smooth(c)
        return (0..<13).map { (lat: sa[$0], med: sc[$0]) }
    }

    /// Torso width vs the template's, relative to shoulder width: a heavier build has wider limbs too.
    static func girth(_ tj: Joints, _ tprof: Profiles, _ pj: Joints, _ pprof: Profiles) -> CGFloat {
        guard let T = tprof["T"], let P = pprof["T"], T.count == 13, P.count == 13,
              let tls = tj["lS"], let trs = tj["rS"], let pls = pj["lS"], let prs = pj["rS"] else { return 1 }
        let st = dist(trs, tls), sp = dist(prs, pls)
        guard st > 0, sp > 0 else { return 1 }
        let rs = (5...10).map { (P[$0].lat + P[$0].med) / max(1, T[$0].lat + T[$0].med) }.sorted()
        return min(1.6, max(0.85, rs[rs.count / 2] / (sp / st)))
    }

    /// Everything stored for one picture: limb profiles + torso profile ("T").
    static func measure(_ j: Joints, _ m: AlphaMask, tj: Joints, tprof: Profiles) -> Profiles {
        let sRatio: (String) -> CGFloat? = { k in
            guard let limb = limbs.first(where: { k.hasSuffix("." + $0.key) }) else { return nil }
            let side = String(k.prefix(1))
            guard let a = j[side + limb.a], let b = j[side + limb.b],
                  let ta = tj[side + limb.a], let tb = tj[side + limb.b] else { return nil }
            let t = dist(tb, ta)
            return t > 0 ? dist(b, a) / t : nil
        }
        var tsw: CGFloat? = nil
        if let l = tj["lS"], let r = tj["rS"] { tsw = dist(r, l) }
        func run(_ g: CGFloat) -> Profiles {
            let lp = limbProfiles(j, m, template: tprof, girth: g, sRatio: sRatio)
            var prof = lp
            if let t = torsoProfile(j, m, lp, template: tprof["T"], tsw: tsw) { prof["T"] = t }
            return prof
        }
        var prof = run(1)
        let g = girth(tj, tprof, j, prof)
        if abs(g - 1) > 0.02 { prof = run(g) }   // limbs with no measurable width get the build's girth
        return prof
    }

    // MARK: Joints from the outline alone (Vision found nobody, or missed some)

    static func estimate(_ m: AlphaMask) -> Joints? {
        guard let ve = vextent(m) else { return nil }
        let top = ve.0, H = ve.1 - ve.0
        guard H >= 300 else { return nil }
        func at(_ f: CGFloat) -> CGFloat { top + f * H }
        func widest(_ rs: [(CGFloat, CGFloat)]) -> (CGFloat, CGFloat)? { rs.max { ($0.1 - $0.0) < ($1.1 - $1.0) } }
        func runWith(_ y: CGFloat, _ x: CGFloat) -> (CGFloat, CGFloat)? {
            let rs = runs(m, y)
            if let r = rs.first(where: { $0.0 <= x && x <= $0.1 }) { return r }
            return widest(rs)
        }
        let r0 = widest(runs(m, at(0.30))) ?? (0, 0)
        var cx = (r0.0 + r0.1) / 2
        var j: Joints = [:]
        guard let d = runWith(at(fDELT), cx) else { return nil }
        let W = d.1 - d.0
        cx = (d.0 + d.1) / 2
        j["lS"] = CGPoint(x: d.0 + 0.077 * W, y: at(fSH))
        j["rS"] = CGPoint(x: d.1 - 0.077 * W, y: at(fSH))
        let armRows: [(String, CGFloat, CGFloat)] = [("E", fEL, rARMW / 2), ("W", fWR, rWRW / 2)]
        for (k, f, half) in armRows {
            let y = at(f)
            let rs = runs(m, y)
            guard let c = runWith(y, cx) else { continue }
            let left = rs.filter { $0.1 < c.0 }, right = rs.filter { $0.0 > c.1 }
            j["l" + k] = CGPoint(x: left.first.map { ($0.0 + $0.1) / 2 } ?? (c.0 + half * H), y: y)
            j["r" + k] = CGPoint(x: right.last.map { ($0.0 + $0.1) / 2 } ?? (c.1 - half * H), y: y)
        }
        if let c = runWith(at(fHIP), cx) {
            let rw = c.1 - c.0
            let off: CGFloat = rw <= 1.05 * W ? 0.25 * rw : 0.178 * W
            let cc = (c.0 + c.1) / 2
            j["lH"] = CGPoint(x: cc - off, y: at(fHIP))
            j["rH"] = CGPoint(x: cc + off, y: at(fHIP))
        }
        let legRows: [(String, CGFloat)] = [("K", fKN), ("A", fAN)]
        for (k, f) in legRows {
            let y = at(f)
            var rs = Array(runs(m, y).sorted { ($0.1 - $0.0) > ($1.1 - $1.0) }.prefix(2))
            rs.sort { $0.0 < $1.0 }
            if rs.count == 2 {
                j["l" + k] = CGPoint(x: (rs[0].0 + rs[0].1) / 2, y: y)
                j["r" + k] = CGPoint(x: (rs[1].0 + rs[1].1) / 2, y: y)
            } else if rs.count == 1 {   // legs touching: the joints sit this far in from the outer edges
                let w = rs[0].1 - rs[0].0
                let ff: CGFloat = k == "K" ? 0.16 : 0.10
                j["l" + k] = CGPoint(x: rs[0].0 + ff * w, y: y)
                j["r" + k] = CGPoint(x: rs[0].1 - ff * w, y: y)
            }
        }
        return j
    }

    /// Fills missing or implausible joints: along the limb, mirrored from the other side, then from the
    /// outline. nil when shoulders and hips still can't be placed.
    static func complete(_ vision: Joints, _ m: AlphaMask?) -> Joints? {
        var j = vision
        let est = m.flatMap { estimate($0) }
        var H: CGFloat? = nil
        if let m, let ve = vextent(m) { H = ve.1 - ve.0 }
        if H == nil, let ls = j["lS"], let rs = j["rS"], let lh = j["lH"], let rh = j["rH"] {
            H = (mid(lh, rh).y - mid(ls, rs).y) / (fHIP - fSH)
        }
        if let m, let H, H > 0 {
            // Joints off the body (a low-confidence guess in the background) are dropped.
            let r = Int(0.03 * H)
            for (k, p) in j where "EWKA".contains(k.last ?? " ") {
                var near = false
                outer: for dx in stride(from: -r, through: r, by: 3) {
                    for dy in stride(from: -r, through: r, by: 3) where m.solid(p.x + CGFloat(dx), p.y + CGFloat(dy)) {
                        near = true
                        break outer
                    }
                }
                if !near { j[k] = nil }
            }
            // So are joints that make a segment impossibly short or long.
            let segs: [(String, String, CGFloat)] = [("S", "E", rUA), ("E", "W", rFA), ("H", "K", rTH), ("K", "A", rCA)]
            for side in ["l", "r"] {
                for (a, b, rr) in segs {
                    guard let pa = j[side + a], let pb = j[side + b] else { continue }
                    let l = dist(pb, pa)
                    if !(0.45 * rr * H <= l && l <= 1.9 * rr * H) { j[side + b] = nil }
                }
            }
        }
        let haveCore = (j["lS"] != nil && j["rS"] != nil) || (j["lH"] != nil && j["rH"] != nil)
        let cx = haveCore ? centreX(j) : (est.map { centreX($0) } ?? 282)
        let chains: [(String, String, String, CGFloat, CGFloat)] = [("S", "E", "W", rUA, rFA), ("H", "K", "A", rTH, rCA)]
        func along(useEstimate: Bool) {
            for s in ["l", "r"] {
                for (a, b, c, rab, rbc) in chains {
                    let A = s + a, B = s + b, C = s + c
                    if let pa = j[A], let pc = j[C], j[B] == nil {
                        let f = rab / (rab + rbc)
                        j[B] = CGPoint(x: pa.x + (pc.x - pa.x) * f, y: pa.y + (pc.y - pa.y) * f)
                    }
                    if let pa = j[A], let pb = j[B], j[C] == nil {
                        let f = rbc / rab
                        j[C] = CGPoint(x: pb.x + (pb.x - pa.x) * f, y: pb.y + (pb.y - pa.y) * f)
                    }
                    if useEstimate, j[A] != nil, j[B] == nil, j[C] == nil, let eb = est?[B], let ec = est?[C] {
                        j[B] = eb
                        j[C] = ec
                    }
                }
            }
        }
        along(useEstimate: false)
        for k in ["S", "E", "W", "H", "K", "A"] {   // mirror the other side
            if j["l" + k] == nil, let o = j["r" + k] { j["l" + k] = CGPoint(x: 2 * cx - o.x, y: o.y) }
            if j["r" + k] == nil, let o = j["l" + k] { j["r" + k] = CGPoint(x: 2 * cx - o.x, y: o.y) }
        }
        along(useEstimate: true)
        if let est { for (k, v) in est where j[k] == nil { j[k] = v } }
        return ["lS", "rS", "lH", "rH"].allSatisfy { j[$0] != nil } ? j : nil
    }

    // MARK: Warping a shape point from the template onto a person

    /// The joint pair a frame runs along: "UA" "FA" "TH" "CA" on `side`, or "T" (torso, both sides).
    static func frame(_ j: Joints, _ key: String, _ side: String) -> (CGPoint, CGPoint, String)? {
        if key == "T" {
            guard let ls = j["lS"], let rs = j["rS"], let lh = j["lH"], let rh = j["rH"] else { return nil }
            return (mid(ls, rs), mid(lh, rh), "T")
        }
        guard let limb = limbs.first(where: { $0.key == key }),
              let p = j[side + limb.a], let q = j[side + limb.b] else { return nil }
        return (p, q, side + "." + key)
    }

    /// "x% across the template's limb at u down it" → the same spot on the person's limb.
    static func warp(_ pt: CGPoint, key: String, side: String, tj: Joints, tprof: Profiles, pj: Joints, pprof: Profiles) -> CGPoint {
        guard let ft = frame(tj, key, side), let fp = frame(pj, key, side) else { return pt }
        let (p, q, pk) = ft
        let (p2, q2, _) = fp
        let (a, ln) = unit(sub(q, p))
        let (a2, ln2) = unit(sub(q2, p2))
        guard ln > 1, ln2 > 1, let T = tprof[pk], T.count == 13 else { return pt }
        let n = CGPoint(x: -a.y, y: a.x), n2 = CGPoint(x: -a2.y, y: a2.x)
        let sg: CGFloat = pk == "T" ? 1 : latSign(n, p, q, centreX(tj))
        let sg2: CGFloat = pk == "T" ? 1 : latSign(n2, p2, q2, centreX(pj))
        let P: Profile
        if let pp = pprof[pk], pp.count == 13 {
            P = pp
        } else {   // no measurement (picture without a transparent background): the template, scaled
            var s = ln2 / ln
            if pk == "T", let a1 = tj["lS"], let b1 = tj["rS"], let a3 = pj["lS"], let b3 = pj["rS"], dist(a1, b1) > 0 {
                s = dist(a3, b3) / dist(a1, b1)
            }
            P = T.map { (lat: $0.lat * s, med: $0.med * s) }
        }
        let r = sub(pt, p)
        let u = (r.x * a.x + r.y * a.y) / ln
        let d = (r.x * n.x + r.y * n.y) * sg
        // Around the shoulder the upper arm has no width of its own (it runs into the torso or the
        // shoulder top), so the delt cap reads the upper arm's widths from 20% down the arm.
        let uw = key == "UA" ? max(0.2, u) : u
        let (lt, mt) = interp(T, uw)
        let (lp, mp) = interp(P, uw)
        // Inside the template's limb: the same fraction of the person's limb. Beyond its outline (the
        // drawn shape overhangs a little): half the overhang, scaled like the limb.
        let k = min(1.6, max(0.6, (lp + mp) / max(1, lt + mt)))
        let d2: CGFloat
        if d > lt {
            d2 = lp + (d - lt) * k * 0.5
        } else if d < -mt {
            d2 = -mp + (d + mt) * k * 0.5
        } else {
            d2 = -mp + (d + mt) / max(1, lt + mt) * (lp + mp)
        }
        return CGPoint(x: p2.x + a2.x * u * ln2 + n2.x * sg2 * d2,
                       y: p2.y + a2.y * u * ln2 + n2.y * sg2 * d2)
    }
}
