import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

// MARK: - Body Heatmap

struct BodyHeatmapCard: View {
    let session: TrainingSession

    var body: some View {
        let sets = MuscleWork.sets(for: session)
        let regionColors = MuscleWork.colors(sets)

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
                }

                // Figures are sized to fit the card (2 x 160pt + gap overflowed 390pt
                // phones once card + screen padding were subtracted).
                HStack(spacing: 20) {
                    Spacer(minLength: 0)
                    VStack(spacing: 4) {
                        BodyFigureView(isFront: true, regionColors: regionColors, fillOpacity: 0.6, height: 300)
                        Text("Front view").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    VStack(spacing: 4) {
                        BodyFigureView(isFront: false, regionColors: regionColors, fillOpacity: 0.6, height: 300)
                        Text("Back view").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    }
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity)

                FlowLayout(spacing: 10) {
                    ForEach(sets.sorted { $0.value > $1.value }, id: \.key) { region, value in
                        HStack(spacing: 4) {
                            Circle().fill(regionColors[region] ?? .gray).frame(width: 8, height: 8)
                            Text(verbatim: "\(Tr.t(region == .back ? "Back muscles" : region.displayName)) \(value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value))")
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                }
                Text("Numbers are sets; helper muscles count half.")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .payaCard(padding: 14)
        }
    }
}

/// Same anatomy figure with a slow "breathing" glow on the highlighted muscles,
/// so the working muscles read at a glance. Falls back to a still highlight when
/// Reduce Motion is on.
struct AnimatedBodyFigure: View {
    let isFront: Bool
    let regionColors: [BodyRegion: Color]
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if reduceMotion || regionColors.isEmpty {
            BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: 0.55)
        } else {
            TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                let t = timeline.date.timeIntervalSinceReferenceDate
                let glow = 0.48 + 0.22 * sin(t * 2.6)
                BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: glow)
            }
        }
    }
}

/// Which picture sits under the muscle glow.
/// `.standard` is the app's anatomy artwork. `.own` is Emin's own front and back render
/// (asset sets `emin-front-cut` / `emin-back-cut`, 564 x 1008); used on Home (H3).
/// If those images are not in the app, `.own` quietly falls back to `.standard`.
enum BodyArt {
    case standard
    case own

    static let ownSize = CGSize(width: 564, height: 1008)

    /// Checked once per launch.
    static let ownAvailable: Bool = {
        #if canImport(UIKit)
        return UIImage(named: "emin-front-cut") != nil && UIImage(named: "emin-back-cut") != nil
        #else
        return false
        #endif
    }()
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
    /// Picture under the glow. Only Home asks for `.own`; every other screen keeps the standard artwork.
    var art: BodyArt = .standard
    /// Own render only: muscles drawn softer (the prototype's "az" level).
    var weakRegions: Set<BodyRegion> = []
    private var h: CGFloat { height }
    private var useOwn: Bool { art == .own && BodyArt.ownAvailable }
    private var w: CGFloat { useOwn ? height * BodyArt.ownSize.width / BodyArt.ownSize.height : height * 160.0 / 340.0 }

    var body: some View {
        ZStack {
          if useOwn {
            ownLayers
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

    /// Own render (Home H3), drawn like the approved prototype (Fokus style, musclemap.js):
    /// the whole body grey and dimmed; worked muscles show the photo's own colour through a soft mask,
    /// with the status colour multiplied on top (42% strong, 22% for weak/"az" muscles).
    private var ownLayers: some View {
        let name = isFront ? "emin-front-cut" : "emin-back-cut"
        let soft = 6 * w / BodyArt.ownSize.width   // prototype blur: 6 px in the 564 px frame
        let lit = ownShapes.filter { regionColors[$0.region] != nil }
        return ZStack {
            Image(name)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .grayscale(1)
                .colorMultiply(Color(red: 0.674, green: 0.689, blue: 0.731))
            Image(name)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .mask(
                    Canvas { ctx, size in
                        let t = ownToCanvas(size)
                        for part in lit {
                            ctx.fill(part.path.applying(t),
                                     with: .color(.white.opacity(weakRegions.contains(part.region) ? 0.55 : 1)))
                        }
                    }
                    .blur(radius: soft)
                )
            Canvas { ctx, size in
                let t = ownToCanvas(size)
                for part in lit {
                    guard let color = regionColors[part.region] else { continue }
                    ctx.fill(part.path.applying(t),
                             with: .color(color.opacity(weakRegions.contains(part.region) ? 0.22 : 0.42)))
                }
            }
            .blur(radius: soft)
            .blendMode(.multiply)
        }
        .compositingGroup()
    }

    private func ownToCanvas(_ size: CGSize) -> CGAffineTransform {
        CGAffineTransform(scaleX: size.width / BodyArt.ownSize.width, y: size.height / BodyArt.ownSize.height)
    }

    /// Smooth closed curve through the points (same Catmull-Rom curve as the prototype).
    private static func smooth(_ p: [CGPoint]) -> Path {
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

    /// Prototype muscle shapes, already placed on Emin's photos (564 x 1008; warp from the prototype:
    /// x 0.95 around the middle, y 0.936 front / 0.932 back, arms 18 px in).
    private static let ownFront: [(region: BodyRegion, path: Path)] = [
        (BodyRegion.chest, [CGPoint(x: 170.9, y: 284.8), CGPoint(x: 183.2, y: 256.8), CGPoint(x: 208.9, y: 239.9), CGPoint(x: 249.7, y: 234.3), CGPoint(x: 276.3, y: 239.9), CGPoint(x: 278.2, y: 270.8), CGPoint(x: 275.4, y: 312.9), CGPoint(x: 256.4, y: 329.8), CGPoint(x: 218.3, y: 333.5), CGPoint(x: 190.8, y: 322.3)]),
        (BodyRegion.chest, [CGPoint(x: 389.4, y: 284.8), CGPoint(x: 377, y: 256.8), CGPoint(x: 351.4, y: 239.9), CGPoint(x: 310.5, y: 234.3), CGPoint(x: 283.9, y: 239.9), CGPoint(x: 282, y: 270.8), CGPoint(x: 284.9, y: 312.9), CGPoint(x: 303.9, y: 329.8), CGPoint(x: 341.9, y: 333.5), CGPoint(x: 369.4, y: 322.3)]),
        (BodyRegion.frontDelts, [CGPoint(x: 151.3, y: 312.9), CGPoint(x: 146.6, y: 283), CGPoint(x: 156.1, y: 253), CGPoint(x: 175.1, y: 234.3), CGPoint(x: 201.7, y: 228.7), CGPoint(x: 190.3, y: 253), CGPoint(x: 179.9, y: 283), CGPoint(x: 173.2, y: 312.9)]),
        (BodyRegion.frontDelts, [CGPoint(x: 408.9, y: 312.9), CGPoint(x: 413.6, y: 283), CGPoint(x: 404.1, y: 253), CGPoint(x: 385.1, y: 234.3), CGPoint(x: 358.5, y: 228.7), CGPoint(x: 369.9, y: 253), CGPoint(x: 380.4, y: 283), CGPoint(x: 387, y: 312.9)]),
        (BodyRegion.biceps, [CGPoint(x: 153.7, y: 322.3), CGPoint(x: 174.6, y: 314.8), CGPoint(x: 188.9, y: 329.8), CGPoint(x: 189.8, y: 369.1), CGPoint(x: 182.2, y: 406.5), CGPoint(x: 165.1, y: 414), CGPoint(x: 149.9, y: 399), CGPoint(x: 146.1, y: 359.7)]),
        (BodyRegion.biceps, [CGPoint(x: 406.5, y: 322.3), CGPoint(x: 385.6, y: 314.8), CGPoint(x: 371.4, y: 329.8), CGPoint(x: 370.4, y: 369.1), CGPoint(x: 378, y: 406.5), CGPoint(x: 395.1, y: 414), CGPoint(x: 410.3, y: 399), CGPoint(x: 414.1, y: 359.7)]),
        (BodyRegion.abs, [CGPoint(x: 249.7, y: 333.5), CGPoint(x: 310.5, y: 333.5), CGPoint(x: 314.3, y: 387.8), CGPoint(x: 312.4, y: 444), CGPoint(x: 299.1, y: 472), CGPoint(x: 261.1, y: 472), CGPoint(x: 247.8, y: 444), CGPoint(x: 245.9, y: 387.8)]),
        (BodyRegion.abs, [CGPoint(x: 204.1, y: 341), CGPoint(x: 242.1, y: 339.1), CGPoint(x: 245.9, y: 387.8), CGPoint(x: 244, y: 453.3), CGPoint(x: 223.1, y: 458), CGPoint(x: 208.9, y: 425.2), CGPoint(x: 202.2, y: 383.1)]),
        (BodyRegion.abs, [CGPoint(x: 356.1, y: 341), CGPoint(x: 318.1, y: 339.1), CGPoint(x: 314.3, y: 387.8), CGPoint(x: 316.2, y: 453.3), CGPoint(x: 337.1, y: 458), CGPoint(x: 351.4, y: 425.2), CGPoint(x: 358, y: 383.1)]),
        (BodyRegion.quads, [CGPoint(x: 192.7, y: 511.3), CGPoint(x: 218.3, y: 500.1), CGPoint(x: 256.4, y: 503.9), CGPoint(x: 276.3, y: 518.8), CGPoint(x: 273.4, y: 593.7), CGPoint(x: 263, y: 678), CGPoint(x: 246.8, y: 704.2), CGPoint(x: 218.3, y: 700.4), CGPoint(x: 204.1, y: 678), CGPoint(x: 190.8, y: 593.7)]),
        (BodyRegion.quads, [CGPoint(x: 375.1, y: 511.3), CGPoint(x: 349.4, y: 500.1), CGPoint(x: 311.4, y: 503.9), CGPoint(x: 291.5, y: 518.8), CGPoint(x: 294.4, y: 593.7), CGPoint(x: 304.8, y: 678), CGPoint(x: 320.9, y: 704.2), CGPoint(x: 349.4, y: 700.4), CGPoint(x: 363.7, y: 678), CGPoint(x: 377, y: 593.7)]),
        (BodyRegion.forearms, [CGPoint(x: 144.2, y: 415.9), CGPoint(x: 165.1, y: 415.9), CGPoint(x: 157.5, y: 472), CGPoint(x: 136.6, y: 518.8), CGPoint(x: 119.5, y: 514.2), CGPoint(x: 127.1, y: 462.7)]),
        (BodyRegion.forearms, [CGPoint(x: 416, y: 415.9), CGPoint(x: 395.1, y: 415.9), CGPoint(x: 402.7, y: 472), CGPoint(x: 423.6, y: 518.8), CGPoint(x: 440.7, y: 514.2), CGPoint(x: 433.1, y: 462.7)])
    ].map { (region: $0.0, path: BodyFigureView.smooth($0.1)) }

    private static let ownBack: [(region: BodyRegion, path: Path)] = [
        (BodyRegion.back, [CGPoint(x: 263, y: 202.1), CGPoint(x: 301, y: 202.1), CGPoint(x: 322.9, y: 223.6), CGPoint(x: 373.2, y: 232.9), CGPoint(x: 341.9, y: 247.8), CGPoint(x: 303.9, y: 328), CGPoint(x: 282, y: 365.2), CGPoint(x: 260.1, y: 328), CGPoint(x: 222.2, y: 247.8), CGPoint(x: 190.8, y: 232.9), CGPoint(x: 241.2, y: 223.6)]),
        (BodyRegion.rearDelts, [CGPoint(x: 161.8, y: 281.4), CGPoint(x: 163.7, y: 255.3), CGPoint(x: 182.7, y: 234.8), CGPoint(x: 211.2, y: 236.6), CGPoint(x: 218.8, y: 257.1), CGPoint(x: 201.7, y: 281.4), CGPoint(x: 175.1, y: 296.3)]),
        (BodyRegion.rearDelts, [CGPoint(x: 402.2, y: 281.4), CGPoint(x: 400.3, y: 255.3), CGPoint(x: 381.3, y: 234.8), CGPoint(x: 352.8, y: 236.6), CGPoint(x: 345.2, y: 257.1), CGPoint(x: 362.3, y: 281.4), CGPoint(x: 388.9, y: 296.3)]),
        (BodyRegion.triceps, [CGPoint(x: 165.1, y: 292.5), CGPoint(x: 188.9, y: 283.2), CGPoint(x: 208.8, y: 292.5), CGPoint(x: 212.6, y: 332.6), CGPoint(x: 203.1, y: 379.2), CGPoint(x: 184.1, y: 393.2), CGPoint(x: 167, y: 369.9), CGPoint(x: 161.3, y: 328)]),
        (BodyRegion.triceps, [CGPoint(x: 398.9, y: 292.5), CGPoint(x: 375.1, y: 283.2), CGPoint(x: 355.2, y: 292.5), CGPoint(x: 351.4, y: 332.6), CGPoint(x: 360.9, y: 379.2), CGPoint(x: 379.9, y: 393.2), CGPoint(x: 397, y: 369.9), CGPoint(x: 402.7, y: 328)]),
        (BodyRegion.back, [CGPoint(x: 204.1, y: 260.9), CGPoint(x: 240.2, y: 251.5), CGPoint(x: 251.6, y: 292.5), CGPoint(x: 242.1, y: 309.3), CGPoint(x: 208.9, y: 301.9), CGPoint(x: 199.4, y: 281.4)]),
        (BodyRegion.back, [CGPoint(x: 359.9, y: 260.9), CGPoint(x: 323.8, y: 251.5), CGPoint(x: 312.4, y: 292.5), CGPoint(x: 321.9, y: 309.3), CGPoint(x: 355.1, y: 301.9), CGPoint(x: 364.6, y: 281.4)]),
        (BodyRegion.back, [CGPoint(x: 204.1, y: 311.2), CGPoint(x: 249.7, y: 300), CGPoint(x: 268.7, y: 346.6), CGPoint(x: 268.7, y: 421.2), CGPoint(x: 251.6, y: 451), CGPoint(x: 230.7, y: 430.5), CGPoint(x: 213.6, y: 383.9), CGPoint(x: 204.1, y: 346.6)]),
        (BodyRegion.back, [CGPoint(x: 359.9, y: 311.2), CGPoint(x: 314.3, y: 300), CGPoint(x: 295.3, y: 346.6), CGPoint(x: 295.3, y: 421.2), CGPoint(x: 312.4, y: 451), CGPoint(x: 333.3, y: 430.5), CGPoint(x: 350.4, y: 383.9), CGPoint(x: 359.9, y: 346.6)]),
        (BodyRegion.lowerBack, [CGPoint(x: 263, y: 365.2), CGPoint(x: 301, y: 365.2), CGPoint(x: 310.5, y: 430.5), CGPoint(x: 299.1, y: 458.4), CGPoint(x: 282, y: 465.9), CGPoint(x: 264.9, y: 458.4), CGPoint(x: 253.5, y: 430.5)]),
        (BodyRegion.glutes, [CGPoint(x: 208.9, y: 463.1), CGPoint(x: 246.8, y: 447.3), CGPoint(x: 278.2, y: 465.9), CGPoint(x: 282, y: 514.4), CGPoint(x: 275.4, y: 547), CGPoint(x: 246.8, y: 556.3), CGPoint(x: 218.3, y: 547), CGPoint(x: 204.1, y: 514.4)]),
        (BodyRegion.glutes, [CGPoint(x: 355.1, y: 463.1), CGPoint(x: 317.1, y: 447.3), CGPoint(x: 285.8, y: 465.9), CGPoint(x: 282, y: 514.4), CGPoint(x: 288.6, y: 547), CGPoint(x: 317.1, y: 556.3), CGPoint(x: 345.6, y: 547), CGPoint(x: 359.9, y: 514.4)]),
        (BodyRegion.hamstrings, [CGPoint(x: 206.9, y: 559.1), CGPoint(x: 272.5, y: 559.1), CGPoint(x: 272.5, y: 626.2), CGPoint(x: 263, y: 700.8), CGPoint(x: 234.5, y: 708.2), CGPoint(x: 211.7, y: 689.6), CGPoint(x: 202.2, y: 618.7)]),
        (BodyRegion.hamstrings, [CGPoint(x: 357.1, y: 559.1), CGPoint(x: 291.5, y: 559.1), CGPoint(x: 291.5, y: 626.2), CGPoint(x: 301, y: 700.8), CGPoint(x: 329.5, y: 708.2), CGPoint(x: 352.3, y: 689.6), CGPoint(x: 361.8, y: 618.7)]),
        (BodyRegion.calves, [CGPoint(x: 200.3, y: 711.9), CGPoint(x: 227.8, y: 702.6), CGPoint(x: 259.2, y: 711.9), CGPoint(x: 263, y: 770.7), CGPoint(x: 249.7, y: 814.5), CGPoint(x: 223.1, y: 820.1), CGPoint(x: 202.2, y: 789.3), CGPoint(x: 194.6, y: 749.2)]),
        (BodyRegion.calves, [CGPoint(x: 363.7, y: 711.9), CGPoint(x: 336.1, y: 702.6), CGPoint(x: 304.8, y: 711.9), CGPoint(x: 301, y: 770.7), CGPoint(x: 314.3, y: 814.5), CGPoint(x: 340.9, y: 820.1), CGPoint(x: 361.8, y: 789.3), CGPoint(x: 369.4, y: 749.2)])
    ].map { (region: $0.0, path: BodyFigureView.smooth($0.1)) }

    /// The prototype has no neck shape and no back-view forearm; these keep the app's own shapes so nothing is lost.
    private var ownShapes: [(region: BodyRegion, path: Path)] {
        if isFront {
            return Self.ownFront + [(region: BodyRegion.neck, path: fitted(neckFront, to: CGRect(x: 258, y: 198, width: 48, height: 24)))]
        }
        return Self.ownBack + [
            (region: BodyRegion.neck, path: fitted(neckBack, to: CGRect(x: 260, y: 194, width: 44, height: 20))),
            (region: BodyRegion.forearms, path: fitted(forearmL, to: CGRect(x: 130, y: 406, width: 54, height: 136))),
            (region: BodyRegion.forearms, path: fitted(forearmR, to: CGRect(x: 380, y: 406, width: 54, height: 136)))
        ]
    }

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
