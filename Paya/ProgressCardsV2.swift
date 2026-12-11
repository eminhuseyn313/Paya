import SwiftUI
import SwiftData
import Charts

// MARK: - Exercise Progression Card

struct ExerciseProgressionCard: View {

    var sessions: [TrainingSession]

    @State private var selectedExerciseId: String? = nil

    var loggedExercises: [ProgressAnalytics.LoggedExercise] {
        ProgressAnalytics.loggedExercises(sessions: sessions)
    }

    var selectedExercise: ProgressAnalytics.LoggedExercise? {
        loggedExercises.first { $0.exerciseId == selectedExerciseId }
            ?? loggedExercises.first
    }

    var points: [ProgressAnalytics.ProgressionPoint] {
        guard let ex = selectedExercise else { return [] }
        return ProgressAnalytics.progression(exerciseId: ex.exerciseId, sessions: sessions)
    }

    var pr: ProgressAnalytics.ExercisePR? {
        guard let ex = selectedExercise else { return nil }
        return ProgressAnalytics.personalRecord(exerciseId: ex.exerciseId, sessions: sessions)
    }

    var trendDelta: Double? {
        guard points.count >= 2 else { return nil }
        guard let last = points.last, let first = points.first else { return nil }
        return last.bestE1RM - first.bestE1RM
    }

    var projection: ProjectionEngine.StrengthProjection? {
        guard let ex = selectedExercise else { return nil }
        return ProjectionEngine.strengthProjection(exerciseId: ex.exerciseId, exerciseName: ex.name, sessions: sessions)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {

            HStack {
                Image(systemName: "chart.xyaxis.line")
                    .foregroundColor(Pulse.hydration)
                Text(Tr.t("Strength Progression"))
                    .font(.pulse(size: 15, weight: .bold))
                CardInfoButton(
                    title: Tr.t("Strength Progression"),
                    explanation: Tr.t("Tracks estimated 1-rep max (e1RM) per exercise over time, using the Epley formula: weight × (1 + reps/30) — so a heavier set of 5 and a lighter set of 12 can be compared on the same scale even though neither is an actual 1-rep attempt.")
                )
                Spacer()
            }

            if loggedExercises.isEmpty {
                Text(Tr.t("Complete sessions to see per-exercise strength trends."))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.vertical, 10)
            } else {
                // Exercise switcher as quick-tap chips, not a dropdown Menu —
                // switching exercises is the single most common interaction
                // on this card, so it should be a one-tap horizontal scroll
                // (matching how Whoop/Oura switch between metric tabs)
                // rather than opening-then-choosing from a hidden list.
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(loggedExercises) { ex in
                            let isSelected = ex.exerciseId == (selectedExerciseId ?? loggedExercises.first?.exerciseId)
                            Button {
                                withAnimation(.easeInOut(duration: 0.25)) {
                                    selectedExerciseId = ex.exerciseId
                                }
                                Haptics.light()
                            } label: {
                                Text(ex.name)
                                    .font(.pulse(.caption))
                                    .lineLimit(1)
                                    .foregroundColor(isSelected ? Pulse.onFill : .primary)
                                    .padding(.horizontal, 14)
                                    .padding(.vertical, 8)
                                    .background(isSelected ? Pulse.hydration : Pulse.surfaceElevatedFallback)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(PulsePress())
                        }
                    }
                    .padding(.horizontal, 1)
                }

                // Hero stat — the current e1RM front and center, with the
                // exercise name as a small eyebrow label above it rather
                // than repeated in the chip row.
                if let pr {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(selectedExercise?.name.uppercased() ?? "")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .tracking(0.5)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(String(format: "%.1f", pr.bestE1RM))
                                .font(.pulse(size: 36, weight: .bold))
                                .foregroundColor(Pulse.textPrimary)
                                .contentTransition(.numericText())
                            Text(Tr.t("kg e1RM"))
                                .font(.pulse(.bodySm))
                                .foregroundColor(Pulse.textTertiary)
                            Spacer()
                            if let delta = trendDelta {
                                HStack(spacing: 3) {
                                    Image(systemName: delta >= 0 ? "arrow.up.right" : "arrow.forward")
                                        .font(.pulse(size: 13, weight: .bold))
                                    Text(String(format: "%+.1fkg", delta))
                                        .font(.pulse(size: 15, weight: .bold))
                                }
                                .foregroundColor(delta >= 0 ? Pulse.positive : Pulse.textSecondary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background((delta >= 0 ? Pulse.positive : Pulse.textSecondary).opacity(0.12))
                                .clipShape(Capsule())
                            }
                        }
                    }
                    .animation(.easeInOut(duration: 0.25), value: selectedExerciseId)
                }

                if points.count >= 2 {
                    Chart {
                        ForEach(points) { point in
                            AreaMark(
                                x: .value("Date", point.date),
                                y: .value("e1RM", point.bestE1RM)
                            )
                            .foregroundStyle(
                                LinearGradient(
                                    colors: [Pulse.hydration.opacity(0.25), Pulse.hydration.opacity(0.0)],
                                    startPoint: .top, endPoint: .bottom
                                )
                            )
                            .interpolationMethod(.catmullRom)

                            LineMark(
                                x: .value("Date", point.date),
                                y: .value("e1RM", point.bestE1RM)
                            )
                            .foregroundStyle(Pulse.hydration)
                            .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                            .interpolationMethod(.catmullRom)
                        }
                        if let last = points.last {
                            PointMark(
                                x: .value("Date", last.date),
                                y: .value("e1RM", last.bestE1RM)
                            )
                            .foregroundStyle(Pulse.hydration)
                            .symbolSize(70)
                        }
                    }
                    .frame(height: 150)
                    .accessibilityLabel("\(selectedExercise?.name ?? "Exercise") progression")
                    .accessibilityValue("Estimated one rep max \(Int(points.last?.bestE1RM ?? 0)) kilograms, \(points.count) sessions tracked")
                    .chartYAxis {
                        AxisMarks(position: .leading) { value in
                            AxisGridLine().foregroundStyle(Color.secondary.opacity(0.15))
                            AxisValueLabel {
                                if let v = value.as(Double.self) {
                                    Text("\(Int(v))")
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }
                    .chartXAxis {
                        AxisMarks { value in
                            AxisValueLabel {
                                if let date = value.as(Date.self) {
                                    Text(date.formatted(.dateTime.day().month(.abbreviated)))
                                        .font(.pulse(.caption))
                                }
                            }
                        }
                    }
                } else {
                    Text(Tr.t("Log this exercise in at least 2 sessions to see the trend."))
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                        .padding(.vertical, 10)
                }

                // PR strip
                if let pr {
                    HStack(spacing: 8) {
                        PRStat(
                            icon: "scalemass.fill",
                            label: Tr.t("Best Set"),
                            value: Tr.f("%.1fkg × %d", pr.bestWeight, pr.bestWeightReps),
                            color: Pulse.hydration
                        )
                        PRStat(
                            icon: "bolt.fill",
                            label: Tr.t("Est. 1RM"),
                            value: String(format: "%.1fkg", pr.bestE1RM),
                            color: Pulse.warning
                        )
                        PRStat(
                            icon: "square.stack.3d.up.fill",
                            label: Tr.t("Best Volume"),
                            value: String(format: "%.0fkg", pr.bestSessionVolume),
                            color: Pulse.positive
                        )
                    }
                }

                if let projection, abs(projection.weeklyRateKg) >= 0.1 {
                    HStack(alignment: .top, spacing: 6) {
                        Image(systemName: "arrow.up.right.circle")
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                        Text(Tr.f("If this pace continues: ~%.0f kg e1RM in 4 weeks, ~%.0f kg in 8. A straight-line estimate, not a guarantee.", projection.projectedIn4Weeks, projection.projectedIn8Weeks))
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.top, 2)
                }
            }
        }
        .payaCard(padding: 16)
    }
}

struct PRStat: View {
    let icon: String
    let label: String
    let value: String
    let color: Color

    var body: some View {
        VStack(spacing: 5) {
            Image(systemName: icon)
                .font(.pulse(.caption))
                .foregroundColor(color)
            Text(value)
                .font(.pulse(size: 15, weight: .bold))
                .foregroundColor(Pulse.textPrimary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label)
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 10)
        .background(color.opacity(0.08))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }
}

// MARK: - Recent PRs Feed

struct RecentPRsCard: View {

    var sessions: [TrainingSession]

    var events: [ProgressAnalytics.PREvent] {
        Array(ProgressAnalytics.recentPRs(sessions: sessions, daysBack: 30).prefix(4))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Image(systemName: "trophy.fill")
                    .foregroundColor(Pulse.warning)
                Text("Recent Records")
                    .font(.pulse(size: 15, weight: .semibold))
                CardInfoButton(
                    title: Tr.t("Recent Records"),
                    explanation: Tr.t("New personal bests from the last 30 days — heaviest weight, best estimated 1-rep max (Epley formula: weight × (1 + reps/30)), or most reps at a given weight for each exercise.")
                )
                Spacer()
                Text("Last 30 days")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            if events.isEmpty {
                Text("Beat a previous best to land a record here. 🏆")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 6) {
                    ForEach(events) { event in
                        HStack(spacing: 8) {
                            ZStack {
                                Circle()
                                    .fill(Color(hex: event.kind.colorHex).opacity(0.15))
                                    .frame(width: 28, height: 28)
                                Image(systemName: event.kind.icon)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Color(hex: event.kind.colorHex))
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text(event.exerciseName)
                                    .font(.pulse(.caption))
                                    .lineLimit(1)
                                Text(event.kind.label)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                            Spacer()
                            VStack(alignment: .trailing, spacing: 1) {
                                if let reps = event.reps {
                                    Text(Tr.f("%.1fkg × %d", event.value, reps))
                                        .font(.pulse(size: 13, weight: .bold))
                                        .monospacedDigit()
                                } else {
                                    Text(String(format: "%.1fkg", event.value))
                                        .font(.pulse(size: 13, weight: .bold))
                                        .monospacedDigit()
                                }
                                Text(event.date.formatted(.dateTime.day().month(.abbreviated)))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                        }
                    }
                }
            }
        }
        .payaCard(padding: 10)
    }
}

// MARK: - Volume Landmarks

struct VolumeLandmarkCard: View {
    var sessions: [TrainingSession]

    var volumes: [VolumeLandmarkEngine.MuscleVolume] {
        VolumeLandmarkEngine.weeklyVolume(sessions: sessions)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "chart.bar.doc.horizontal")
                    .foregroundColor(Pulse.hydration)
                Text("Weekly Volume vs. Landmarks")
                    .font(.pulse(size: 15, weight: .semibold))
                CardInfoButton(
                    title: Tr.t("Weekly Volume vs. Landmarks"),
                    explanation: Tr.t("Hard sets per muscle this week, plotted against published volume landmarks (MEV = minimum effective volume, MAV = maximum adaptive volume, MRV = maximum recoverable volume — from Schoenfeld's volume-response meta-analyses and Israetel/RP's landmark framework). Under MEV won't grow the muscle much; past MRV adds fatigue without more gain.")
                )
                Spacer()
                Text("Last 7 days")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }

            if volumes.isEmpty {
                Text("Log a week of training and this fills in — hard sets per muscle against published volume landmarks (MEV/MAV/MRV).")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .padding(.vertical, 6)
            } else {
                VStack(spacing: 10) {
                    ForEach(volumes) { mv in
                        VolumeLandmarkRow(mv: mv)
                    }
                }

                HStack(spacing: 12) {
                    legendDot(color: "9CA3AF", label: Tr.t("Under MEV"))
                    legendDot(color: "059669", label: Tr.t("Growing"))
                    legendDot(color: "D97706", label: Tr.t("High"))
                    legendDot(color: "DC2626", label: Tr.t("Excessive"))
                }
                .padding(.top, 2)
            }
        }
        .payaCard(padding: 12)
    }

    private func legendDot(color: String, label: String) -> some View {
        HStack(spacing: 3) {
            Circle().fill(Color(hex: color)).frame(width: 6, height: 6)
            Text(label).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
    }
}

private struct VolumeLandmarkRow: View {
    let mv: VolumeLandmarkEngine.MuscleVolume

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(mv.muscleGroup)
                    .font(.pulse(.caption))
                Spacer()
                Text("\(mv.sets) sets · \(Tr.t(mv.zone.rawValue))")
                    .font(.pulse(.caption))
                    .foregroundColor(Color(hex: mv.zone.colorHex))
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Pulse.surfaceElevatedFallback)
                        .frame(height: 6)
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color(hex: mv.zone.colorHex))
                        .frame(width: geo.size.width * mv.fillFraction, height: 6)
                    Rectangle()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 1, height: 10)
                        .offset(x: geo.size.width * mv.mavLowFraction)
                    Rectangle()
                        .fill(Color.secondary.opacity(0.5))
                        .frame(width: 1, height: 10)
                        .offset(x: geo.size.width * mv.mrvFraction)
                }
            }
            .frame(height: 10)
        }
    }
}

// MARK: - Plateau Flags

struct PlateauCard: View {
    var sessions: [TrainingSession]

    var flags: [PlateauEngine.Flag] {
        Array(PlateauEngine.detect(sessions: sessions).prefix(3))
    }

    var body: some View {
        if !flags.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: "arrow.trianglehead.2.clockwise")
                        .foregroundColor(Pulse.warning)
                    Text(Tr.t("Stalled Lifts"))
                        .font(.pulse(size: 15, weight: .semibold))
                    Spacer()
                }

                VStack(spacing: 6) {
                    ForEach(flags) { flag in
                        HStack(alignment: .top, spacing: 8) {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(flag.exerciseName)
                                    .font(.pulse(.caption))
                                Text(Tr.t(flag.suggestion))
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                                    .lineLimit(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                            Spacer()
                        }
                    }
                }
            }
            .payaCard(padding: 10)
        }
    }
}//
//  ProgressCardsV2.swift
//  Paya
//
//  Created by Emin Huseynzade on 11.07.26.
//

