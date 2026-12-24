import SwiftUI

// MARK: - Paya brand mark
// T4 B app icon as a vector view (three rings: recovery, load, sleep + a centre dot), so the
// launch and loading screens match the icon on the Home Screen. Old pulse-line mark replaced
// on Emin's ask (Dec 24: "This loading should be aligned with the logo. It is old design.");
// the old icon files stay in docs/old-app-icon.

struct PayaMark: View {
    var size: CGFloat = 88
    /// Arcs fill in one after another (loading). Off when Reduce Motion is on.
    var animated = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorScheme) private var scheme
    @State private var shown = false

    // Arc spans in turns (0 = 3 o'clock, clockwise), read from the 1024 pt icon.
    private static let arcs: [(from: Double, to: Double, color: Color)] = [
        (0.783, 1.05, Color(hex: "FF7A45")),   // orange, top to lower right
        (0.111, 0.389, Color(hex: "4ADE80")),  // green, bottom
        (0.450, 0.717, Color(hex: "60A5FA")),  // blue, left
    ]

    var body: some View {
        let line = size * 0.125
        ZStack {
            Circle().stroke(scheme == .dark ? Color(hex: "232838") : Pulse.ink.opacity(0.10), lineWidth: line)
            ForEach(0..<3, id: \.self) { i in
                let a = Self.arcs[i]
                Arc(from: a.from, to: a.to)
                    .trim(from: 0, to: (shown || !animated || reduceMotion) ? 1 : 0)
                    .stroke(a.color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .animation(.easeOut(duration: 0.45).delay(0.15 * Double(i)), value: shown)
            }
            Circle()
                .fill(scheme == .dark ? Color.white : Pulse.ink)
                .frame(width: size * 0.22, height: size * 0.22)
        }
        .padding(line / 2)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
        .onAppear { shown = true }
    }

    /// An arc of the ring from `from` to `to` (turns), drawn clockwise.
    private struct Arc: Shape {
        let from: Double, to: Double
        func path(in r: CGRect) -> Path {
            var p = Path()
            let c = CGPoint(x: r.midX, y: r.midY), radius = min(r.width, r.height) / 2
            p.addArc(center: c, radius: radius, startAngle: .degrees(from * 360), endAngle: .degrees(to * 360), clockwise: false)
            return p
        }
    }
}
