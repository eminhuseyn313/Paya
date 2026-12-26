import SwiftUI

// One button look for every watch screen (Emin, Dec 23: the start button had layout issues,
// "same patterns in other screens"). Full width, at least 44 pt tall (Apple's minimum tap size),
// label on one line that shrinks instead of being cut, the whole capsule is tappable, pressed state.
// Fits 41 / 45 / 49 mm because it only uses maxWidth and a minimum height.

struct PayaWatchButtonStyle: ButtonStyle {
    var tint: Color
    var filled: Bool = true
    var height: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: height / 2, style: .continuous)
        return configuration.label
            .font(.pulse(size: 16, weight: .semibold, design: .rounded))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .foregroundColor(filled ? WatchPulse.onFill : WatchPulse.text(on: tint))
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(shape.fill(filled ? tint : tint.opacity(0.22)))
            .contentShape(shape)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
    }
}

extension ButtonStyle where Self == PayaWatchButtonStyle {
    /// `.buttonStyle(.payaWatch(WatchPulse.energy))` · `filled: false` for the soft tinted version.
    static func payaWatch(_ tint: Color, filled: Bool = true, height: CGFloat = 44) -> PayaWatchButtonStyle {
        PayaWatchButtonStyle(tint: tint, filled: filled, height: height)
    }
}

/// Small round icon button (e.g. +/−), 44 pt tap area even when the circle is drawn smaller.
struct PayaWatchRoundButtonStyle: ButtonStyle {
    var tint: Color
    var size: CGFloat = 44

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.pulse(size: 18, weight: .bold, design: .rounded))
            .foregroundColor(WatchPulse.text(on: tint))
            .frame(width: size, height: size)
            .background(Circle().fill(tint.opacity(0.22)))
            .frame(minWidth: 44, minHeight: 44)
            .contentShape(Circle())
            .opacity(configuration.isPressed ? 0.75 : 1)
    }
}
