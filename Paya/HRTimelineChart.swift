import SwiftUI
import Charts

struct HRTimelineChart: View {
    var samples: [Int]
    var intervalSeconds: Int
    var maxHR: Int
    /// Minutes from the start of the session at which each working set was logged (optional).
    var setMarkers: [Double] = []

    /// Share (0...1) of the session window that has heart-rate data; < 0.9 shows an honest note.
    var coverage: Double? = nil

    struct DataPoint: Identifiable {
        let id = UUID()
        let minute: Double
        let bpm: Int
        /// Continuous run id — a new run starts after every gap so the line is never drawn across missing data.
        let segment: Int
    }

    var dataPoints: [DataPoint] {
        var seg = 0
        var prevIndex: Int? = nil
        var out: [DataPoint] = []
        for (index, bpm) in samples.enumerated() where bpm > 0 {
            // More than ~3 missing buckets in a row = a real gap.
            if let p = prevIndex, index - p > 4 { seg += 1 }
            out.append(DataPoint(minute: Double(index * intervalSeconds) / 60.0, bpm: bpm, segment: seg))
            prevIndex = index
        }
        return out
    }

    var hasGaps: Bool { Set(dataPoints.map(\.segment)).count > 1 }

    /// X-axis spans exactly the recorded data (never a longer, empty tail).
    var maxMinute: Double {
        max(1, dataPoints.last?.minute ?? 1)
    }

    private var singlePoints: [DataPoint] {
        let counts = Dictionary(grouping: dataPoints, by: \.segment)
        return counts.values.filter { $0.count == 1 }.compactMap(\.first)
    }

    var hrAccessibilitySummary: String {
        guard !dataPoints.isEmpty else { return "No data" }
        let peak = dataPoints.map(\.bpm).max() ?? 0
        let avg = dataPoints.map(\.bpm).reduce(0, +) / dataPoints.count
        return "Peak \(peak) beats per minute, average \(avg), over \(Int(maxMinute)) minutes"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Image(systemName: "waveform.path.ecg")
                    .foregroundColor(Pulse.vitals)
                Text("HR Timeline")
                    .font(.pulse(size: 15, weight: .semibold))
                Spacer()
            }

            if dataPoints.isEmpty {
                Text("No HR data recorded this session")
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 40)
            } else {
                Chart {
                    ForEach([
                        ZoneBand(from: 0.5, to: 0.6, color: Pulse.hydration),
                        ZoneBand(from: 0.6, to: 0.7, color: Pulse.positive),
                        ZoneBand(from: 0.7, to: 0.8, color: Pulse.warning),
                        ZoneBand(from: 0.8, to: 0.9, color: Color(hex: "C2410C")),
                        ZoneBand(from: 0.9, to: 1.0, color: Pulse.vitals)
                    ]) { band in
                        RectangleMark(
                            xStart: .value("start", 0.0),
                            xEnd: .value("end", maxMinute),
                            yStart: .value("y1", Double(maxHR) * band.from),
                            yEnd: .value("y2", Double(maxHR) * band.to)
                        )
                        .foregroundStyle(band.color.opacity(0.10))
                    }

                    ForEach(Array(setMarkers.filter { $0 >= 0 && $0 <= maxMinute }.enumerated()), id: \.offset) { _, m in
                        RuleMark(x: .value("Set", m))
                            .foregroundStyle(Pulse.textSecondary.opacity(0.45))
                            .lineStyle(StrokeStyle(lineWidth: 1, dash: [2, 3]))
                    }

                    ForEach(singlePoints) { p in
                        PointMark(x: .value("Minute", p.minute), y: .value("BPM", p.bpm))
                            .foregroundStyle(Pulse.vitals)
                            .symbolSize(14)
                    }

                    ForEach(dataPoints) { point in
                        LineMark(
                            x: .value("Minute", point.minute),
                            y: .value("BPM", point.bpm),
                            series: .value("Run", point.segment)
                        )
                        .foregroundStyle(Pulse.vitals)
                        .lineStyle(StrokeStyle(lineWidth: 2))
                        .interpolationMethod(.catmullRom)
                    }
                }
                .chartXScale(domain: 0...maxMinute)
                .chartPlotStyle { $0.padding(.leading, 2) }
                .frame(height: 180)
                .accessibilityLabel("Heart rate over time")
                .accessibilityValue(hrAccessibilitySummary)
                .chartXAxis {
                    AxisMarks(preset: .aligned, position: .bottom) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let mins = value.as(Double.self) {
                                Text("\(Int(mins))m")
                                    .font(.pulse(.caption))
                            }
                        }
                    }
                }
                .chartYAxis {
                    AxisMarks(preset: .extended, position: .trailing) { value in
                        AxisGridLine()
                        AxisValueLabel {
                            if let bpm = value.as(Int.self) {
                                Text("\(bpm)")
                                    .font(.pulse(.caption))
                            }
                        }
                    }
                }
                if hasGaps || (coverage ?? 1) < 0.9 {
                    Text("Blank stretches mean no heart-rate reading was available (watch off or out of range).")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
                if !setMarkers.isEmpty {
                    Text("Dotted lines = a set was logged")
                        .font(.pulse(.caption))
                        .foregroundColor(Pulse.textTertiary)
                }
            }
        }
        .overlay(alignment: .bottomLeading) { EmptyView() }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 14)
    }
}

struct ZoneBand: Identifiable {
    let id = UUID()
    let from: Double
    let to: Double
    let color: Color
}//
//  HRTimelineChart.swift
//  Paya
//
//  Created by Emin Huseynzade on 05.07.26.
//

