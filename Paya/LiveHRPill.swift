import SwiftUI

struct LiveHRPill: View {

    var hr: LiveHRManager = .shared

    @State private var pulse: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        if let bpm = hr.currentBPM {
            HStack(spacing: 5) {
                Image(systemName: "heart.fill")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.vitals)
                    .scaleEffect(pulse ? 1.2 : 1.0)
                    .animation(
                        reduceMotion ? nil : Animation.easeInOut(duration: 1.0).repeatForever(autoreverses: true),
                        value: pulse
                    )
                Text("\(bpm)")
                    .font(.pulse(size: 15, weight: .bold))
                    .monospacedDigit()
                    .foregroundColor(Pulse.textPrimary)
                if let zone = hr.currentZone {
                    Circle().fill(zone.color).frame(width: 8, height: 8)
                    Text(zone.shortName)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(Pulse.textSecondary)
                }
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(.ultraThinMaterial)
            .clipShape(Capsule())
            .overlay(
                Capsule().stroke(
                    hr.currentZone?.color.opacity(0.4) ?? .clear,
                    lineWidth: 1
                )
            )
            .onAppear { pulse = !reduceMotion }
        }
    }
}

struct LiveHRPanel: View {

    var hr: LiveHRManager = .shared
    var peakBPM: Int?
    var restStartBPM: Int?

    @State private var pulse: Bool = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var currentBPM: Int? { hr.currentBPM }

    var recoveryDrop: Int? {
        guard let peak = peakBPM, let current = currentBPM, peak > current else { return nil }
        return peak - current
    }

    var body: some View {
        VStack(spacing: 10) {

            if let bpm = currentBPM, let zone = hr.currentZone {

                HStack(spacing: 6) {
                    Image(systemName: "heart.fill")
                        .font(.title2)
                        .foregroundColor(Pulse.vitals)
                        .scaleEffect(pulse ? 1.15 : 1.0)
                        .animation(
                            reduceMotion ? nil : Animation.easeInOut(duration: 1.0).repeatForever(autoreverses: true),
                            value: pulse
                        )

                    Text("\(bpm)")
                        .font(.pulse(size: 42, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)

                    VStack(alignment: .leading, spacing: 0) {
                        Text("BPM")
                            .font(.pulse(size: 13, weight: .bold))
                            .foregroundColor(Pulse.textTertiary)
                        HStack(spacing: 4) {
                            Circle().fill(zone.color).frame(width: 8, height: 8)
                            Text(zone.shortName)
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textSecondary)
                        }
                    }
                }
                .onAppear { pulse = !reduceMotion }

                Text(zone.displayName)
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(zone.color.opacity(0.12))
                    .clipShape(Capsule())

                if let peak = peakBPM, let drop = recoveryDrop {
                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 1) {
                            Text("PEAK")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textTertiary)
                            Text("\(peak)")
                                .font(.pulse(size: 15, weight: .bold))
                                .monospacedDigit()
                                .foregroundColor(Pulse.textPrimary)
                        }

                        Image(systemName: "arrow.right")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)

                        VStack(alignment: .leading, spacing: 1) {
                            Text("NOW")
                                .font(.pulse(size: 13, weight: .bold))
                                .foregroundColor(Pulse.textTertiary)
                            Text("\(bpm)")
                                .font(.pulse(size: 15, weight: .bold))
                                .monospacedDigit()
                                .foregroundColor(Pulse.textPrimary)
                        }

                        Image(systemName: "arrow.down")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.positive)

                        Text("\(drop)")
                            .font(.pulse(size: 15, weight: .bold))
                            .foregroundColor(Pulse.positive)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(Pulse.surfaceElevatedFallback)
                    .clipShape(Capsule())
                }
            } else {

                HStack(spacing: 6) {
                    Image(systemName: "heart.slash")
                        .foregroundColor(Pulse.textTertiary)
                    Text("No HR monitor connected")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
    }
}//
//  LiveHRPill.swift
//  Paya
//
//  Created by Emin Huseynzade on 05.07.26.
//

