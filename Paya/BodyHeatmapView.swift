import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Body Heatmap

struct BodyHeatmapCard: View {
    let session: TrainingSession
    @State private var showBodyWizard = false

    var body: some View {
        let sets = MuscleWork.sets(for: session)
        let regionColors = MuscleWork.colors(sets)
        // The own picture is wider (564:1008 vs 160:340): a little shorter so both still fit the card.
        let figureH: CGFloat = BodyArt.ownAvailable ? 260 : 300

        if !sets.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Image(systemName: "figure.arms.open")
                        .foregroundColor(Pulse.energy)
                    Text("Muscle Map")
                        .font(.pulse(size: 15, weight: .semibold))
                    CardInfoButton(
                        title: "Muscle Map",
                        explanation: "Each finished set counts 1 for the main muscles of the movement and half for helper muscles. Colours compare muscles within this session. It is a guide based on typical movement patterns, not a measurement."
                    )
                    Spacer()
                    if !BodyArt.ownAvailable {
                        // No own body picture yet: one small way in to the wizard.
                        Button { showBodyWizard = true } label: {
                            Image(systemName: "person.crop.square")
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textSecondary)
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(BodyPictureText.addOwn)
                    }
                }

                // Figures are sized to fit the card (2 x 160pt + gap overflowed 390pt
                // phones once card + screen padding were subtracted).
                HStack(spacing: 20) {
                    Spacer(minLength: 0)
                    VStack(spacing: 4) {
                        BodyFigureView(isFront: true, regionColors: regionColors, fillOpacity: 0.6, height: figureH, art: .own)
                        Text("Front view").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    VStack(spacing: 4) {
                        BodyFigureView(isFront: false, regionColors: regionColors, fillOpacity: 0.6, height: figureH, art: .own)
                        Text("Back view").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)

                FlowLayout(spacing: 10) {
                    ForEach(sets.sorted { $0.value > $1.value }, id: \.key) { region, value in
                        HStack(spacing: 4) {
                            Circle().fill(regionColors[region] ?? .gray).frame(width: 8, height: 8)
                            Text(verbatim: "\(Tr.t(region == .back ? "Back muscles" : region.displayName)) \(Self.setCount(value))")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                }
                // "Numbers are sets; helper muscles count half." now lives only under the ⓘ above (Emin, Dec 23: no sentences on the card).
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .payaCard(padding: 14)
            .sheet(isPresented: $showBodyWizard) { BodyPictureWizard() }
        }
    }
}

extension BodyHeatmapCard {
    /// 5.5 → "5½" (a helper muscle counts half a set), 5 → "5".
    static func setCount(_ v: Double) -> String {
        let halves = Int((v * 2).rounded())
        let whole = halves / 2
        guard halves % 2 == 1 else { return String(whole) }
        return whole == 0 ? "½" : "\(whole)½"
    }
}

/// Same anatomy figure with a slow "breathing" glow on the highlighted muscles,
/// so the working muscles read at a glance. Falls back to a still highlight when
/// Reduce Motion is on.
struct AnimatedBodyFigure: View {
    let isFront: Bool
    let regionColors: [BodyRegion: Color]
    var height: CGFloat = 340
    /// `.own` = the person's own picture when they have one (glow strength breathes instead of opacity).
    var art: BodyArt = .standard
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        if reduceMotion || regionColors.isEmpty {
            BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: 0.55, height: height, art: art)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 8.0, paused: scenePhase != .active)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let glow = 0.48 + 0.22 * sin(t * 2.6)
                // Own picture ignores fillOpacity: the same breath goes into each muscle's glow level.
                let level = 0.55 + 0.45 * (glow - 0.26) / 0.44
                let levels = Dictionary(regionColors.keys.map { ($0, level) }, uniquingKeysWith: { a, _ in a })
                BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: glow, height: height,
                               art: art, regionLevels: levels)
            }
        }
    }
}

/// Which picture sits under the muscle glow.
/// `.standard` is the app's anatomy artwork. `.own` is the person's OWN front and back picture
/// (made in BodyPictureWizard, saved by BodyPictureStore, 564 x 1008, only on this phone).
/// Nobody sees anybody else's picture. With no own picture, `.own` quietly falls back to `.standard`.
enum BodyArt {
    case standard
    case own

    static let ownSize = CGSize(width: 564, height: 1008)
    nonisolated static let ownSizeW: CGFloat = 564
    nonisolated static let ownSizeH: CGFloat = 1008

    /// The active profile has its own front and back picture. Read through the observable store,
    /// so a view that asks redraws when the picture is saved or deleted.
    static var ownAvailable: Bool { BodyPictureStore.hasOwn }
}

struct BodyFigureView: View {
    let isFront: Bool
    let regionColors: [BodyRegion: Color]
    var fillOpacity: Double = 0.45

    /// Optional explicit height — width follows the artwork's 160:340 ratio. Lets callers
    /// that have less room (share card, small phones) shrink the figure instead of
    /// clipping it. Defaults to the original 340pt.
    var height: CGFloat = 340
    /// When set, tapping a muscle on the figure reports which region was tapped.
    var onTapRegion: ((BodyRegion) -> Void)? = nil
    /// Picture under the glow. `.own` = the person's own picture when they have one, else the standard artwork.
    var art: BodyArt = .standard
    /// `.own` only: draw this picture instead of the saved one (the wizard's preview before saving).
    var ownImage: UIImage? = nil
    /// Own render only: muscles drawn softer (the prototype's "az" level).
    var weakRegions: Set<BodyRegion> = []
    /// Own render only: 0...1 per muscle, how strong its glow is (load or fatigue). Missing = full.
    var regionLevels: [BodyRegion: Double] = [:]
    private var h: CGFloat { height }
    /// The own picture to draw for this side, or nil (then the standard artwork shows).
    private var ownPicture: UIImage? {
        guard art == .own else { return nil }
        return ownImage ?? BodyPictureStore.image(front: isFront)
    }
    private var useOwn: Bool { ownPicture != nil }
    private var w: CGFloat { useOwn ? height * BodyArt.ownSize.width / BodyArt.ownSize.height : height * 160.0 / 340.0 }

    var body: some View {
        ZStack {
          if let own = ownPicture {
            ownLayers(own)
          } else {
            // Fokus: with muscles lit, the rest of the body is grey and dimmed.
            Image(isFront ? "anatomy_front" : "anatomy_back")
                .resizable()
                .aspectRatio(contentMode: .fit)
                .saturation(regionColors.isEmpty ? 1 : 0.15)
                .opacity(regionColors.isEmpty ? 1 : 0.55)

            Canvas { ctx, size in
                let sx = size.width / 400.0
                let sy = size.height / 850.0

                func s(_ path: Path) -> Path {
                    path.applying(CGAffineTransform(scaleX: sx, y: sy))
                }

                func ov(_ path: Path, _ region: BodyRegion) {
                    guard let color = regionColors[region] else { return }
                    ctx.fill(s(path), with: .color(color.opacity(fillOpacity)))
                }

                if isFront {
                    ov(fTrapL, .frontDelts); ov(fTrapR, .frontDelts)
                    ov(fDeltL, .frontDelts); ov(fDeltR, .frontDelts)
                    ov(fPecL, .chest); ov(fPecR, .chest)
                    ov(fBicL, .biceps); ov(fBicR, .biceps)
                    ov(fAbsU, .abs); ov(fAbsM, .abs); ov(fAbsLo, .abs)
                    ov(fOblL, .abs); ov(fOblR, .abs)
                    ov(neckFront, .neck)
                    ov(fQuadL, .quads); ov(fQuadR, .quads)
                    ov(forearmL, .forearms); ov(forearmR, .forearms)
                    ov(fVLL, .quads); ov(fVLR, .quads)
                } else {
                    ov(neckBack, .neck)
                    ov(bTrap, .back)
                    ov(bDeltL, .rearDelts); ov(bDeltR, .rearDelts)
                    ov(bLatL, .back); ov(bLatR, .back)
                    ov(bTriL, .triceps); ov(bTriR, .triceps)
                    ov(forearmL, .forearms); ov(forearmR, .forearms)
                    ov(bLowerBack, .lowerBack)
                    ov(bGluteL, .glutes); ov(bGluteR, .glutes)
                    ov(bHamL, .hamstrings); ov(bHamR, .hamstrings)
                    ov(bCalfL, .calves); ov(bCalfR, .calves)
                }
            }
            .blur(radius: 1.2)   // soft edges, like a glow
          }
        }
        .frame(width: w, height: h)
        .contentShape(Rectangle())
        .gesture(SpatialTapGesture().onEnded { value in
            guard let onTapRegion else { return }
            if useOwn {
                let pt = CGPoint(x: value.location.x * BodyArt.ownSize.width / w,
                                 y: value.location.y * BodyArt.ownSize.height / h)
                if let region = ownHitRegion(at: pt) { onTapRegion(region) }
                return
            }
            let pt = CGPoint(x: value.location.x / (w / 400.0), y: value.location.y / (h / 850.0))
            if let region = hitRegion(at: pt) { onTapRegion(region) }
        })
    }

    // MARK: Own render (Home H3)

    /// Moves a muscle shape so its outline fills `rect` (564 x 1008 space of the own render).
    private func fitted(_ path: Path, to rect: CGRect) -> Path {
        let b = path.cgPath.boundingBoxOfPath
        guard b.width > 0, b.height > 0 else { return path }
        let t = CGAffineTransform(translationX: -b.minX, y: -b.minY)
            .concatenating(CGAffineTransform(scaleX: rect.width / b.width, y: rect.height / b.height))
            .concatenating(CGAffineTransform(translationX: rect.minX, y: rect.minY))
        return path.applying(t)
    }

    /// Own render (Home H3), muscle style 2 · "Lif və dərinlik" (Emin picked, 22 Dec):
    /// the whole body grey and dimmed; each lit muscle shows the photo's own colour inside a crisp
    /// anatomical shape, with the status colour multiplied on top (stronger in the middle),
    /// fine fibre lines, a light core, an inner shadow at the edge (depth), a dark separation
    /// groove and a thin coloured edge. Muscles under the shorts stay soft, like before.
    /// `regionLevels` (0...1) sets how strong each muscle glows (load / fatigue).
    private func ownLayers(_ picture: UIImage) -> some View {
        let lit = ownShapes.filter { regionColors[$0.region] != nil }
        return ZStack {
            Image(uiImage: picture)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .grayscale(1)
                .colorMultiply(Color(red: 0.674, green: 0.689, blue: 0.731))
            Image(uiImage: picture)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .mask(
                    Canvas { ctx, size in
                        let t = ownToCanvas(size), sc = size.width / BodyArt.ownSize.width
                        for part in lit {
                            let weak = weakRegions.contains(part.region)
                            let lv = level(part.region)
                            let path = part.path.applying(t)
                            if part.soft {
                                ctx.drawLayer { l in
                                    l.addFilter(.blur(radius: 6 * sc))
                                    l.fill(path, with: .color(.white.opacity(weak ? 0.55 : 1)))
                                }
                            } else {
                                ctx.fill(path, with: .color(.white.opacity((weak ? 0.6 : 1) * (0.7 + 0.3 * lv))))
                            }
                        }
                    }
                )
            // Colour, multiplied onto the photo.
            Canvas { ctx, size in
                let t = ownToCanvas(size), sc = size.width / BodyArt.ownSize.width
                for part in lit {
                    guard let color = regionColors[part.region] else { continue }
                    let weak = weakRegions.contains(part.region)
                    let strength = 0.45 + 0.55 * level(part.region)
                    let path = part.path.applying(t)
                    if part.soft {
                        ctx.drawLayer { l in
                            l.addFilter(.blur(radius: 6 * sc))
                            l.fill(path, with: .color(color.opacity((weak ? 0.22 : 0.42) * strength)))
                        }
                    } else {
                        let w = (weak ? 0.45 : 1) * strength
                        ctx.fill(path, with: .color(color.opacity(0.20 * w)))
                        ctx.drawLayer { l in            // stronger in the middle of the muscle
                            l.clip(to: path)
                            l.addFilter(.blur(radius: 7 * sc))
                            l.fill(path, with: .color(color.opacity(0.32 * w)))
                        }
                    }
                }
            }
            .blendMode(.multiply)
            // Fibres, light core, inner shadow, groove and edge.
            Canvas { ctx, size in
                let t = ownToCanvas(size), sc = size.width / BodyArt.ownSize.width
                for part in lit where !part.soft {
                    guard let color = regionColors[part.region] else { continue }
                    let weak = weakRegions.contains(part.region)
                    let k = weak ? 0.6 : 1.0
                    let path = part.path.applying(t)
                    if let fibres = part.fibres {
                        ctx.drawLayer { l in
                            l.clip(to: path)
                            l.stroke(fibres.applying(t), with: .color(.black.opacity(0.18 * k)), lineWidth: max(0.5, 1 * sc))
                        }
                    }
                    ctx.drawLayer { l in                // light in the belly of the muscle
                        l.clip(to: path)
                        l.addFilter(.blur(radius: 7 * sc))
                        l.fill(path, with: .color(.white.opacity(0.13 * k)))
                    }
                    ctx.drawLayer { l in                // inner shadow at the edge = depth
                        l.clip(to: path)
                        l.addFilter(.blur(radius: 4 * sc))
                        l.stroke(path, with: .color(.black.opacity(0.32 * k)), lineWidth: 10 * sc)
                    }
                    ctx.stroke(path, with: .color(.black.opacity(0.45 * k)), lineWidth: max(0.6, 1.6 * sc))   // groove
                    ctx.stroke(path, with: .color(color.opacity(weak ? 0.3 : 0.7)), lineWidth: max(0.5, 0.8 * sc))  // edge
                }
            }
        }
        .compositingGroup()
        // Dec 25: nothing is ever drawn outside the person (the cut-out's transparent background is the mask).
        .mask(Image(uiImage: picture).resizable().aspectRatio(contentMode: .fit))
        // Dec 25: every screen with the own picture measures it if needed (not only Home).
        .task { await BodyFit.shared.ensure() }
    }

    private func level(_ r: BodyRegion) -> Double { min(1, max(0, regionLevels[r] ?? 1)) }

    private func ownToCanvas(_ size: CGSize) -> CGAffineTransform {
        CGAffineTransform(scaleX: size.width / BodyArt.ownSize.width, y: size.height / BodyArt.ownSize.height)
    }

    /// Smooth closed curve through the points (Catmull-Rom).
    fileprivate static func smooth(_ p: [CGPoint]) -> Path {
        var path = Path()
        let n = p.count
        guard n > 2 else { return path }
        path.move(to: p[0])
        for i in 0..<n {
            let p0 = p[(i - 1 + n) % n], p1 = p[i], p2 = p[(i + 1) % n], p3 = p[(i + 2) % n]
            path.addCurve(to: p2,
                          control1: CGPoint(x: p1.x + (p2.x - p0.x) / 6, y: p1.y + (p2.y - p0.y) / 6),
                          control2: CGPoint(x: p2.x - (p3.x - p1.x) / 6, y: p2.y - (p3.y - p1.y) / 6))
        }
        path.closeSubpath()
        return path
    }

    /// One muscle shape on Emin's photo (564 x 1008). `fibres` = parallel lines at the muscle's fibre angle.
    fileprivate struct OwnPart {
        let region: BodyRegion
        let path: Path
        let fibres: Path?
        let soft: Bool
        /// The traced points and fibre angle, kept so the v3 body fit can move every point (Dec 25).
        let pts: [CGPoint]?
        let fibre: Double?

        fileprivate init(region: BodyRegion, path: Path, fibres: Path?, soft: Bool) {
            self.region = region; self.path = path; self.fibres = fibres; self.soft = soft
            self.pts = nil; self.fibre = nil
        }

        /// The same muscle traced through moved points; fibres turn with the limb.
        func warped(_ newPts: [CGPoint], rotate: Double) -> OwnPart {
            OwnPart(region, newPts, fibre: fibre.map { $0 + rotate }, soft: soft)
        }

        /// The same shape moved by `t` (Z1 A body fit).
        func applying(_ t: CGAffineTransform) -> OwnPart {
            t.isIdentity ? self : OwnPart(region: region, path: path.applying(t), fibres: fibres?.applying(t), soft: soft)
        }

        init(_ region: BodyRegion, _ pts: [CGPoint], fibre: Double?, soft: Bool) {
            self.region = region
            self.soft = soft
            self.pts = pts
            self.fibre = fibre
            let path = BodyFigureView.smooth(pts)
            self.path = path
            if let fibre, !soft {
                let b = path.cgPath.boundingBoxOfPath
                let c = CGPoint(x: b.midX, y: b.midY)
                let r = max(b.width, b.height)
                let a = fibre * .pi / 180
                let d = CGPoint(x: cos(a), y: sin(a)), nrm = CGPoint(x: -sin(a), y: cos(a))
                var f = Path()
                var k = -r
                while k <= r {
                    let px = c.x + nrm.x * k, py = c.y + nrm.y * k
                    f.move(to: CGPoint(x: px - d.x * r, y: py - d.y * r))
                    f.addLine(to: CGPoint(x: px + d.x * r, y: py + d.y * r))
                    k += 4
                }
                self.fibres = f
            } else {
                self.fibres = nil
            }
        }

        init(region: BodyRegion, path: Path, soft: Bool) {
            self.region = region; self.path = path; self.fibres = nil; self.soft = soft
            self.pts = nil; self.fibre = nil
        }
    }

    /// Anatomical shapes drawn on Emin's photos (left side traced, right side mirrored about the
    /// sternum / spine). Abs are 4 blocks per side so the separation lines show; quads, glutes,
    /// hamstrings and calves keep the prototype's soft shapes (under the shorts / lower legs).
    private static let ownFront: [OwnPart] = [
        OwnPart(BodyRegion.chest, [CGPoint(x: 279, y: 242), CGPoint(x: 252, y: 229), CGPoint(x: 222, y: 226), CGPoint(x: 197, y: 235), CGPoint(x: 189, y: 256), CGPoint(x: 192, y: 285), CGPoint(x: 203, y: 314), CGPoint(x: 224, y: 331), CGPoint(x: 252, y: 334), CGPoint(x: 272, y: 326), CGPoint(x: 280, y: 304), CGPoint(x: 281, y: 270)], fibre: -22, soft: false),
        OwnPart(BodyRegion.chest, [CGPoint(x: 283, y: 270), CGPoint(x: 284, y: 304), CGPoint(x: 292, y: 326), CGPoint(x: 312, y: 334), CGPoint(x: 340, y: 331), CGPoint(x: 361, y: 314), CGPoint(x: 372, y: 285), CGPoint(x: 375, y: 256), CGPoint(x: 367, y: 235), CGPoint(x: 342, y: 226), CGPoint(x: 312, y: 229), CGPoint(x: 285, y: 242)], fibre: 202, soft: false),
        OwnPart(BodyRegion.frontDelts, [CGPoint(x: 197, y: 223), CGPoint(x: 173, y: 227), CGPoint(x: 155, y: 240), CGPoint(x: 146, y: 262), CGPoint(x: 144, y: 289), CGPoint(x: 150, y: 311), CGPoint(x: 162, y: 321), CGPoint(x: 177, y: 301), CGPoint(x: 187, y: 272), CGPoint(x: 192, y: 248)], fibre: 80, soft: false),
        OwnPart(BodyRegion.frontDelts, [CGPoint(x: 372, y: 248), CGPoint(x: 377, y: 272), CGPoint(x: 387, y: 301), CGPoint(x: 402, y: 321), CGPoint(x: 414, y: 311), CGPoint(x: 420, y: 289), CGPoint(x: 418, y: 262), CGPoint(x: 409, y: 240), CGPoint(x: 391, y: 227), CGPoint(x: 367, y: 223)], fibre: 100, soft: false),
        OwnPart(BodyRegion.biceps, [CGPoint(x: 152, y: 321), CGPoint(x: 171, y: 318), CGPoint(x: 187, y: 330), CGPoint(x: 192, y: 355), CGPoint(x: 188, y: 382), CGPoint(x: 178, y: 396), CGPoint(x: 160, y: 398), CGPoint(x: 146, y: 381), CGPoint(x: 143, y: 350)], fibre: 88, soft: false),
        OwnPart(BodyRegion.biceps, [CGPoint(x: 421, y: 350), CGPoint(x: 418, y: 381), CGPoint(x: 404, y: 398), CGPoint(x: 386, y: 396), CGPoint(x: 376, y: 382), CGPoint(x: 372, y: 355), CGPoint(x: 377, y: 330), CGPoint(x: 393, y: 318), CGPoint(x: 412, y: 321)], fibre: 92, soft: false),
        // Dec 25: brachioradialis / forearm re-traced from the elbow down the thumb side, inside the arm of the
        // render (was drawn beside the arm). Built in the forearm's own coordinates (bodyfit-sim/brachio.py).
        OwnPart(BodyRegion.forearms, [CGPoint(x: 145.2, y: 382.1), CGPoint(x: 136.2, y: 390.8), CGPoint(x: 132.3, y: 405.6), CGPoint(x: 129.1, y: 427.2), CGPoint(x: 130.1, y: 449.4), CGPoint(x: 132.4, y: 467.3), CGPoint(x: 134.7, y: 483), CGPoint(x: 141.7, y: 473), CGPoint(x: 150.4, y: 454.4), CGPoint(x: 159.9, y: 433.7), CGPoint(x: 163.8, y: 414.4), CGPoint(x: 159.9, y: 398.5)], fibre: 70, soft: false),
        OwnPart(BodyRegion.forearms, [CGPoint(x: 418.4, y: 382), CGPoint(x: 427.3, y: 390.7), CGPoint(x: 431.7, y: 405.5), CGPoint(x: 434.5, y: 427.1), CGPoint(x: 433.8, y: 449.3), CGPoint(x: 431.2, y: 467.2), CGPoint(x: 428.6, y: 483), CGPoint(x: 421.9, y: 472.9), CGPoint(x: 413.7, y: 454.2), CGPoint(x: 404.5, y: 433.5), CGPoint(x: 400.5, y: 414.2), CGPoint(x: 404.3, y: 398.3)], fibre: 110, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 257, y: 341), CGPoint(x: 279, y: 340), CGPoint(x: 280, y: 371), CGPoint(x: 256, y: 372)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 308, y: 372), CGPoint(x: 284, y: 371), CGPoint(x: 285, y: 340), CGPoint(x: 307, y: 341)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 256, y: 376), CGPoint(x: 280, y: 375), CGPoint(x: 280, y: 405), CGPoint(x: 255, y: 406)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 309, y: 406), CGPoint(x: 284, y: 405), CGPoint(x: 284, y: 375), CGPoint(x: 308, y: 376)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 255, y: 410), CGPoint(x: 280, y: 409), CGPoint(x: 280, y: 437), CGPoint(x: 256, y: 438)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 308, y: 438), CGPoint(x: 284, y: 437), CGPoint(x: 284, y: 409), CGPoint(x: 309, y: 410)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 257, y: 442), CGPoint(x: 280, y: 441), CGPoint(x: 280, y: 463), CGPoint(x: 262, y: 462)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 302, y: 462), CGPoint(x: 284, y: 463), CGPoint(x: 284, y: 441), CGPoint(x: 307, y: 442)], fibre: nil, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 204, y: 348), CGPoint(x: 240, y: 352), CGPoint(x: 250, y: 398), CGPoint(x: 251, y: 447), CGPoint(x: 228, y: 455), CGPoint(x: 208, y: 425), CGPoint(x: 199, y: 385)], fibre: -62, soft: false),
        OwnPart(BodyRegion.abs, [CGPoint(x: 365, y: 385), CGPoint(x: 356, y: 425), CGPoint(x: 336, y: 455), CGPoint(x: 313, y: 447), CGPoint(x: 314, y: 398), CGPoint(x: 324, y: 352), CGPoint(x: 360, y: 348)], fibre: 242, soft: false),
        OwnPart(BodyRegion.quads, [CGPoint(x: 192.7, y: 511.3), CGPoint(x: 218.3, y: 500.1), CGPoint(x: 256.4, y: 503.9), CGPoint(x: 276.3, y: 518.8), CGPoint(x: 273.4, y: 593.7), CGPoint(x: 263, y: 678), CGPoint(x: 246.8, y: 704.2), CGPoint(x: 218.3, y: 700.4), CGPoint(x: 204.1, y: 678), CGPoint(x: 190.8, y: 593.7)], fibre: nil, soft: true),
        OwnPart(BodyRegion.quads, [CGPoint(x: 375.1, y: 511.3), CGPoint(x: 349.4, y: 500.1), CGPoint(x: 311.4, y: 503.9), CGPoint(x: 291.5, y: 518.8), CGPoint(x: 294.4, y: 593.7), CGPoint(x: 304.8, y: 678), CGPoint(x: 320.9, y: 704.2), CGPoint(x: 349.4, y: 700.4), CGPoint(x: 363.7, y: 678), CGPoint(x: 377, y: 593.7)], fibre: nil, soft: true)
    ]

    private static let ownBack: [OwnPart] = [
        OwnPart(BodyRegion.back, [CGPoint(x: 262, y: 201), CGPoint(x: 236, y: 213), CGPoint(x: 196, y: 236), CGPoint(x: 226, y: 258), CGPoint(x: 254, y: 300), CGPoint(x: 283, y: 366), CGPoint(x: 312, y: 300), CGPoint(x: 340, y: 258), CGPoint(x: 370, y: 236), CGPoint(x: 330, y: 213), CGPoint(x: 304, y: 201)], fibre: nil, soft: false),
        OwnPart(BodyRegion.rearDelts, [CGPoint(x: 197, y: 235), CGPoint(x: 172, y: 240), CGPoint(x: 156, y: 254), CGPoint(x: 149, y: 279), CGPoint(x: 153, y: 301), CGPoint(x: 167, y: 301), CGPoint(x: 182, y: 281), CGPoint(x: 196, y: 262), CGPoint(x: 206, y: 248)], fibre: 70, soft: false),
        OwnPart(BodyRegion.rearDelts, [CGPoint(x: 360, y: 248), CGPoint(x: 370, y: 262), CGPoint(x: 384, y: 281), CGPoint(x: 399, y: 301), CGPoint(x: 413, y: 301), CGPoint(x: 417, y: 279), CGPoint(x: 410, y: 254), CGPoint(x: 394, y: 240), CGPoint(x: 369, y: 235)], fibre: 110, soft: false),
        OwnPart(BodyRegion.triceps, [CGPoint(x: 150, y: 302), CGPoint(x: 169, y: 297), CGPoint(x: 190, y: 307), CGPoint(x: 196, y: 331), CGPoint(x: 192, y: 370), CGPoint(x: 178, y: 396), CGPoint(x: 158, y: 400), CGPoint(x: 142, y: 381), CGPoint(x: 136, y: 340)], fibre: 88, soft: false),
        OwnPart(BodyRegion.triceps, [CGPoint(x: 430, y: 340), CGPoint(x: 424, y: 381), CGPoint(x: 408, y: 400), CGPoint(x: 388, y: 396), CGPoint(x: 374, y: 370), CGPoint(x: 370, y: 331), CGPoint(x: 376, y: 307), CGPoint(x: 397, y: 297), CGPoint(x: 416, y: 302)], fibre: 92, soft: false),
        // Dec 25: back forearm re-traced inside the arm of the back render (36% of it was beside the arm).
        OwnPart(BodyRegion.forearms, [CGPoint(x: 154, y: 388.6), CGPoint(x: 142.6, y: 394.9), CGPoint(x: 137.4, y: 408.5), CGPoint(x: 134.9, y: 430.1), CGPoint(x: 135.6, y: 452.1), CGPoint(x: 138.2, y: 472.1), CGPoint(x: 141.8, y: 490.1), CGPoint(x: 149, y: 488.8), CGPoint(x: 156.5, y: 474.3), CGPoint(x: 165.7, y: 451.3), CGPoint(x: 170.8, y: 425.6), CGPoint(x: 168.8, y: 403.5)], fibre: 75, soft: false),
        OwnPart(BodyRegion.forearms, [CGPoint(x: 409.2, y: 388.4), CGPoint(x: 420.6, y: 394.5), CGPoint(x: 425.7, y: 408.1), CGPoint(x: 428.5, y: 429.8), CGPoint(x: 428.3, y: 451.8), CGPoint(x: 426, y: 471.9), CGPoint(x: 422.6, y: 490), CGPoint(x: 415.4, y: 488.8), CGPoint(x: 407.8, y: 474.5), CGPoint(x: 397.9, y: 451.6), CGPoint(x: 392.2, y: 426), CGPoint(x: 394.1, y: 403.7)], fibre: 105, soft: false),
        OwnPart(BodyRegion.back, [CGPoint(x: 206, y: 290), CGPoint(x: 240, y: 281), CGPoint(x: 262, y: 314), CGPoint(x: 271, y: 358), CGPoint(x: 267, y: 408), CGPoint(x: 251, y: 432), CGPoint(x: 226, y: 421), CGPoint(x: 211, y: 386), CGPoint(x: 203, y: 340)], fibre: 55, soft: false),
        OwnPart(BodyRegion.back, [CGPoint(x: 363, y: 340), CGPoint(x: 355, y: 386), CGPoint(x: 340, y: 421), CGPoint(x: 315, y: 432), CGPoint(x: 299, y: 408), CGPoint(x: 295, y: 358), CGPoint(x: 304, y: 314), CGPoint(x: 326, y: 281), CGPoint(x: 360, y: 290)], fibre: 125, soft: false),
        OwnPart(BodyRegion.lowerBack, [CGPoint(x: 262, y: 372), CGPoint(x: 279, y: 374), CGPoint(x: 280, y: 456), CGPoint(x: 259, y: 456), CGPoint(x: 256, y: 412)], fibre: 90, soft: false),
        OwnPart(BodyRegion.lowerBack, [CGPoint(x: 310, y: 412), CGPoint(x: 307, y: 456), CGPoint(x: 286, y: 456), CGPoint(x: 287, y: 374), CGPoint(x: 304, y: 372)], fibre: 90, soft: false),
        OwnPart(BodyRegion.glutes, [CGPoint(x: 208.9, y: 463.1), CGPoint(x: 246.8, y: 447.3), CGPoint(x: 278.2, y: 465.9), CGPoint(x: 282, y: 514.4), CGPoint(x: 275.4, y: 547), CGPoint(x: 246.8, y: 556.3), CGPoint(x: 218.3, y: 547), CGPoint(x: 204.1, y: 514.4)], fibre: nil, soft: true),
        OwnPart(BodyRegion.glutes, [CGPoint(x: 355.1, y: 463.1), CGPoint(x: 317.1, y: 447.3), CGPoint(x: 285.8, y: 465.9), CGPoint(x: 282, y: 514.4), CGPoint(x: 288.6, y: 547), CGPoint(x: 317.1, y: 556.3), CGPoint(x: 345.6, y: 547), CGPoint(x: 359.9, y: 514.4)], fibre: nil, soft: true),
        OwnPart(BodyRegion.hamstrings, [CGPoint(x: 206.9, y: 559.1), CGPoint(x: 272.5, y: 559.1), CGPoint(x: 272.5, y: 626.2), CGPoint(x: 263, y: 700.8), CGPoint(x: 234.5, y: 708.2), CGPoint(x: 211.7, y: 689.6), CGPoint(x: 202.2, y: 618.7)], fibre: nil, soft: true),
        OwnPart(BodyRegion.hamstrings, [CGPoint(x: 357.1, y: 559.1), CGPoint(x: 291.5, y: 559.1), CGPoint(x: 291.5, y: 626.2), CGPoint(x: 301, y: 700.8), CGPoint(x: 329.5, y: 708.2), CGPoint(x: 352.3, y: 689.6), CGPoint(x: 361.8, y: 618.7)], fibre: nil, soft: true),
        OwnPart(BodyRegion.calves, [CGPoint(x: 200.3, y: 711.9), CGPoint(x: 227.8, y: 702.6), CGPoint(x: 259.2, y: 711.9), CGPoint(x: 263, y: 770.7), CGPoint(x: 249.7, y: 814.5), CGPoint(x: 223.1, y: 820.1), CGPoint(x: 202.2, y: 789.3), CGPoint(x: 194.6, y: 749.2)], fibre: nil, soft: true),
        OwnPart(BodyRegion.calves, [CGPoint(x: 363.7, y: 711.9), CGPoint(x: 336.1, y: 702.6), CGPoint(x: 304.8, y: 711.9), CGPoint(x: 301, y: 770.7), CGPoint(x: 314.3, y: 814.5), CGPoint(x: 340.9, y: 820.1), CGPoint(x: 361.8, y: 789.3), CGPoint(x: 369.4, y: 749.2)], fibre: nil, soft: true)
    ]

    /// The muscle shapes for this side. The neck has no anatomical shape yet, so it keeps the app's own, drawn soft.
    private var ownShapes: [OwnPart] {
        let base: [OwnPart]
        if isFront {
            base = Self.ownFront + [OwnPart(region: .neck, path: fitted(neckFront, to: CGRect(x: 258, y: 198, width: 48, height: 24)), soft: true)]
        } else {
            base = Self.ownBack + [OwnPart(region: .neck, path: fitted(neckBack, to: CGRect(x: 260, y: 194, width: 44, height: 20)), soft: true)]
        }
        // Backlog Z1 A: fit each shape to this person's picture. The wizard's preview (ownImage) has no
        // joints yet, so it keeps the drawn shapes; the saved picture gets fitted.
        // Dec 25 v3 (Emin: "do not fix for only me but for everybody … my wife … or any fat person"): every
        // point of every shape is moved to the same spot on this person's limb or torso — same distance
        // down it, same fraction across it — measured along its whole length in both pictures.
        // One path for every screen that shows the own picture (Home, Fatigue, Library, Progress, sheets).
        guard ownImage == nil, let tag = BodyFit.shared.fitTag(front: isFront) else { return base }
        if let hit = Self.fitCache[tag] { return hit }
        let fit = BodyFit.shared
        let out: [OwnPart] = base.map { part in
            let b = part.path.cgPath.boundingBoxOfPath
            let side = b.midX < BodyArt.ownSize.width / 2 ? "l" : "r"
            guard let pts = part.pts else {   // the neck: moved with the shoulder line, as before
                return part.applying(fit.transform(region: part.region, center: CGPoint(x: b.midX, y: b.midY), front: isFront))
            }
            return part.warped(pts.map { fit.warp($0, region: part.region, side: side, front: isFront) },
                               rotate: fit.rotation(region: part.region, side: side, front: isFront))
        }
        if Self.fitCache.count > 8 { Self.fitCache.removeAll() }
        Self.fitCache[tag] = out
        return out
    }

    /// Fitted shapes per picture side and fit version (the animated figures redraw 30 times a second).
    fileprivate static var fitCache: [String: [OwnPart]] = [:]

    /// Same idea as `hitRegion`, on the own render. Small regions are checked first.
    private func ownHitRegion(at pt: CGPoint) -> BodyRegion? {
        let order: [BodyRegion] = isFront
            ? [.neck, .forearms, .biceps, .frontDelts, .chest, .abs, .quads]
            : [.neck, .forearms, .rearDelts, .triceps, .lowerBack, .glutes, .hamstrings, .calves, .back]
        let parts = ownShapes
        for region in order where parts.contains(where: { $0.region == region && $0.path.contains(pt) }) {
            return region
        }
        return nil
    }

    /// Which muscle region contains this point (400x850 artwork space). Small regions are checked first.
    private func hitRegion(at pt: CGPoint) -> BodyRegion? {
        let list: [(BodyRegion, [Path])] = isFront
            ? [(.neck, [neckFront]), (.forearms, [forearmL, forearmR]), (.biceps, [fBicL, fBicR]), (.frontDelts, [fDeltL, fDeltR, fTrapL, fTrapR]),
               (.chest, [fPecL, fPecR]), (.abs, [fAbsU, fAbsM, fAbsLo, fOblL, fOblR]), (.quads, [fQuadL, fQuadR, fVLL, fVLR])]
            : [(.neck, [neckBack]), (.forearms, [forearmL, forearmR]), (.rearDelts, [bDeltL, bDeltR]), (.triceps, [bTriL, bTriR]),
               (.lowerBack, [bLowerBack]), (.glutes, [bGluteL, bGluteR]), (.hamstrings, [bHamL, bHamR]),
               (.calves, [bCalfL, bCalfR]), (.back, [bTrap, bLatL, bLatR])]
        for (region, paths) in list where paths.contains(where: { $0.contains(pt) }) { return region }
        return nil
    }

    // Forearms sit in the same place on both views.
    private func forearm(mirrored: Bool) -> Path {
        let pts: [(CGFloat, CGFloat)] = [(103, 244), (118, 246), (116, 290), (111, 346), (95, 345), (92, 300), (95, 268)]
        var p = Path()
        for (i, pt) in pts.enumerated() {
            let point = CGPoint(x: mirrored ? 400 - pt.0 : pt.0, y: pt.1)
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        p.closeSubpath()
        return p
    }
    private var forearmL: Path { forearm(mirrored: false) }
    private var forearmR: Path { forearm(mirrored: true) }
    private var neckFront: Path {
        var p = Path()
        p.move(to: CGPoint(x: 185, y: 76)); p.addLine(to: CGPoint(x: 215, y: 76))
        p.addLine(to: CGPoint(x: 216, y: 104)); p.addLine(to: CGPoint(x: 184, y: 104))
        p.closeSubpath(); return p
    }
    private var neckBack: Path {
        var p = Path()
        p.move(to: CGPoint(x: 186, y: 76)); p.addLine(to: CGPoint(x: 214, y: 76))
        p.addLine(to: CGPoint(x: 215, y: 90)); p.addLine(to: CGPoint(x: 200, y: 84))
        p.addLine(to: CGPoint(x: 185, y: 90))
        p.closeSubpath(); return p
    }
    private var bLowerBack: Path {
        var p = Path()
        p.move(to: CGPoint(x: 186, y: 250))
        p.addLine(to: CGPoint(x: 214, y: 250))
        p.addLine(to: CGPoint(x: 222, y: 290))
        p.addLine(to: CGPoint(x: 178, y: 290))
        p.closeSubpath()
        return p
    }

    // MARK: - Front overlay regions (400x850 coordinate space matching SVG)

    private var fTrapL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 182, y: 100))
        p.addCurve(to: CGPoint(x: 138, y: 112), control1: CGPoint(x: 175, y: 97), control2: CGPoint(x: 155, y: 102))
        p.addLine(to: CGPoint(x: 150, y: 124))
        p.addCurve(to: CGPoint(x: 185, y: 107), control1: CGPoint(x: 162, y: 116), control2: CGPoint(x: 175, y: 110))
        p.closeSubpath(); return p
    }
    private var fTrapR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 218, y: 100))
        p.addCurve(to: CGPoint(x: 262, y: 112), control1: CGPoint(x: 225, y: 97), control2: CGPoint(x: 245, y: 102))
        p.addLine(to: CGPoint(x: 250, y: 124))
        p.addCurve(to: CGPoint(x: 215, y: 107), control1: CGPoint(x: 238, y: 116), control2: CGPoint(x: 225, y: 110))
        p.closeSubpath(); return p
    }
    private var fDeltL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 150, y: 112))
        p.addCurve(to: CGPoint(x: 115, y: 118), control1: CGPoint(x: 138, y: 106), control2: CGPoint(x: 122, y: 108))
        p.addCurve(to: CGPoint(x: 112, y: 168), control1: CGPoint(x: 108, y: 130), control2: CGPoint(x: 106, y: 148))
        p.addCurve(to: CGPoint(x: 138, y: 135), control1: CGPoint(x: 118, y: 160), control2: CGPoint(x: 128, y: 146))
        p.addCurve(to: CGPoint(x: 150, y: 112), control1: CGPoint(x: 146, y: 126), control2: CGPoint(x: 153, y: 120))
        p.closeSubpath(); return p
    }
    private var fDeltR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 250, y: 112))
        p.addCurve(to: CGPoint(x: 285, y: 118), control1: CGPoint(x: 262, y: 106), control2: CGPoint(x: 278, y: 108))
        p.addCurve(to: CGPoint(x: 288, y: 168), control1: CGPoint(x: 292, y: 130), control2: CGPoint(x: 294, y: 148))
        p.addCurve(to: CGPoint(x: 262, y: 135), control1: CGPoint(x: 282, y: 160), control2: CGPoint(x: 272, y: 146))
        p.addCurve(to: CGPoint(x: 250, y: 112), control1: CGPoint(x: 254, y: 126), control2: CGPoint(x: 247, y: 120))
        p.closeSubpath(); return p
    }
    private var fPecL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 152, y: 118))
        p.addCurve(to: CGPoint(x: 198, y: 116), control1: CGPoint(x: 162, y: 113), control2: CGPoint(x: 184, y: 110))
        p.addCurve(to: CGPoint(x: 190, y: 158), control1: CGPoint(x: 198, y: 128), control2: CGPoint(x: 196, y: 144))
        p.addCurve(to: CGPoint(x: 146, y: 148), control1: CGPoint(x: 178, y: 162), control2: CGPoint(x: 158, y: 158))
        p.addCurve(to: CGPoint(x: 140, y: 120), control1: CGPoint(x: 138, y: 140), control2: CGPoint(x: 136, y: 130))
        p.closeSubpath(); return p
    }
    private var fPecR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 248, y: 118))
        p.addCurve(to: CGPoint(x: 202, y: 116), control1: CGPoint(x: 238, y: 113), control2: CGPoint(x: 216, y: 110))
        p.addCurve(to: CGPoint(x: 210, y: 158), control1: CGPoint(x: 202, y: 128), control2: CGPoint(x: 204, y: 144))
        p.addCurve(to: CGPoint(x: 254, y: 148), control1: CGPoint(x: 222, y: 162), control2: CGPoint(x: 242, y: 158))
        p.addCurve(to: CGPoint(x: 260, y: 120), control1: CGPoint(x: 262, y: 140), control2: CGPoint(x: 264, y: 130))
        p.closeSubpath(); return p
    }
    private var fBicL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 115, y: 168))
        p.addCurve(to: CGPoint(x: 102, y: 192), control1: CGPoint(x: 112, y: 172), control2: CGPoint(x: 106, y: 180))
        p.addCurve(to: CGPoint(x: 102, y: 245), control1: CGPoint(x: 98, y: 208), control2: CGPoint(x: 98, y: 228))
        p.addCurve(to: CGPoint(x: 118, y: 242), control1: CGPoint(x: 107, y: 250), control2: CGPoint(x: 114, y: 248))
        p.addCurve(to: CGPoint(x: 128, y: 192), control1: CGPoint(x: 126, y: 226), control2: CGPoint(x: 128, y: 208))
        p.addCurve(to: CGPoint(x: 115, y: 168), control1: CGPoint(x: 128, y: 178), control2: CGPoint(x: 122, y: 170))
        p.closeSubpath(); return p
    }
    private var fBicR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 285, y: 168))
        p.addCurve(to: CGPoint(x: 298, y: 192), control1: CGPoint(x: 288, y: 172), control2: CGPoint(x: 294, y: 180))
        p.addCurve(to: CGPoint(x: 298, y: 245), control1: CGPoint(x: 302, y: 208), control2: CGPoint(x: 302, y: 228))
        p.addCurve(to: CGPoint(x: 282, y: 242), control1: CGPoint(x: 293, y: 250), control2: CGPoint(x: 286, y: 248))
        p.addCurve(to: CGPoint(x: 272, y: 192), control1: CGPoint(x: 274, y: 226), control2: CGPoint(x: 272, y: 208))
        p.addCurve(to: CGPoint(x: 285, y: 168), control1: CGPoint(x: 272, y: 178), control2: CGPoint(x: 278, y: 170))
        p.closeSubpath(); return p
    }
    private var fAbsU: Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 188, y: 158, width: 24, height: 28), cornerSize: CGSize(width: 4, height: 4))
        return p
    }
    private var fAbsM: Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 188, y: 186, width: 24, height: 27), cornerSize: CGSize(width: 4, height: 4))
        return p
    }
    private var fAbsLo: Path {
        var p = Path()
        p.addRoundedRect(in: CGRect(x: 188, y: 213, width: 24, height: 38), cornerSize: CGSize(width: 4, height: 4))
        return p
    }
    private var fOblL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 186, y: 162))
        p.addCurve(to: CGPoint(x: 155, y: 178), control1: CGPoint(x: 180, y: 164), control2: CGPoint(x: 168, y: 170))
        p.addCurve(to: CGPoint(x: 152, y: 235), control1: CGPoint(x: 152, y: 195), control2: CGPoint(x: 150, y: 215))
        p.addCurve(to: CGPoint(x: 185, y: 255), control1: CGPoint(x: 158, y: 248), control2: CGPoint(x: 170, y: 255))
        p.addLine(to: CGPoint(x: 186, y: 162))
        p.closeSubpath(); return p
    }
    private var fOblR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 214, y: 162))
        p.addCurve(to: CGPoint(x: 245, y: 178), control1: CGPoint(x: 220, y: 164), control2: CGPoint(x: 232, y: 170))
        p.addCurve(to: CGPoint(x: 248, y: 235), control1: CGPoint(x: 248, y: 195), control2: CGPoint(x: 250, y: 215))
        p.addCurve(to: CGPoint(x: 215, y: 255), control1: CGPoint(x: 242, y: 248), control2: CGPoint(x: 230, y: 255))
        p.addLine(to: CGPoint(x: 214, y: 162))
        p.closeSubpath(); return p
    }
    private var fQuadL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 175, y: 278))
        p.addCurve(to: CGPoint(x: 163, y: 325), control1: CGPoint(x: 170, y: 285), control2: CGPoint(x: 166, y: 300))
        p.addCurve(to: CGPoint(x: 160, y: 415), control1: CGPoint(x: 160, y: 355), control2: CGPoint(x: 158, y: 385))
        p.addCurve(to: CGPoint(x: 176, y: 425), control1: CGPoint(x: 162, y: 425), control2: CGPoint(x: 168, y: 430))
        p.addCurve(to: CGPoint(x: 184, y: 370), control1: CGPoint(x: 180, y: 415), control2: CGPoint(x: 183, y: 395))
        p.addCurve(to: CGPoint(x: 175, y: 278), control1: CGPoint(x: 185, y: 340), control2: CGPoint(x: 182, y: 286))
        p.closeSubpath(); return p
    }
    private var fQuadR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 225, y: 278))
        p.addCurve(to: CGPoint(x: 237, y: 325), control1: CGPoint(x: 230, y: 285), control2: CGPoint(x: 234, y: 300))
        p.addCurve(to: CGPoint(x: 240, y: 415), control1: CGPoint(x: 240, y: 355), control2: CGPoint(x: 242, y: 385))
        p.addCurve(to: CGPoint(x: 224, y: 425), control1: CGPoint(x: 238, y: 425), control2: CGPoint(x: 232, y: 430))
        p.addCurve(to: CGPoint(x: 216, y: 370), control1: CGPoint(x: 220, y: 415), control2: CGPoint(x: 217, y: 395))
        p.addCurve(to: CGPoint(x: 225, y: 278), control1: CGPoint(x: 215, y: 340), control2: CGPoint(x: 218, y: 286))
        p.closeSubpath(); return p
    }
    private var fVLL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 166, y: 274))
        p.addCurve(to: CGPoint(x: 148, y: 322), control1: CGPoint(x: 160, y: 282), control2: CGPoint(x: 153, y: 298))
        p.addCurve(to: CGPoint(x: 146, y: 410), control1: CGPoint(x: 144, y: 350), control2: CGPoint(x: 142, y: 380))
        p.addCurve(to: CGPoint(x: 160, y: 415), control1: CGPoint(x: 150, y: 420), control2: CGPoint(x: 156, y: 423))
        p.addCurve(to: CGPoint(x: 163, y: 325), control1: CGPoint(x: 158, y: 385), control2: CGPoint(x: 160, y: 355))
        p.addCurve(to: CGPoint(x: 175, y: 278), control1: CGPoint(x: 166, y: 300), control2: CGPoint(x: 170, y: 285))
        p.addCurve(to: CGPoint(x: 166, y: 274), control1: CGPoint(x: 170, y: 274), control2: CGPoint(x: 168, y: 272))
        p.closeSubpath(); return p
    }
    private var fVLR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 234, y: 274))
        p.addCurve(to: CGPoint(x: 252, y: 322), control1: CGPoint(x: 240, y: 282), control2: CGPoint(x: 247, y: 298))
        p.addCurve(to: CGPoint(x: 254, y: 410), control1: CGPoint(x: 256, y: 350), control2: CGPoint(x: 258, y: 380))
        p.addCurve(to: CGPoint(x: 240, y: 415), control1: CGPoint(x: 250, y: 420), control2: CGPoint(x: 244, y: 423))
        p.addCurve(to: CGPoint(x: 237, y: 325), control1: CGPoint(x: 242, y: 385), control2: CGPoint(x: 240, y: 355))
        p.addCurve(to: CGPoint(x: 225, y: 278), control1: CGPoint(x: 234, y: 300), control2: CGPoint(x: 230, y: 285))
        p.addCurve(to: CGPoint(x: 234, y: 274), control1: CGPoint(x: 230, y: 274), control2: CGPoint(x: 232, y: 272))
        p.closeSubpath(); return p
    }

    // MARK: - Back overlay regions (400x850 coordinate space matching SVG)

    private var bTrap: Path {
        var p = Path()
        p.move(to: CGPoint(x: 200, y: 85))
        p.addCurve(to: CGPoint(x: 138, y: 112), control1: CGPoint(x: 185, y: 90), control2: CGPoint(x: 155, y: 100))
        p.addCurve(to: CGPoint(x: 165, y: 124), control1: CGPoint(x: 145, y: 118), control2: CGPoint(x: 155, y: 122))
        p.addCurve(to: CGPoint(x: 200, y: 155), control1: CGPoint(x: 175, y: 130), control2: CGPoint(x: 190, y: 142))
        p.addCurve(to: CGPoint(x: 235, y: 124), control1: CGPoint(x: 210, y: 142), control2: CGPoint(x: 225, y: 130))
        p.addCurve(to: CGPoint(x: 262, y: 112), control1: CGPoint(x: 245, y: 122), control2: CGPoint(x: 255, y: 118))
        p.addCurve(to: CGPoint(x: 200, y: 85), control1: CGPoint(x: 245, y: 100), control2: CGPoint(x: 215, y: 90))
        p.closeSubpath(); return p
    }
    private var bDeltL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 148, y: 112))
        p.addCurve(to: CGPoint(x: 113, y: 118), control1: CGPoint(x: 136, y: 106), control2: CGPoint(x: 120, y: 108))
        p.addCurve(to: CGPoint(x: 110, y: 168), control1: CGPoint(x: 106, y: 130), control2: CGPoint(x: 104, y: 148))
        p.addCurve(to: CGPoint(x: 136, y: 135), control1: CGPoint(x: 116, y: 160), control2: CGPoint(x: 126, y: 146))
        p.addCurve(to: CGPoint(x: 148, y: 112), control1: CGPoint(x: 144, y: 126), control2: CGPoint(x: 151, y: 120))
        p.closeSubpath(); return p
    }
    private var bDeltR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 252, y: 112))
        p.addCurve(to: CGPoint(x: 287, y: 118), control1: CGPoint(x: 264, y: 106), control2: CGPoint(x: 280, y: 108))
        p.addCurve(to: CGPoint(x: 290, y: 168), control1: CGPoint(x: 294, y: 130), control2: CGPoint(x: 296, y: 148))
        p.addCurve(to: CGPoint(x: 264, y: 135), control1: CGPoint(x: 284, y: 160), control2: CGPoint(x: 274, y: 146))
        p.addCurve(to: CGPoint(x: 252, y: 112), control1: CGPoint(x: 256, y: 126), control2: CGPoint(x: 249, y: 120))
        p.closeSubpath(); return p
    }
    private var bLatL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 172, y: 148))
        p.addCurve(to: CGPoint(x: 158, y: 182), control1: CGPoint(x: 168, y: 155), control2: CGPoint(x: 162, y: 168))
        p.addCurve(to: CGPoint(x: 152, y: 235), control1: CGPoint(x: 154, y: 200), control2: CGPoint(x: 150, y: 218))
        p.addCurve(to: CGPoint(x: 188, y: 262), control1: CGPoint(x: 158, y: 248), control2: CGPoint(x: 172, y: 260))
        p.addCurve(to: CGPoint(x: 200, y: 158), control1: CGPoint(x: 192, y: 230), control2: CGPoint(x: 196, y: 190))
        p.addCurve(to: CGPoint(x: 172, y: 148), control1: CGPoint(x: 192, y: 150), control2: CGPoint(x: 180, y: 145))
        p.closeSubpath(); return p
    }
    private var bLatR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 228, y: 148))
        p.addCurve(to: CGPoint(x: 242, y: 182), control1: CGPoint(x: 232, y: 155), control2: CGPoint(x: 238, y: 168))
        p.addCurve(to: CGPoint(x: 248, y: 235), control1: CGPoint(x: 246, y: 200), control2: CGPoint(x: 250, y: 218))
        p.addCurve(to: CGPoint(x: 212, y: 262), control1: CGPoint(x: 242, y: 248), control2: CGPoint(x: 228, y: 260))
        p.addCurve(to: CGPoint(x: 200, y: 158), control1: CGPoint(x: 208, y: 230), control2: CGPoint(x: 204, y: 190))
        p.addCurve(to: CGPoint(x: 228, y: 148), control1: CGPoint(x: 208, y: 150), control2: CGPoint(x: 220, y: 145))
        p.closeSubpath(); return p
    }
    private var bTriL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 113, y: 168))
        p.addCurve(to: CGPoint(x: 102, y: 192), control1: CGPoint(x: 110, y: 172), control2: CGPoint(x: 104, y: 180))
        p.addCurve(to: CGPoint(x: 102, y: 245), control1: CGPoint(x: 100, y: 208), control2: CGPoint(x: 98, y: 228))
        p.addCurve(to: CGPoint(x: 118, y: 242), control1: CGPoint(x: 107, y: 250), control2: CGPoint(x: 114, y: 248))
        p.addCurve(to: CGPoint(x: 126, y: 190), control1: CGPoint(x: 124, y: 226), control2: CGPoint(x: 126, y: 206))
        p.addCurve(to: CGPoint(x: 113, y: 168), control1: CGPoint(x: 126, y: 178), control2: CGPoint(x: 122, y: 170))
        p.closeSubpath(); return p
    }
    private var bTriR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 287, y: 168))
        p.addCurve(to: CGPoint(x: 298, y: 192), control1: CGPoint(x: 290, y: 172), control2: CGPoint(x: 296, y: 180))
        p.addCurve(to: CGPoint(x: 298, y: 245), control1: CGPoint(x: 300, y: 208), control2: CGPoint(x: 302, y: 228))
        p.addCurve(to: CGPoint(x: 282, y: 242), control1: CGPoint(x: 293, y: 250), control2: CGPoint(x: 286, y: 248))
        p.addCurve(to: CGPoint(x: 274, y: 190), control1: CGPoint(x: 276, y: 226), control2: CGPoint(x: 274, y: 206))
        p.addCurve(to: CGPoint(x: 287, y: 168), control1: CGPoint(x: 274, y: 178), control2: CGPoint(x: 278, y: 170))
        p.closeSubpath(); return p
    }
    private var bGluteL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 178, y: 285))
        p.addCurve(to: CGPoint(x: 148, y: 310), control1: CGPoint(x: 170, y: 290), control2: CGPoint(x: 155, y: 298))
        p.addCurve(to: CGPoint(x: 145, y: 360), control1: CGPoint(x: 142, y: 325), control2: CGPoint(x: 140, y: 345))
        p.addCurve(to: CGPoint(x: 178, y: 372), control1: CGPoint(x: 152, y: 370), control2: CGPoint(x: 165, y: 375))
        p.addCurve(to: CGPoint(x: 198, y: 345), control1: CGPoint(x: 188, y: 368), control2: CGPoint(x: 195, y: 358))
        p.addCurve(to: CGPoint(x: 200, y: 300), control1: CGPoint(x: 200, y: 332), control2: CGPoint(x: 200, y: 315))
        p.addCurve(to: CGPoint(x: 178, y: 285), control1: CGPoint(x: 195, y: 292), control2: CGPoint(x: 188, y: 288))
        p.closeSubpath(); return p
    }
    private var bGluteR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 222, y: 285))
        p.addCurve(to: CGPoint(x: 252, y: 310), control1: CGPoint(x: 230, y: 290), control2: CGPoint(x: 245, y: 298))
        p.addCurve(to: CGPoint(x: 255, y: 360), control1: CGPoint(x: 258, y: 325), control2: CGPoint(x: 260, y: 345))
        p.addCurve(to: CGPoint(x: 222, y: 372), control1: CGPoint(x: 248, y: 370), control2: CGPoint(x: 235, y: 375))
        p.addCurve(to: CGPoint(x: 202, y: 345), control1: CGPoint(x: 212, y: 368), control2: CGPoint(x: 205, y: 358))
        p.addCurve(to: CGPoint(x: 200, y: 300), control1: CGPoint(x: 200, y: 332), control2: CGPoint(x: 200, y: 315))
        p.addCurve(to: CGPoint(x: 222, y: 285), control1: CGPoint(x: 205, y: 292), control2: CGPoint(x: 212, y: 288))
        p.closeSubpath(); return p
    }
    private var bHamL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 155, y: 372))
        p.addCurve(to: CGPoint(x: 142, y: 410), control1: CGPoint(x: 150, y: 378), control2: CGPoint(x: 145, y: 390))
        p.addCurve(to: CGPoint(x: 140, y: 495), control1: CGPoint(x: 138, y: 435), control2: CGPoint(x: 136, y: 465))
        p.addCurve(to: CGPoint(x: 184, y: 498), control1: CGPoint(x: 144, y: 510), control2: CGPoint(x: 180, y: 512))
        p.addCurve(to: CGPoint(x: 186, y: 415), control1: CGPoint(x: 188, y: 470), control2: CGPoint(x: 188, y: 440))
        p.addCurve(to: CGPoint(x: 175, y: 375), control1: CGPoint(x: 184, y: 395), control2: CGPoint(x: 180, y: 382))
        p.addCurve(to: CGPoint(x: 155, y: 372), control1: CGPoint(x: 170, y: 374), control2: CGPoint(x: 160, y: 372))
        p.closeSubpath(); return p
    }
    private var bHamR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 245, y: 372))
        p.addCurve(to: CGPoint(x: 258, y: 410), control1: CGPoint(x: 250, y: 378), control2: CGPoint(x: 255, y: 390))
        p.addCurve(to: CGPoint(x: 260, y: 495), control1: CGPoint(x: 262, y: 435), control2: CGPoint(x: 264, y: 465))
        p.addCurve(to: CGPoint(x: 216, y: 498), control1: CGPoint(x: 256, y: 510), control2: CGPoint(x: 220, y: 512))
        p.addCurve(to: CGPoint(x: 214, y: 415), control1: CGPoint(x: 212, y: 470), control2: CGPoint(x: 212, y: 440))
        p.addCurve(to: CGPoint(x: 225, y: 375), control1: CGPoint(x: 216, y: 395), control2: CGPoint(x: 220, y: 382))
        p.addCurve(to: CGPoint(x: 245, y: 372), control1: CGPoint(x: 230, y: 374), control2: CGPoint(x: 240, y: 372))
        p.closeSubpath(); return p
    }
    private var bCalfL: Path {
        var p = Path()
        p.move(to: CGPoint(x: 152, y: 525))
        p.addCurve(to: CGPoint(x: 142, y: 572), control1: CGPoint(x: 148, y: 535), control2: CGPoint(x: 144, y: 552))
        p.addCurve(to: CGPoint(x: 146, y: 635), control1: CGPoint(x: 140, y: 595), control2: CGPoint(x: 142, y: 618))
        p.addCurve(to: CGPoint(x: 162, y: 640), control1: CGPoint(x: 150, y: 642), control2: CGPoint(x: 156, y: 644))
        p.addCurve(to: CGPoint(x: 168, y: 588), control1: CGPoint(x: 166, y: 630), control2: CGPoint(x: 168, y: 610))
        p.addCurve(to: CGPoint(x: 164, y: 532), control1: CGPoint(x: 168, y: 565), control2: CGPoint(x: 166, y: 545))
        p.addCurve(to: CGPoint(x: 152, y: 525), control1: CGPoint(x: 162, y: 528), control2: CGPoint(x: 158, y: 524))
        p.closeSubpath(); return p
    }
    private var bCalfR: Path {
        var p = Path()
        p.move(to: CGPoint(x: 248, y: 525))
        p.addCurve(to: CGPoint(x: 258, y: 572), control1: CGPoint(x: 252, y: 535), control2: CGPoint(x: 256, y: 552))
        p.addCurve(to: CGPoint(x: 254, y: 635), control1: CGPoint(x: 260, y: 595), control2: CGPoint(x: 258, y: 618))
        p.addCurve(to: CGPoint(x: 238, y: 640), control1: CGPoint(x: 250, y: 642), control2: CGPoint(x: 244, y: 644))
        p.addCurve(to: CGPoint(x: 232, y: 588), control1: CGPoint(x: 234, y: 630), control2: CGPoint(x: 232, y: 610))
        p.addCurve(to: CGPoint(x: 236, y: 532), control1: CGPoint(x: 232, y: 565), control2: CGPoint(x: 234, y: 545))
        p.addCurve(to: CGPoint(x: 248, y: 525), control1: CGPoint(x: 238, y: 528), control2: CGPoint(x: 242, y: 524))
        p.closeSubpath(); return p
    }


}
