import UIKit
import SwiftUI

// MARK: - Pulse Design System
//
// Design direction: "Pulse" — a living, atmospheric health companion.
//
// Visual identity:
//   Dark atmospheric canvas with luminous bio-signal visualizations.
//   Organic shapes, large radial progress, ambient motion.
//   Data glows against depth — metrics feel alive, not static.
//
// Research basis:
//   WHOOP: Dark-first, large recovery/strain rings, 3-color semantic
//   Oura 2025: "One big thing" hero, color-as-biometric-state, 3 tabs
//   Apple Health: Clean layering, confident typography, subtle motion
//   Strava: Celebration moments, social proof, bold orange energy
//   Calm: Atmospheric backgrounds, breathing animations, serenity
//
// Color philosophy — state-driven, not decorative:
//   Each physiological domain has its own luminous hue.
//   Colors glow against the dark canvas like bio-signals on a monitor.
//   The base stays calm so state colors communicate instantly.

// MARK: - Color Palette

enum Pulse {

    // ━━━ Canvas (backgrounds) ━━━
    /// The deepest layer — app background
    static let canvas = Color("pulseCanvas", bundle: nil)
    /// Elevated surface — cards, sheets
    static let surface = Color("pulseSurface", bundle: nil)
    /// Highest surface — modals, popovers
    static let surfaceElevated = Color("pulseSurfaceElevated", bundle: nil)

    // ━━━ Semantic state colors ━━━
    /// Energy / Training / Active — electric warm
    static let energy = Color.adaptive(dark: "FF6B3D", light: "E8552A")
    /// Recovery / Sleep / Calm — cool teal
    static let recovery = Color.adaptive(dark: "3DD6C8", light: "0F9488")
    /// Nutrition / Growth — warm amber gold
    static let nutrition = Color.adaptive(dark: "FFB547", light: "C27A0E")
    /// Heart / Vitals — rose
    static let vitals = Color.adaptive(dark: "FF5A8A", light: "D81B60")
    /// Hydration — ocean blue
    static let hydration = Color.adaptive(dark: "4A9BFF", light: "2563EB")
    /// AI / Premium — violet
    static let ai = Color.adaptive(dark: "8B7BF7", light: "6D5AE6")
    /// On-track / Positive — luminous green
    static let positive = Color.adaptive(dark: "4AE68A", light: "16A34A")
    /// Caution / Warning — amber
    static let warning = Color.adaptive(dark: "FFB547", light: "C27A0E")
    /// Alert / Critical — coral red
    static let critical = Color.adaptive(dark: "FF5A5A", light: "DC2626")

    // ━━━ Text ━━━
    // Light mode (wave 7 · 2A, follows the phone): near-black ink on a light canvas.
    static let textPrimary = Color.adaptive(dark: "FFFFFF", light: "10131B")
    // Contrast on the dark canvas (WCAG 2.x AA needs 4.5:1 for body text).
    // Decision 10_DECISIONS A.1: secondary 78%, tertiary 62% (about 7:1 on canvas,
    // about 6:1 on a 12% tint card). Nothing readable goes below 62%.
    static let textSecondary = Color.adaptive(dark: "FFFFFF", light: "10131B", darkAlpha: 0.78, lightAlpha: 0.72)
    static let textTertiary  = Color.adaptive(dark: "FFFFFF", light: "10131B", darkAlpha: 0.62, lightAlpha: 0.58)
    /// Disabled / decoration only. Never information.
    static let textDisabled  = Color.adaptive(dark: "FFFFFF", light: "10131B", darkAlpha: 0.40, lightAlpha: 0.36)

    // ━━━ Text-on-tint metric colours (10_DECISIONS A.2) ━━━
    // For TEXT that names a metric. Fills, rings and icons keep the saturated colour.
    static let aiText        = Color.adaptive(dark: "B8AEFF", light: "5B48D6")  // violet  (fill 8B7BF7)
    static let energyText    = Color.adaptive(dark: "FF8A63", light: "C2410C")  // orange  (fill FF6B3D)
    static let vitalsText    = Color.adaptive(dark: "FF7FA5", light: "BE185D")  // rose    (fill FF5A8A)
    static let hydrationText = Color.adaptive(dark: "78B4FF", light: "1D4ED8")  // blue    (fill 4A9BFF)
    static let criticalText  = Color.adaptive(dark: "FF8080", light: "B91C1C")  // red     (fill FF5A5A), ERRORS ONLY
    /// Text on any solid bright metric fill (same as the canvas colour).
    static let onFill        = Color(hex: "0A0E1A")

    // ━━━ Gradients ━━━
    static func stateGradient(_ color: Color) -> LinearGradient {
        LinearGradient(
            colors: [color, color.opacity(0.6)],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
    }

    /// `radius` must be the radius of the view the glow fills — otherwise the
    /// gradient is cut off while still visible and reads as a flat disc.
    static func radialGlow(_ color: Color, intensity: CGFloat = 0.3, radius: CGFloat = 200) -> RadialGradient {
        RadialGradient(
            colors: [color.opacity(intensity), .clear],
            center: .center,
            startRadius: 0,
            endRadius: radius
        )
    }

    // ━━━ Spacing ━━━
    enum Spacing {
        static let xs: CGFloat = 4
        static let sm: CGFloat = 8
        static let md: CGFloat = 16
        static let lg: CGFloat = 24
        static let xl: CGFloat = 32
        static let xxl: CGFloat = 48
    }

    // ━━━ Radii ━━━
    enum Radius {
        static let sm: CGFloat = 12
        static let md: CGFloat = 20
        static let lg: CGFloat = 28
        static let xl: CGFloat = 36
        static let full: CGFloat = 999
    }

    // ━━━ Motion ━━━
    enum Motion {
        /// Micro — button press, number tick
        static let micro = Animation.spring(response: 0.25, dampingFraction: 0.8)
        /// Standard — card expand, tab switch
        static let standard = Animation.spring(response: 0.4, dampingFraction: 0.82)
        /// Dramatic — hero transitions, ring fill
        static let dramatic = Animation.spring(response: 0.7, dampingFraction: 0.72)
        /// Breathing — ambient pulse, recovery state.
        /// Loops forever: callers MUST skip it when Reduce Motion is on.
        static let breathing = Animation.easeInOut(duration: 3.0).repeatForever(autoreverses: true)
        /// Slow glow — atmospheric background shifts.
        /// Loops forever: callers MUST skip it when Reduce Motion is on.
        static let glow = Animation.easeInOut(duration: 4.0).repeatForever(autoreverses: true)
    }
}

// MARK: - Light / dark (backlog wave 7 · 2A: Paya follows the phone's setting)

extension Color {
    /// One colour for dark mode and one for light mode, picked by the system at draw time.
    static func adaptive(dark: String, light: String, darkAlpha: CGFloat = 1, lightAlpha: CGFloat = 1) -> Color {
        let d = PulseHex.ui(dark, darkAlpha), l = PulseHex.ui(light, lightAlpha)
        return Color(UIColor { $0.userInterfaceStyle == .light ? l : d })
    }
}

nonisolated enum PulseHex {
    static func ui(_ hex: String, _ alpha: CGFloat = 1) -> UIColor {
        let v = UInt64(hex.trimmingCharacters(in: CharacterSet(charactersIn: "#")), radix: 16) ?? 0
        return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255,
                       blue: CGFloat(v & 0xFF) / 255, alpha: alpha)
    }
}

extension Pulse {
    /// Plain "ink": white in dark mode, near-black in light mode. Replaces fixed Color.white for text,
    /// hairlines and faint fills, so they stay visible on both canvases.
    static let ink = Color.adaptive(dark: "FFFFFF", light: "10131B")
    /// Text on a Pulse.ink fill (a selected chip): near-black in dark mode, white in light mode.
    static let onInk = Color.adaptive(dark: "0A0E1A", light: "FFFFFF")
    /// Empty part of a ring, bar or dot row.
    static let track = Color.adaptive(dark: "252B37", light: "E2E5EC")
    static let track2 = Color.adaptive(dark: "2E3A52", light: "D3D8E1")
}

// MARK: - Programmatic Canvas Colors (fallback when asset catalog colors not available)

extension Pulse {
    /// Dark canvas — deep navy-black
    static let canvasFallback = Color.adaptive(dark: "0A0E1A", light: "F4F5F8")
    /// Surface — charcoal with warmth
    static let surfaceFallback = Color.adaptive(dark: "141824", light: "FFFFFF")
    /// Elevated surface
    static let surfaceElevatedFallback = Color.adaptive(dark: "1F222E", light: "ECEEF3")
}

// MARK: - Surface Modifiers

extension View {
    /// Pulse card — organic floating surface on dark canvas
    func pulseSurface(radius: CGFloat = Pulse.Radius.lg, padding: CGFloat = Pulse.Spacing.md) -> some View {
        self.pulseCard(tint: Pulse.recovery, radius: radius, padding: padding)
    }

    /// Pulse card with glow accent
    func pulseSurfaceGlow(color: Color, radius: CGFloat = Pulse.Radius.lg, padding: CGFloat = Pulse.Spacing.md) -> some View {
        self.pulseCard(tint: color, radius: radius, padding: padding)
    }

    /// Glass surface — translucent with blur feel
    func pulseGlass(radius: CGFloat = Pulse.Radius.lg, padding: CGFloat = Pulse.Spacing.md) -> some View {
        self
            .padding(padding)
            .background(
                RoundedRectangle(cornerRadius: radius)
                    .fill(.ultraThinMaterial)   // follows light / dark (wave 7 · 2A)
            )
    }
}

// MARK: - Animated Ring

/// Large animated progress ring — the hero visualization
struct PulseRing: View {
    var progress: CGFloat // 0...1
    var size: CGFloat = 160
    var lineWidth: CGFloat = 12
    var color: Color = Pulse.positive
    var trackColor: Color = Pulse.ink.opacity(0.10)
    var showGlow: Bool = true

    @State private var animatedProgress: CGFloat = 0
    @State private var glowPulse: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotionEnv

    var body: some View {
        ZStack {
            // Ambient glow
            if showGlow {
                Circle()
                    .fill(Pulse.radialGlow(color, intensity: glowPulse ? 0.2 : 0.1, radius: (size + 60) / 2))
                    .frame(width: size + 60, height: size + 60)
                    .animation(reduceMotionEnv ? nil : Pulse.Motion.glow, value: glowPulse)
            }

            // Track
            Circle()
                .stroke(trackColor, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .frame(width: size, height: size)

            // Progress arc
            Circle()
                .trim(from: 0, to: animatedProgress)
                .stroke(
                    AngularGradient(
                        colors: [color, color.opacity(0.7), color],
                        center: .center,
                        startAngle: .degrees(-90),
                        endAngle: .degrees(270)
                    ),
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .frame(width: size, height: size)
                .rotationEffect(.degrees(-90))

            // End cap glow — pulses gently so the ring feels alive
            if animatedProgress > 0.02 {
                Circle()
                    .fill(color)
                    .frame(width: lineWidth + 4, height: lineWidth + 4)
                    .shadow(color: color.opacity(glowPulse ? 0.8 : 0.4), radius: glowPulse ? 12 : 6)
                    .scaleEffect(glowPulse ? 1.15 : 1.0)
                    .offset(y: -(size / 2))
                    .rotationEffect(.degrees(animatedProgress * 360 - 90))
                    .animation(reduceMotionEnv ? nil : Animation.easeInOut(duration: 3.0).repeatForever(autoreverses: true), value: glowPulse)
            }
        }
        .onAppear {
            let reduceMotion = UIAccessibility.isReduceMotionEnabled || reduceMotionEnv
            if reduceMotion {
                animatedProgress = progress
                glowPulse = true
            } else {
                withAnimation(Pulse.Motion.dramatic) {
                    animatedProgress = progress
                }
                // Continuous breathing glow — the ring never looks "inactive"
                withAnimation(.easeInOut(duration: 3.0).repeatForever(autoreverses: true)) {
                    glowPulse = true
                }
            }
        }
        .onChange(of: progress) { _, new in
            if UIAccessibility.isReduceMotionEnabled {
                animatedProgress = new
            } else {
                withAnimation(Pulse.Motion.dramatic) {
                    animatedProgress = new
                }
            }
        }
    }
}

// MARK: - Animated Counter

/// Number that counts up with spring animation
struct PulseCounter: View {
    let value: Int
    var font: Font = .pulse(size: 56, weight: .bold, design: .rounded)
    var color: Color = Pulse.textPrimary

    @State private var displayValue: Int = 0

    var body: some View {
        Text("\(displayValue)")
            .font(font)
            .foregroundColor(color)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(displayValue)))
            .onAppear {
                if UIAccessibility.isReduceMotionEnabled {
                    displayValue = value
                } else {
                    withAnimation(Pulse.Motion.dramatic) {
                        displayValue = value
                    }
                }
            }
            .onChange(of: value) { _, new in
                if UIAccessibility.isReduceMotionEnabled {
                    displayValue = new
                } else {
                    withAnimation(Pulse.Motion.standard) {
                        displayValue = new
                    }
                }
            }
    }
}

// MARK: - Breathing Orb

/// Ambient breathing animation for recovery/calm states
struct BreathingOrb: View {
    var color: Color = Pulse.recovery
    var size: CGFloat = 200
    @State private var isBreathing = false

    var body: some View {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        ZStack {
            // Fixed-size frames with scaleEffect for animation —
            // avoids layout recalculation that causes parent view dancing.
            Circle()
                .fill(color.opacity(0.08))
                .frame(width: size, height: size)
                .blur(radius: 30)
                .drawingGroup()
                .scaleEffect(isBreathing ? 1.15 : 0.95)

            Circle()
                .fill(color.opacity(0.12))
                .frame(width: size * 0.7, height: size * 0.7)
                .blur(radius: 20)
                .drawingGroup()
                .scaleEffect(isBreathing ? 1.1 : 0.9)

            Circle()
                .fill(color.opacity(0.2))
                .frame(width: size * 0.4, height: size * 0.4)
                .blur(radius: 10)
                .drawingGroup()
                .scaleEffect(isBreathing ? 1.05 : 0.95)
        }
        // Fixed layout footprint — animation is render-only
        .frame(width: size * 1.15, height: size * 1.15)
        .onAppear {
            if reduceMotion {
                // Static glow — no animation
                isBreathing = true
            } else {
                withAnimation(Pulse.Motion.breathing) {
                    isBreathing = true
                }
            }
        }
    }
}

// MARK: - Hero Insight Card

/// The "one big thing" — a visually dominant daily insight
struct HeroInsight: View {
    var emoji: String
    var headline: String
    var detail: String
    var accentColor: Color
    var action: (() -> Void)? = nil

    @State private var appeared = false

    var body: some View {
        Button(action: { action?() }) {
            HStack(spacing: 14) {
                // Compact emoji badge
                Text(emoji)
                    .font(.pulse(size: 22))
                    .frame(width: 40, height: 40)
                    .background(accentColor.opacity(0.12))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .scaleEffect(appeared ? 1 : 0.5)
                    .opacity(appeared ? 1 : 0)

                VStack(alignment: .leading, spacing: 3) {
                    Text(headline)
                        .font(.pulse(.bodySm).weight(.bold))
                        .foregroundColor(Pulse.textPrimary)

                    Text(detail)
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(2)
                }

                Spacer(minLength: 0)

                if action != nil {
                    Image(systemName: "chevron.right")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.text(on: accentColor))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .pulseSurfaceGlow(color: accentColor, padding: 14)

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
        .buttonStyle(PulsePress(scale: 0.98))
        .onAppear {
            withAnimation(Pulse.Motion.standard.delay(0.2)) {
                appeared = true
            }
        }
    }
}

// MARK: - Metric Orb

/// A floating circular metric — used for vitals strip
struct MetricOrb: View {
    var value: String
    var unit: String
    var label: String
    var color: Color
    var size: CGFloat = 72
    var progress: CGFloat? = nil
    var action: (() -> Void)? = nil
    /// Optional freshness label shown below the metric label (e.g. "2h ago")
    var freshness: String? = nil
    /// Whether this reading is fresh — drives a subtle breathing animation on the ring
    var isFresh: Bool = true
    /// Long-press menu: "Why this number?"
    var onWhy: (() -> Void)? = nil

    @State private var breathe = false
    @State private var animatedProgress: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotionEnv

    var body: some View {
        Button(action: { action?() }) {
            VStack(spacing: 4) {
                ZStack {
                    // Ambient glow — pulses gently when fresh
                    Circle()
                        .fill(color.opacity(isFresh ? 0.12 : 0.05))
                        .frame(width: size + 12, height: size + 12)
                        .blur(radius: 10)
                        .scaleEffect(isFresh && breathe ? 1.15 : 1.0)
                        .animation(reduceMotionEnv ? nil : Animation.easeInOut(duration: 2.5).repeatForever(autoreverses: true), value: breathe)

                    // Background circle
                    Circle()
                        .fill(color.opacity(isFresh ? 0.12 : 0.06))
                        .frame(width: size, height: size)

                    // Progress ring — Whoop/Oura-weight ring that reads
                    // as an active gauge, not decoration.
                    if progress != nil {
                        Circle()
                            .stroke(color.opacity(0.2), lineWidth: 4)
                            .frame(width: size - 2, height: size - 2)
                        Circle()
                            .trim(from: 0, to: animatedProgress)
                            .stroke(
                                AngularGradient(
                                    colors: [color.opacity(0.5), color, color],
                                    center: .center,
                                    startAngle: .degrees(-90),
                                    endAngle: .degrees(-90 + 360 * animatedProgress)
                                ),
                                style: StrokeStyle(lineWidth: 4, lineCap: .round)
                            )
                            .frame(width: size - 2, height: size - 2)
                            .rotationEffect(.degrees(-90))
                            .shadow(color: color.opacity(0.35), radius: 4, x: 0, y: 0)

                        // Ring end-cap dot — breathing glow at the leading edge
                        if animatedProgress > 0.02 {
                            Circle()
                                .fill(color)
                                .frame(width: 6, height: 6)
                                .shadow(color: color.opacity(breathe ? 0.9 : 0.4), radius: breathe ? 8 : 4)
                                .offset(y: -((size - 2) / 2))
                                .rotationEffect(.degrees(animatedProgress * 360 - 90))
                        }
                    }

                    // Value
                    VStack(spacing: 0) {
                        Text(value)
                            .font(.pulse(size: max(13, size * 0.28), weight: .bold, design: .rounded))
                            .foregroundColor(isFresh ? Pulse.textPrimary : Pulse.textTertiary)
                            .monospacedDigit()
                            .contentTransition(.numericText())
                        if !unit.isEmpty {
                            Text(unit)
                                .font(.pulse(size: max(13, size * 0.14), weight: .semibold))
                                .foregroundColor(isFresh ? Pulse.text(on: color) : Pulse.textTertiary)
                        }
                    }
                }
                .frame(minWidth: 44, minHeight: 44) // Accessibility touch target

                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)

                // Freshness timestamp. Stale = textTertiary + clock icon + "Not updated", never dimmed.
                if let freshness = freshness {
                    HStack(spacing: 3) {
                        if !isFresh {
                            Image(systemName: "clock").font(.pulse(.micro))
                        }
                        Text(isFresh ? freshness : Tr.f("Not updated, %@", freshness))
                            .font(.pulse(.micro))
                    }
                    .foregroundColor(isFresh ? Pulse.text(on: color) : Pulse.textTertiary)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil)
        .contextMenu {
            if let onWhy {
                Button { onWhy() } label: { Label("Why this number?", systemImage: "questionmark.circle") }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label), \(value) \(unit)\(freshness.map { ", \($0)" } ?? "")")
        .accessibilityAddTraits(action == nil ? [] : .isButton)
        .onAppear {
            // Animate progress ring fill on appear
            if let p = progress, !UIAccessibility.isReduceMotionEnabled {
                withAnimation(.spring(response: 0.8, dampingFraction: 0.75).delay(0.15)) {
                    animatedProgress = min(p, 1.0)
                }
            } else {
                animatedProgress = min(progress ?? 0, 1.0)
            }
            guard isFresh, !UIAccessibility.isReduceMotionEnabled, !reduceMotionEnv else { return }
            breathe = true
        }
        .onChange(of: progress) { _, new in
            let target = min(new ?? 0, 1.0)
            if UIAccessibility.isReduceMotionEnabled {
                animatedProgress = target
            } else {
                withAnimation(Pulse.Motion.standard) {
                    animatedProgress = target
                }
            }
        }
    }
}

// MARK: - Section Header

struct PulseSectionHeader: View {
    var title: String
    var icon: String? = nil
    var action: (() -> Void)? = nil
    var actionLabel: String = "See all"

    var body: some View {
        HStack {
            if let icon = icon {
                Image(systemName: icon)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textTertiary)
            }
            Text(title)
                .font(.pulse(.bodySm).weight(.semibold))
                .foregroundColor(Pulse.textSecondary)

            Spacer()

            if let action = action {
                Button(action: action) {
                    HStack(spacing: 3) {
                        Text(actionLabel)
                            .font(.pulse(.caption))
                        Image(systemName: "chevron.right")
                            .font(.pulse(size: 13, weight: .bold))
                    }
                    .foregroundColor(Pulse.textTertiary)
                    .frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
            }
        }
        .padding(.horizontal, 4)
    }
}

// MARK: - Expandable Info

/// Progressive disclosure — tap to expand detail
struct PulseExpandable: View {
    var summary: String
    var detail: String
    var color: Color = Pulse.recovery
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(Pulse.Motion.standard) {
                    isExpanded.toggle()
                }
            } label: {
                HStack {
                    Text(summary)
                        .font(.pulse(.bodySm))
                        .foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.down")
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textTertiary)
                        .rotationEffect(.degrees(isExpanded ? 180 : 0))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(PulsePress(scale: 0.99))

            if isExpanded {
                Text(detail)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .lineSpacing(2)
                    .padding(.top, 10)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .pulseSurfaceGlow(color: color, padding: 16)
    }
}

// MARK: - Wave Progress Bar

/// Fluid progress bar with wave animation
struct WaveProgressBar: View {
    var progress: CGFloat
    var color: Color
    var height: CGFloat = 8

    @State private var animatedProgress: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                // Track
                Capsule()
                    .fill(Pulse.ink.opacity(0.16))
                    .frame(height: height)

                // Fill
                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [color.opacity(0.8), color],
                            startPoint: .leading,
                            endPoint: .trailing
                        )
                    )
                    .frame(width: geo.size.width * animatedProgress, height: height)
                    .shadow(color: color.opacity(0.4), radius: 4, y: 0)
            }
        }
        .frame(height: height)
        .onAppear {
            withAnimation(Pulse.Motion.dramatic) {
                animatedProgress = min(progress, 1.0)
            }
        }
        .onChange(of: progress) { _, new in
            withAnimation(Pulse.Motion.standard) {
                animatedProgress = min(new, 1.0)
            }
        }
    }
}

// MARK: - Compact Stat Row

/// Horizontal stat with label, value, optional bar
struct PulseStatRow: View {
    var label: String
    var value: String
    var target: String? = nil
    var progress: CGFloat? = nil
    var color: Color = Pulse.positive

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                Spacer()
                HStack(spacing: 2) {
                    Text(value)
                        .font(.pulse(.bodySm).weight(.bold))
                        .foregroundColor(Pulse.textPrimary)
                        .monospacedDigit()
                    if let target = target {
                        Text("/ \(target)")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                }
            }
            if let progress = progress {
                WaveProgressBar(progress: progress, color: color)
            }
        }
    }
}

// MARK: - Quick Action Chip

struct PulseChip: View {
    var icon: String
    var label: String
    var color: Color = Pulse.hydration
    var action: () -> Void

    var body: some View {
        Button {
            Haptics.light()
            action()
        } label: {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .font(.pulse(size: 13, weight: .bold))
                Text(label)
                    .font(.pulse(.micro))
            }
            .foregroundColor(Pulse.text(on: color))
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(color.opacity(0.12))
            .clipShape(Capsule())
            .overlay(
                Capsule()
                    .stroke(color.opacity(0.2), lineWidth: 0.5)
            )
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - Pulse Button Style

/// Consistent press animation for all interactive elements
struct PulsePress: ButtonStyle {
    var scale: CGFloat = 0.97

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .scaleEffect(configuration.isPressed ? scale : 1.0)
            .opacity(configuration.isPressed ? 0.85 : 1.0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

/// Stronger press for large action buttons
struct PulsePrimaryPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1.0)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.spring(response: 0.2, dampingFraction: 0.7), value: configuration.isPressed)
    }
}

// MARK: - Reduced Motion Support

extension View {
    /// Applies animation only when reduced motion is not enabled
    @ViewBuilder
    func pulseAnimation<V: Equatable>(_ animation: Animation?, value: V) -> some View {
        if UIAccessibility.isReduceMotionEnabled {
            self
        } else {
            self.animation(animation, value: value)
        }
    }
}

// MARK: - Animated Metric Text

/// A number that animates smoothly when its value changes — for health metrics
struct PulseMetricText: View {
    let value: String
    var font: Font = .pulse(size: 18, weight: .bold, design: .rounded)
    var color: Color = Pulse.textPrimary

    var body: some View {
        Text(value)
            .font(font)
            .foregroundColor(color)
            .monospacedDigit()
            .contentTransition(.numericText())
            .animation(Pulse.Motion.standard, value: value)
    }
}

// MARK: - Shimmer Loading Modifier

/// Shimmer effect for skeleton loading states — a luminous sweep across dark surfaces
struct PulseShimmer: ViewModifier {
    @State private var phase: CGFloat = 0

    func body(content: Content) -> some View {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        content
            .overlay(
                LinearGradient(
                    colors: [
                        .clear,
                        Pulse.ink.opacity(reduceMotion ? 0.03 : 0.06),
                        .clear
                    ],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .offset(x: phase)
                .mask(content)
            )
            .onAppear {
                guard !reduceMotion else { return }
                withAnimation(.linear(duration: 1.8).repeatForever(autoreverses: false)) {
                    phase = 400
                }
            }
    }
}

extension View {
    /// Apply a shimmer loading effect
    func pulseShimmer() -> some View {
        modifier(PulseShimmer())
    }
}

// MARK: - Skeleton Loading Shapes

/// A skeleton placeholder row — mimics a card's content shape while loading
struct PulseSkeletonRow: View {
    var lineCount: Int = 3

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // Title skeleton
            RoundedRectangle(cornerRadius: 4)
                .fill(Pulse.ink.opacity(0.06))
                .frame(width: 120, height: 14)

            ForEach(0..<lineCount, id: \.self) { i in
                RoundedRectangle(cornerRadius: 3)
                    .fill(Pulse.ink.opacity(0.04))
                    .frame(height: 10)
                    .frame(maxWidth: i == lineCount - 1 ? 180 : .infinity)
            }
        }
        .pulseSurface(padding: 16)
        .pulseShimmer()
    }
}

/// A skeleton orb — mimics MetricOrb while loading
struct PulseSkeletonOrb: View {
    var size: CGFloat = 72

    var body: some View {
        VStack(spacing: 6) {
            Circle()
                .fill(Pulse.ink.opacity(0.05))
                .frame(width: size, height: size)

            RoundedRectangle(cornerRadius: 3)
                .fill(Pulse.ink.opacity(0.04))
                .frame(width: 40, height: 8)
        }
        .pulseShimmer()
    }
}

// MARK: - Empty State

/// Encouraging empty state — shows when there's no data yet, with a CTA
struct PulseEmptyState: View {
    var icon: String = "tray"
    var title: String
    var message: String
    var ctaLabel: String? = nil
    var ctaIcon: String? = "plus.circle.fill"
    var accentColor: Color = Pulse.hydration
    var action: (() -> Void)? = nil

    @State private var appeared = false

    var body: some View {
        VStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(accentColor.opacity(0.08))
                    .frame(width: 80, height: 80)
                Circle()
                    .fill(accentColor.opacity(0.04))
                    .frame(width: 100, height: 100)
                Image(systemName: icon)
                    .font(.pulse(size: 32, weight: .light))
                    .foregroundColor(accentColor.opacity(0.6))
            }

            VStack(spacing: 6) {
                Text(title)
                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                    .foregroundColor(Pulse.textPrimary)

                Text(message)
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
                    .lineSpacing(2)
                    .multilineTextAlignment(.center)
                    .lineLimit(3)
                    .padding(.horizontal, 20)
            }

            if let label = ctaLabel, let action = action {
                Button(action: action) {
                    HStack(spacing: 6) {
                        if let ctaIcon = ctaIcon {
                            Image(systemName: ctaIcon)
                                .font(.pulse(size: 13, weight: .bold))
                        }
                        Text(label)
                            .font(.pulse(size: 17, weight: .semibold))
                    }
                    .foregroundColor(Pulse.onFill)
                    .padding(.horizontal, 24)
                    .frame(minHeight: 48)
                    .background(accentColor)
                    .clipShape(Capsule())
                }
                .buttonStyle(PulsePrimaryPress())
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 32)
        .opacity(appeared ? 1 : 0)
        .offset(y: appeared ? 0 : 10)
        .onAppear {
            withAnimation(.easeOut(duration: 0.4).delay(0.1)) {
                appeared = true
            }
        }
    }
}

// MARK: - Success Celebration

/// Burst particle for celebrations — small circles that fly outward and fade
struct PulseCelebrationBurst: View {
    var color: Color = Pulse.positive
    var particleCount: Int = 12
    @State private var fired = false

    var body: some View {
        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        ZStack {
            ForEach(0..<particleCount, id: \.self) { i in
                let angle = Double(i) / Double(particleCount) * 360
                let distance: CGFloat = fired ? CGFloat.random(in: 60...120) : 0
                Circle()
                    .fill(particleColor(i))
                    .frame(width: CGFloat.random(in: 4...8), height: CGFloat.random(in: 4...8))
                    .offset(
                        x: fired ? cos(angle * .pi / 180) * distance : 0,
                        y: fired ? sin(angle * .pi / 180) * distance : 0
                    )
                    .opacity(fired ? 0 : 1)
                    .scaleEffect(fired ? 0.3 : 1)
            }
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeOut(duration: 0.8)) {
                fired = true
            }
        }
    }

    private func particleColor(_ index: Int) -> Color {
        let colors: [Color] = [color, color.opacity(0.7), Pulse.nutrition, Pulse.energy, Pulse.ai]
        return colors[index % colors.count]
    }
}

/// Success checkmark with ring animation + optional celebration burst
struct PulseSuccessCheck: View {
    var size: CGFloat = 100
    var color: Color = Pulse.positive
    var showBurst: Bool = true

    @State private var ringProgress: CGFloat = 0
    @State private var checkScale: CGFloat = 0
    @State private var glowOpacity: CGFloat = 0

    var body: some View {
        ZStack {
            // Celebration burst
            if showBurst {
                PulseCelebrationBurst(color: color, particleCount: 16)
            }

            // Glow
            Circle()
                .fill(color.opacity(0.15))
                .frame(width: size + 30, height: size + 30)
                .blur(radius: 15)
                .opacity(glowOpacity)

            // Ring
            Circle()
                .stroke(color.opacity(0.15), lineWidth: 4)
                .frame(width: size, height: size)

            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(color, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                .frame(width: size, height: size)
                .rotationEffect(.degrees(-90))

            // Checkmark
            Image(systemName: "checkmark")
                .font(.pulse(size: size * 0.4, weight: .bold))
                .foregroundColor(color)
                .scaleEffect(checkScale)
        }
        .onAppear {
            let reduceMotion = UIAccessibility.isReduceMotionEnabled
            if reduceMotion {
                ringProgress = 1
                checkScale = 1
                glowOpacity = 1
            } else {
                withAnimation(.easeOut(duration: 0.6)) {
                    ringProgress = 1
                }
                withAnimation(.spring(response: 0.4, dampingFraction: 0.5).delay(0.4)) {
                    checkScale = 1
                }
                withAnimation(.easeInOut(duration: 0.8).delay(0.3)) {
                    glowOpacity = 1
                }
            }
        }
    }
}

/// Inline celebration badge — "🏆 3 PRs" with glow and optional pulse
struct PulsePRBadge: View {
    let count: Int
    @State private var glowing = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotionEnv

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "trophy.fill")
                .font(.pulse(size: 13, weight: .semibold))
            Text("\(count) PR\(count > 1 ? "s" : "")")
                .font(.pulse(.bodySm).weight(.bold))
        }
        .foregroundColor(Pulse.nutrition)
        .padding(.horizontal, 16)
        .padding(.vertical, 8)
        .background(
            Capsule()
                .fill(Pulse.nutrition.opacity(0.12))
                .overlay(
                    Capsule()
                        .stroke(Pulse.nutrition.opacity(glowing ? 0.3 : 0.1), lineWidth: 1)
                )
        )
        .shadow(color: Pulse.nutrition.opacity(glowing ? 0.3 : 0), radius: 8)
        .onAppear {
            guard !UIAccessibility.isReduceMotionEnabled, !reduceMotionEnv else { return }
            withAnimation(.easeInOut(duration: 1.5).repeatForever(autoreverses: true)) {
                glowing = true
            }
        }
    }
}

/// Volume delta badge — "+12% vs last" with directional color
struct PulseVolumeDelta: View {
    let delta: Double // percentage

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: delta >= 0 ? "arrow.up.right" : "arrow.down.right")
                .font(.pulse(size: 13, weight: .bold))
            Text(Tr.f("%+.0f%% vs last", delta))
                .font(.pulse(size: 13, weight: .bold, design: .rounded))
        }
        // No red for wellness numbers (10_DECISIONS conflict 5): a drop is neutral, not an alarm.
        .foregroundColor(delta >= 0 ? Pulse.positive : Pulse.textSecondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 7)
        .background(
            Capsule()
                .fill((delta >= 0 ? Pulse.positive : Color.white).opacity(0.1))
        )
    }
}

// MARK: - Dynamic Type-aware fixed-size fonts (10_DECISIONS A.4 / A.5)
// The app uses ~1,700 `.system(size:)` fonts, which ignore the user's Text
// Size setting (accessibility + App Review exposure). `.pulse(size:)` keeps the
// designed size at the default setting (scale factor 1.0 -> pixel-identical) and
// scales with the user's setting otherwise, capped so dense layouts and hero
// numbers can't explode: text 1.5x, headline 1.3x, title/numeral 1.2x, display/timer/value 1.12x.
// Safety net: nothing is ever smaller than 13pt, and small text is never lighter than semibold.

/// The 11 named type tokens. Use `.font(.pulse(.body))`.
enum PulseType {
    case timer, display, value, title, numeral, headline, body, bodySm, caption, label, micro
}

/// The scale factor per text style is computed once and only recomputed when the
/// user changes their Text Size — `.pulse` is called thousands of times per
/// redraw, so it must be nearly free.
private enum PulseFontScale {
    nonisolated(unsafe) static var cache: [UIFont.TextStyle: CGFloat] = [:]
    nonisolated(unsafe) static var observer: NSObjectProtocol? = {
        NotificationCenter.default.addObserver(forName: UIContentSizeCategory.didChangeNotification, object: nil, queue: .main) { _ in
            cache.removeAll()
        }
    }()

    static func factor(_ style: UIFont.TextStyle) -> CGFloat {
        _ = observer
        if let f = cache[style] { return f }
        let f = UIFontMetrics(forTextStyle: style).scaledValue(for: 100) / 100
        cache[style] = f
        return f
    }
}

extension Font {
    /// Size-based entry point kept so thousands of existing calls still compile.
    /// Safety net: floor 13pt, weight floor, new Dynamic Type buckets.
    static func pulse(size rawSize: CGFloat, weight rawWeight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let size = max(rawSize, 13)
        var weight = rawWeight
        let light: [Font.Weight] = [.ultraLight, .thin, .light, .regular]
        if size < 15, light.contains(weight) || weight == .medium { weight = .semibold }
        else if size < 17, light.contains(weight) { weight = .medium }
        let style: UIFont.TextStyle
        let cap: CGFloat
        switch size {
        case 40...: style = .largeTitle;  cap = 1.12
        case 28...: style = .title1;      cap = 1.2
        case 20...: style = .title3;      cap = 1.3
        case 17...: style = .body;        cap = 1.5
        case 15...: style = .subheadline; cap = 1.5
        default:    style = .footnote;    cap = 1.5
        }
        let scaled = size * PulseFontScale.factor(style)
        return .system(size: min(scaled, size * cap), weight: weight, design: design)
    }

    /// Named type token: `Text("Hi").font(.pulse(.body))`.
    static func pulse(_ t: PulseType) -> Font {
        switch t {
        case .timer:    return pulse(size: 56, weight: .heavy, design: .rounded).monospacedDigit()
        case .display:  return pulse(size: 48, weight: .bold,  design: .rounded)
        case .value:    return pulse(size: 40, weight: .bold,  design: .rounded).monospacedDigit()
        case .title:    return pulse(size: 28, weight: .bold,  design: .rounded)
        case .numeral:  return pulse(size: 22, weight: .bold,  design: .rounded).monospacedDigit()
        case .headline: return pulse(size: 20, weight: .semibold)
        case .body:     return pulse(size: 17, weight: .regular)
        case .bodySm:   return pulse(size: 15, weight: .medium)
        case .caption, .label, .micro: return pulse(size: 13, weight: .semibold)
        }
    }
}
