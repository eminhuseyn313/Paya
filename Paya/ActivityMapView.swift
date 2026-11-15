import SwiftUI
import MapKit

// MARK: - Route map
//
// The route is drawn from on-device HealthKit data and never leaves the
// phone. Map tiles themselves are fetched by Apple's MapKit as with any map.

enum ActivityRouteColorMode: String, CaseIterable, Identifiable {
    case plain, pace, heart
    var id: String { rawValue }
    var label: String {
        switch self {
        case .plain: return Tr.t("Route")
        case .pace: return Tr.t("Pace")
        case .heart: return Tr.t("Heart rate")
        }
    }
}

struct ActivityMapSegment: Identifiable {
    let id: Int
    let coords: [CLLocationCoordinate2D]
    let speed: Double?     // m/s
    let hr: Double?
}

enum ActivityMapBuilder {
    static func segments(detail: ActivityDetail, target: Int = 90) -> [ActivityMapSegment] {
        let t = detail.track
        guard t.count > 5 else { return [] }
        let step = max(2, t.count / target)
        var out: [ActivityMapSegment] = []
        var i = 0
        var id = 0
        while i < t.count - 1 {
            let j = min(t.count - 1, i + step)
            let slice = Array(t[i...j])
            let dd = t[j].dist - t[i].dist
            let dm = t[j].moving - t[i].moving
            let speed: Double? = dm > 0.5 ? dd / dm : nil
            let hrs = detail.hrSamples.filter { $0.date >= t[i].time && $0.date <= t[j].time }
            let hr: Double? = hrs.isEmpty ? nil : hrs.map(\.bpm).reduce(0, +) / Double(hrs.count)
            out.append(ActivityMapSegment(id: id, coords: slice.map(\.coord), speed: speed, hr: hr))
            id += 1
            i = j
        }
        return out
    }

    static func rect(for coords: [CLLocationCoordinate2D]) -> MKMapRect {
        var rect = MKMapRect.null
        for c in coords {
            let p = MKMapPoint(c)
            rect = rect.union(MKMapRect(x: p.x, y: p.y, width: 0.1, height: 0.1))
        }
        guard !rect.isNull else { return .world }
        let padX = max(rect.width * 0.3, 400)
        let padY = max(rect.height * 0.3, 400)
        return rect.insetBy(dx: -padX, dy: -padY)
    }

    static func color(for value: Double, low: Double, high: Double, reversed: Bool = false) -> Color {
        guard high > low else { return Pulse.warning }
        var f = min(1, max(0, (value - low) / (high - low)))
        if reversed { f = 1 - f }
        // low -> coral, mid -> amber, high -> green
        if f < 0.5 { return blend(Pulse.critical, Pulse.warning, f * 2) }
        return blend(Pulse.warning, Pulse.positive, (f - 0.5) * 2)
    }

    private static func blend(_ a: Color, _ b: Color, _ t: Double) -> Color {
        let ua = UIColor(a), ub = UIColor(b)
        var ar: CGFloat = 0, ag: CGFloat = 0, ab: CGFloat = 0, aa: CGFloat = 0
        var br: CGFloat = 0, bg: CGFloat = 0, bb: CGFloat = 0, ba: CGFloat = 0
        ua.getRed(&ar, green: &ag, blue: &ab, alpha: &aa)
        ub.getRed(&br, green: &bg, blue: &bb, alpha: &ba)
        let f = CGFloat(t)
        return Color(red: ar + (br - ar) * f, green: ag + (bg - ag) * f, blue: ab + (bb - ab) * f)
    }
}

struct ActivityMapView: View {
    let detail: ActivityDetail
    let segments: [ActivityMapSegment]
    let mode: ActivityRouteColorMode
    let selectedDistance: Double?
    var showSplitMarkers: Bool = true

    @State private var camera: MapCameraPosition = .automatic

    private var speedRange: (Double, Double) {
        let v = segments.compactMap(\.speed).sorted()
        guard v.count > 4 else { return (0, 1) }
        return (v[Int(Double(v.count) * 0.1)], v[Int(Double(v.count) * 0.9)])
    }
    private var hrRange: (Double, Double) {
        let v = segments.compactMap(\.hr).sorted()
        guard v.count > 4 else { return (0, 1) }
        return (v[Int(Double(v.count) * 0.05)], v[Int(Double(v.count) * 0.95)])
    }

    private func color(_ s: ActivityMapSegment) -> Color {
        switch mode {
        case .plain:
            return detail.kind.color
        case .pace:
            guard let v = s.speed else { return Pulse.textTertiary }
            return ActivityMapBuilder.color(for: v, low: speedRange.0, high: speedRange.1)
        case .heart:
            guard let v = s.hr else { return Pulse.textTertiary }
            // High heart rate = red, so reverse the green-high scale.
            return ActivityMapBuilder.color(for: v, low: hrRange.0, high: hrRange.1, reversed: true)
        }
    }

    private var selectedCoordinate: CLLocationCoordinate2D? {
        guard let d = selectedDistance, !detail.track.isEmpty else { return nil }
        return ActivityAnalyzer.interpolate(detail.track, atDistance: min(max(0, d), detail.track.last!.dist)).coord
    }

    private var splitMarkers: [(Int, CLLocationCoordinate2D)] {
        guard showSplitMarkers, detail.splits.count <= 25 else { return [] }
        let unit = ActivityUnits.unitLength
        return detail.splits.filter { !$0.isPartial }.map {
            ($0.index, ActivityAnalyzer.interpolate(detail.track, atDistance: Double($0.index) * unit).coord)
        }
    }

    var body: some View {
        Map(position: $camera, interactionModes: [.pan, .zoom]) {
            ForEach(segments) { seg in
                MapPolyline(coordinates: seg.coords)
                    .stroke(color(seg), style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            ForEach(splitMarkers, id: \.0) { m in
                Annotation("", coordinate: m.1, anchor: .center) {
                    Text("\(m.0)")
                        .font(.pulse(size: 9, weight: .bold, design: .rounded))
                        .foregroundColor(.white)
                        .frame(width: 16, height: 16)
                        .background(Circle().fill(Color.black.opacity(0.65)))
                        .overlay(Circle().stroke(Color.white.opacity(0.6), lineWidth: 0.5))
                }
            }
            if let s = detail.startCoordinate {
                Annotation("", coordinate: s, anchor: .center) {
                    Circle().fill(Pulse.positive).frame(width: 14, height: 14)
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
            }
            if let e = detail.track.last?.coord {
                Annotation("", coordinate: e, anchor: .center) {
                    Image(systemName: "flag.checkered")
                        .font(.pulse(size: 10, weight: .bold))
                        .foregroundColor(.white)
                        .frame(width: 22, height: 22)
                        .background(Circle().fill(Pulse.critical))
                        .overlay(Circle().stroke(.white, lineWidth: 2))
                }
            }
            if let sel = selectedCoordinate {
                Annotation("", coordinate: sel, anchor: .center) {
                    Circle().fill(.white).frame(width: 16, height: 16)
                        .overlay(Circle().fill(detail.kind.color).frame(width: 10, height: 10))
                        .shadow(radius: 3)
                }
            }
        }
        .mapStyle(.standard(elevation: .flat, emphasis: .muted, pointsOfInterest: .excludingAll))
        .preferredColorScheme(.dark)
        .onAppear {
            camera = .rect(ActivityMapBuilder.rect(for: detail.track.map(\.coord)))
        }
    }
}

// MARK: - Static snapshot (used by the share card)

enum ActivityMapSnapshot {
    @MainActor
    static func render(detail: ActivityDetail, size: CGSize, scale: CGFloat) async -> UIImage? {
        guard detail.hasRoute else { return nil }
        let opts = MKMapSnapshotter.Options()
        opts.mapRect = ActivityMapBuilder.rect(for: detail.track.map(\.coord))
        opts.size = size
        opts.scale = scale
        opts.traitCollection = UITraitCollection(userInterfaceStyle: .dark)
        opts.pointOfInterestFilter = .excludingAll
        guard let snap = try? await MKMapSnapshotter(options: opts).start() else { return nil }
        let color = UIColor(detail.kind.color)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            snap.image.draw(at: .zero)
            let path = UIBezierPath()
            for (i, p) in detail.track.enumerated() {
                let pt = snap.point(for: p.coord)
                if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            path.lineWidth = 5
            path.lineCapStyle = .round
            path.lineJoinStyle = .round
            color.setStroke()
            path.stroke()
            if let s = detail.track.first {
                let pt = snap.point(for: s.coord)
                UIColor(Pulse.positive).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12))
            }
            if let e = detail.track.last {
                let pt = snap.point(for: e.coord)
                UIColor(Pulse.critical).setFill()
                ctx.cgContext.fillEllipse(in: CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12))
            }
        }
    }
}
