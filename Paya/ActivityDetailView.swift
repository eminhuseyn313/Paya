import SwiftUI
import SwiftData
import Charts
import MapKit

// MARK: - Activity detail (walks, runs, rides, hikes, swims from Apple Health)
//
// One hero (the route map, or the headline numbers when there is no route),
// three tabs under it: Overview, Splits, Insights. Every section hides itself
// when its data is missing, so a swim or an indoor walk shows a shorter page
// instead of empty cards.

enum ActivityTab: String, CaseIterable, Identifiable {
    case overview, splits, insights
    var id: String { rawValue }
    var label: String {
        switch self {
        case .overview: return Tr.t("Overview")
        case .splits: return Tr.t("Splits")
        case .insights: return Tr.t("Insights")
        }
    }
}

struct ActivityDetailView: View {
    let session: TrainingSession

    @Environment(\.dismiss) private var dismiss
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    @State private var detail: ActivityDetail?
    @State private var loading = true
    @State private var notFound = false
    @State private var weather: ActivityWeather?
    @State private var segments: [ActivityMapSegment] = []
    @State private var summaries: [ActivitySummary] = []
    @State private var sessions: [TrainingSession] = []
    @State private var tab: ActivityTab = .overview
    @State private var colorMode: ActivityRouteColorMode = .pace
    @State private var selectedDistance: Double?
    @State private var shareImage: UIImage?
    @State private var showShare = false

    private var kind: ActivityKind {
        detail?.kind ?? ActivityKind(sessionLabel: session.sessionType)
    }

    private var tabs: [ActivityTab] {
        guard let d = detail else { return [.overview] }
        return d.hasRoute ? ActivityTab.allCases : [.overview, .insights]
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Pulse.canvas.ignoresSafeArea()
                ScrollView {
                    VStack(spacing: 16) {
                        hero
                        if let d = detail {
                            headline(d)
                            if tabs.count > 1 { tabPicker }
                            switch tab {
                            case .overview:
                                overview(d)
                                if [.run, .walk, .hike, .ride].contains(kind) { CardiacDriftCard(detail: d) }   // N7 pulse drift
                                if kind == .run {   // Z8: running form from Apple Watch
                                    RunFormCard(start: session.date,
                                                end: session.date.addingTimeInterval(Double(max(1, session.durationMinutes)) * 60))
                                }
                            case .splits: ActivitySplitsTab(detail: d, selectedDistance: $selectedDistance)
                            case .insights:
                                ActivityInsightsTab(detail: d, summaries: summaries, sessions: sessions, goal: appState.profile.goal)
                            }
                        } else if loading {
                            ProgressView().tint(Pulse.textSecondary).padding(.top, 40)
                        } else {
                            fallbackCard
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.bottom, 40)
                }
            }
            .navigationTitle(kind.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if detail?.hasRoute == true {
                        Button { Task { await makeShare() } } label: { Image(systemName: "square.and.arrow.up") }
                            .accessibilityLabel("Share activity")
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(Tr.t("Close")) { dismiss() }.fontWeight(.semibold)
                }
            }
        }
        .task { await load() }
        .sheet(isPresented: $showShare) {
            if let img = shareImage {
                ActivityShareSheet(image: img)
            }
        }
    }

    // MARK: Loading

    private func load() async {
        guard let id = session.externalWorkoutId else { loading = false; notFound = true; return }
        let female = appState.profile.sexRaw.lowercased() == "female"
        let maxHR = Double(LiveHRManager.shared.maxHR)
        let cutoff = Calendar.current.date(byAdding: .day, value: -45, to: session.date) ?? session.date
        let pid = ActiveProfile.id
        let descriptor = FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= cutoff && $0.isCompleted == true }
        )
        sessions = (try? modelContext.fetch(descriptor)) ?? []

        guard let d = await ActivityLoader.load(workoutId: id, female: female, maxHR: maxHR) else {
            loading = false
            notFound = true
            return
        }
        detail = d
        segments = ActivityMapBuilder.segments(detail: d)
        if d.hasRoute { colorMode = d.hrSamples.isEmpty ? .plain : .pace }
        loading = false

        ActivitySummaryStore.upsert(ActivitySummary(d))
        summaries = ActivitySummaryStore.all()

        // Weather (cached per workout). Only the rounded start point goes out.
        if let c = d.startCoordinate {
            weather = await ActivityWeatherService.weather(
                workoutId: id, latitude: c.latitude, longitude: c.longitude,
                start: d.start, end: d.end, health: d.weatherFromHealth)
        } else {
            weather = d.weatherFromHealth
        }

        // Older activities for records/trends; runs in the background of the open screen.
        await ActivityBackfill.run(female: female, maxHR: maxHR)
        summaries = ActivitySummaryStore.all()
    }

    private func makeShare() async {
        guard let d = detail else { return }
        let map = await ActivityMapSnapshot.render(detail: d, size: CGSize(width: 320, height: 300), scale: 3)
        let card = ActivityShareCard(
            title: title(for: d), dateText: d.start.formatted(.dateTime.day().month(.abbreviated).year()),
            kind: d.kind, distance: heroValues(d).first?.value ?? "", distanceUnit: heroValues(d).first?.unit ?? "",
            stats: heroValues(d).dropFirst().map { ($0.label, $0.value + ($0.unit.isEmpty ? "" : " " + $0.unit)) },
            map: map)
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        shareImage = renderer.uiImage
        showShare = shareImage != nil
    }

    // MARK: Hero

    @ViewBuilder
    private var hero: some View {
        if let d = detail, d.hasRoute {
            ZStack(alignment: .topLeading) {
                ActivityMapView(
                    detail: d, segments: segments, mode: colorMode,
                    selectedDistance: tab == .splits ? selectedDistance : nil)
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                    .overlay(RoundedRectangle(cornerRadius: 20).stroke(Pulse.ink.opacity(0.08), lineWidth: 0.5))

                HStack(spacing: 6) {
                    ForEach(ActivityRouteColorMode.allCases.filter { $0 != .heart || !d.hrSamples.isEmpty }) { m in
                        Button { colorMode = m } label: {
                            Text(m.label)
                                .font(.pulse(.caption))
                                .foregroundColor(colorMode == m ? .black : Pulse.textPrimary)
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(colorMode == m ? Color.white : Color.black.opacity(0.55)))

.frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
}
                    }
                }
                .padding(10)
            }
        } else if let d = detail {
            noRouteHero(d)
        } else {
            RoundedRectangle(cornerRadius: 20).fill(Pulse.surfaceFallback).frame(height: 160)
        }
    }

    private func noRouteHero(_ d: ActivityDetail) -> some View {
        ZStack {
            LinearGradient(colors: [d.kind.color.opacity(0.35), Pulse.surfaceFallback], startPoint: .topLeading, endPoint: .bottomTrailing)
            Image(systemName: d.kind.icon)
                .font(.system(size: 90, weight: .light))
                .foregroundColor(d.kind.color.opacity(0.35))
                .frame(maxWidth: .infinity, alignment: .trailing)
                .padding(.trailing, 24)
            VStack(alignment: .leading, spacing: 4) {
                Spacer()
                Text(d.isIndoor ? Tr.t("Indoor activity, no route") : (d.kind.canHaveRoute ? Tr.t("No route saved for this activity") : " "))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
        }
        .frame(height: 130)
        .clipShape(RoundedRectangle(cornerRadius: 20))
        .overlay(RoundedRectangle(cornerRadius: 20).stroke(Pulse.ink.opacity(0.08), lineWidth: 0.5))
    }

    // MARK: Headline numbers

    private struct HeroValue { let label: String; let value: String; let unit: String }

    private func heroValues(_ d: ActivityDetail) -> [HeroValue] {
        var out: [HeroValue] = []
        switch d.kind {
        case .swim:
            if let m = d.distanceMeters {
                out.append(.init(label: Tr.t("Distance"), value: "\(Int(m.rounded()))", unit: "m"))
                out.append(.init(label: Tr.t("Time"), value: ActivityUnits.clock(d.movingSeconds), unit: ""))
                out.append(.init(label: Tr.t("Pace"), value: ActivityUnits.clock(d.movingSeconds / m * 100), unit: "/100 m"))
            }
        default:
            if let m = d.distanceMeters, m > 0 {
                out.append(.init(label: Tr.t("Distance"), value: ActivityUnits.distance(m), unit: ActivityUnits.distanceUnit))
                out.append(.init(label: Tr.t("Moving time"), value: ActivityUnits.clock(d.movingSeconds), unit: ""))
                if d.kind.usesSpeed {
                    out.append(.init(label: Tr.t("Avg speed"), value: ActivityUnits.speed(metersPerSecond: m / d.movingSeconds), unit: ActivityUnits.speedUnit))
                } else if d.kind.usesPace {
                    out.append(.init(label: Tr.t("Avg pace"), value: ActivityUnits.pace(secPerKm: d.movingSeconds / m * 1000), unit: ActivityUnits.paceUnit))
                }
            }
        }
        if out.isEmpty {
            out.append(.init(label: Tr.t("Duration"), value: ActivityUnits.clock(d.movingSeconds), unit: ""))
            if let k = d.activeKcal { out.append(.init(label: Tr.t("Active energy"), value: "\(Int(k.rounded()))", unit: "kcal")) }
            if let h = d.avgHR { out.append(.init(label: Tr.t("Avg HR"), value: "\(h)", unit: "bpm")) }
        }
        return out
    }

    private func title(for d: ActivityDetail) -> String {
        let h = Calendar.current.component(.hour, from: d.start)
        let part: String
        switch h {
        case 5..<12: part = Tr.t("Morning")
        case 12..<17: part = Tr.t("Afternoon")
        case 17..<21: part = Tr.t("Evening")
        default: part = Tr.t("Night")
        }
        return "\(part) \(d.kind.title)"
    }

    private func headline(_ d: ActivityDetail) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title(for: d))
                    .font(.pulse(size: 22, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
                Text(d.start.formatted(.dateTime.weekday(.wide).day().month(.wide).hour().minute()))
                    .font(.pulse(.caption))
                    .foregroundColor(Pulse.textTertiary)
            }
            HStack(alignment: .firstTextBaseline, spacing: 0) {
                ForEach(Array(heroValues(d).enumerated()), id: \.offset) { i, v in
                    VStack(alignment: .leading, spacing: 2) {
                        HStack(alignment: .firstTextBaseline, spacing: 3) {
                            Text(v.value)
                                .font(.pulse(size: i == 0 ? 34 : 24, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                                .monospacedDigit()
                                .minimumScaleFactor(0.7)
                                .lineLimit(1)
                            if !v.unit.isEmpty {
                                Text(v.unit)
                                    .font(.pulse(.caption))
                                    .foregroundColor(Pulse.textTertiary)
                            }
                        }
                        Text(v.label)
                            .font(.pulse(.caption))
                            .foregroundColor(Pulse.textTertiary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var tabPicker: some View {
        Picker("", selection: $tab) {
            ForEach(tabs) { Text($0.label).tag($0) }
        }
        .pickerStyle(.segmented)
    }

    // MARK: Overview

    private func overview(_ d: ActivityDetail) -> some View {
        VStack(spacing: 14) {
            statsGrid(d)
            ActivityEffortCard(detail: d, history: summaries, maxHR: Double(LiveHRManager.shared.maxHR))
            if let w = weather { ActivityWeatherCard(weather: w) }
            if !d.hasRoute, d.hrSamples.count > 4 { ActivityHRTimeCard(detail: d) }
            if d.zoneSeconds.reduce(0, +) > 120 { ActivityZonesCard(detail: d, maxHR: Double(LiveHRManager.shared.maxHR)) }
        }
    }

    private struct StatItem: Identifiable { let id = UUID(); let label: String; let value: String; let unit: String }

    private func stats(_ d: ActivityDetail) -> [StatItem] {
        var s: [StatItem] = []
        if d.elapsedSeconds - d.movingSeconds > 60 {
            s.append(.init(label: Tr.t("Elapsed time"), value: ActivityUnits.clock(d.elapsedSeconds), unit: ""))
        }
        if d.hasRoute {
            if let best = d.bestEfforts[ActivityUnits.unitLength], d.kind.usesPace {
                s.append(.init(label: Tr.f("Best %@", ActivityUnits.distanceUnit), value: ActivityUnits.clock(best), unit: ""))
            }
            if d.kind.usesSpeed, let top = d.profile.compactMap(\.speed).max() {
                s.append(.init(label: Tr.t("Top speed"), value: ActivityUnits.speed(metersPerSecond: top), unit: ActivityUnits.speedUnit))
            }
        }
        if let e = d.elevationGain, d.hasRoute || e > 0 {
            s.append(.init(label: Tr.t("Elevation gain"), value: ActivityUnits.elevation(e), unit: ""))
        }
        if let h = d.avgHR { s.append(.init(label: Tr.t("Avg HR"), value: "\(h)", unit: "bpm")) }
        if let h = d.maxHR { s.append(.init(label: Tr.t("Max HR"), value: "\(h)", unit: "bpm")) }
        if let k = d.activeKcal, k > 0 { s.append(.init(label: Tr.t("Active energy"), value: "\(Int(k.rounded()))", unit: "kcal")) }
        if let c = d.stepsPerMinute { s.append(.init(label: Tr.t("Cadence"), value: "\(Int(c.rounded()))", unit: "spm")) }
        if let c = d.cadenceRPM { s.append(.init(label: Tr.t("Cadence"), value: "\(Int(c.rounded()))", unit: "rpm")) }
        if let l = d.poolLaps { s.append(.init(label: Tr.t("Laps"), value: "\(l)", unit: "")) }
        if let t = weather?.temperatureC { s.append(.init(label: Tr.t("Temperature"), value: ActivityUnits.temperature(t), unit: "")) }
        if let h = weather?.humidity { s.append(.init(label: Tr.t("Humidity"), value: "\(Int(h.rounded()))", unit: "%")) }
        return s
    }

    private func statsGrid(_ d: ActivityDetail) -> some View {
        let items = stats(d)
        return Group {
            if !items.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: HomeSpace.gridGap), GridItem(.flexible(), spacing: HomeSpace.gridGap), GridItem(.flexible(), spacing: HomeSpace.gridGap)], spacing: HomeSpace.gridGap) {
                    ForEach(items) { item in
                        VStack(alignment: .leading, spacing: 3) {
                            HStack(alignment: .firstTextBaseline, spacing: 2) {
                                Text(item.value)
                                    .font(.pulse(size: 17, weight: .bold, design: .rounded))
                                    .foregroundColor(Pulse.textPrimary)
                                    .monospacedDigit()
                                    .minimumScaleFactor(0.7)
                                    .lineLimit(1)
                                if !item.unit.isEmpty {
                                    Text(item.unit).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                                }
                            }
                            Text(item.label)
                                .font(.pulse(.caption))
                                .foregroundColor(Pulse.textTertiary)
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 14).fill(Pulse.surfaceFallback))
                    }
                }
            }
        }
    }

    private var fallbackCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(notFound ? Tr.t("Details are not available for this activity") : "")
                .font(.pulse(.bodySm))
                .foregroundColor(Pulse.textPrimary)
            Text("Paya could not read this workout from Apple Health. Check that Paya has permission to read workouts and routes in Settings, Health, Data Access.")
                .font(.pulse(.caption))
                .foregroundColor(Pulse.textTertiary)
            HStack(spacing: 14) {
                Label("\(session.durationMinutes) min", systemImage: "clock")
                if let hr = session.sessionAvgHR { Label("\(hr) bpm avg", systemImage: "heart.fill") }
            }
            .font(.pulse(.caption))
            .foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .payaCard(padding: 16)
    }
}

// MARK: - Share sheet

struct ActivityShareSheet: View {
    let image: UIImage
    @Environment(\.dismiss) private var dismiss
    var body: some View {
        NavigationStack {
            VStack(spacing: 16) {
                Image(uiImage: image).resizable().scaledToFit().clipShape(RoundedRectangle(cornerRadius: 16)).padding()
                ShareLink(item: Image(uiImage: image), preview: SharePreview("Activity", image: Image(uiImage: image))) {
                    Label("Share", systemImage: "square.and.arrow.up")
                        .font(.pulse(size: 15, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 12)
                        .background(Capsule().fill(Pulse.energy)).foregroundColor(Pulse.onFill)
                }
                .padding(.horizontal)
                Spacer()
            }
            .background(Pulse.canvas.ignoresSafeArea())
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button(Tr.t("Close")) { dismiss() } } }
        }
        .environment(\.colorScheme, .dark)   // Dec 27: poster sheet stays dark, but no longer flips the rest of the app (was preferredColorScheme)
    }
}

// MARK: - Effort

struct ActivityEffortCard: View {
    let detail: ActivityDetail
    let history: [ActivitySummary]
    let maxHR: Double

    var body: some View {
        if let trimp = detail.trimp, let avg = detail.avgHR {
            let intensity = ActivityAnalyzer.intensity(avgHR: Double(avg), maxHR: maxHR)
            let comparison = ActivityInsightsEngine.effortComparison(current: detail, history: history)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Effort").font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                    Spacer()
                    Text(intensity.label)
                        .font(.pulse(size: 13, weight: .bold))
                        .foregroundColor(intensity.color)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(intensity.color.opacity(0.14)).clipShape(Capsule())
                }
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(trimp.rounded()))")
                        .font(.pulse(size: 40, weight: .bold, design: .rounded))
                        .foregroundColor(Pulse.textPrimary)
                    Text("training load")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                Text("Average \(avg) bpm, about \(Int((Double(avg) / maxHR * 100).rounded()))% of your max heart rate.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                if let c = comparison {
                    HStack(spacing: 8) {
                        Image(systemName: "chart.bar.fill").foregroundColor(detail.kind.color)
                        Text(comparisonText(c))
                            .font(.pulse(.caption)).foregroundColor(Pulse.textPrimary)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(RoundedRectangle(cornerRadius: 12).fill(detail.kind.color.opacity(0.12)))
                } else {
                    Text("Do a few more \(detail.kind.plural) with your watch and Paya will show how this one compares.")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                Text("Same method as your training load elsewhere in Paya (Banister 1991). Intensity bands follow ACSM (Garber 2011). It is relative to your own heart-rate range, not a medical measure.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
            .payaCard(padding: 16)
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text("Effort").font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                Text("No heart-rate data for this activity. Wear your Apple Watch during the activity to see effort and zones.")
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .payaCard(padding: 16)
        }
    }

    private func comparisonText(_ c: ActivityInsightsEngine.EffortComparison) -> String {
        if c.percentile >= 50 {
            return Tr.f("Harder than %ld%% of your last %ld %@", c.percentile, c.sampleCount, detail.kind.plural)
        }
        return Tr.f("Easier than %ld%% of your last %ld %@", 100 - c.percentile, c.sampleCount, detail.kind.plural)
    }
}

// MARK: - Weather

struct ActivityWeatherCard: View {
    let weather: ActivityWeather

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Image(systemName: weather.symbol)
                    .font(.system(size: 28))
                    .foregroundColor(Pulse.nutrition)
                    .symbolRenderingMode(.multicolor)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        if let t = weather.temperatureC {
                            Text(ActivityUnits.temperature(t))
                                .font(.pulse(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(Pulse.textPrimary)
                        }
                        if let c = weather.conditionLabel {
                            Text(c).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                        }
                    }
                    HStack(spacing: 10) {
                        if let a = weather.apparentC { Text("Feels \(ActivityUnits.temperature(a))") }
                        if let h = weather.humidity { Text("Humidity \(Int(h.rounded()))%") }
                        if let w = weather.windKmh { Text("Wind \(ActivityUnits.wind(w))") }
                        if let p = weather.precipitationMm, p >= 0.2 { Text(Tr.f("Rain %.1f mm", p)) }
                    }
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
                Spacer()
            }
            if let note = weather.note {
                Text(note).font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
            }
            Text(weather.source == "apple" ? "From the workout recorded by Apple Watch." : "Weather data by Open-Meteo, looked up for your start point (rounded to about 1 km).")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 16)
    }
}

// MARK: - Zones and HR over time

struct ActivityZonesCard: View {
    let detail: ActivityDetail
    let maxHR: Double

    private let names = ["Zone 1", "Zone 2", "Zone 3", "Zone 4", "Zone 5"]
    private let colors: [Color] = [Pulse.recovery, Pulse.positive, Pulse.nutrition, Pulse.energy, Pulse.ai]

    var body: some View {
        let total = max(1, detail.zoneSeconds.reduce(0, +))
        VStack(alignment: .leading, spacing: 10) {
            Text("Time in heart-rate zones").font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
            ForEach(0..<5, id: \.self) { i in
                HStack(spacing: 8) {
                    Text(names[i]).font(.pulse(.caption)).foregroundColor(Pulse.text(on: colors[i])).frame(width: 60, alignment: .leading)
                    GeometryReader { geo in
                        RoundedRectangle(cornerRadius: 3).fill(colors[i])
                            .frame(width: max(2, geo.size.width * detail.zoneSeconds[i] / total))
                    }
                    .frame(height: 12)
                    Text(ActivityUnits.duration(detail.zoneSeconds[i]))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                        .frame(width: 52, alignment: .trailing)
                }
            }
            Text("Zones are percentages of your max heart rate (\(Int(maxHR)) bpm): Zone 2 is 60-70%, an easy conversational effort.")
                .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
        }
        .payaCard(padding: 16)
    }
}

struct ActivityHRTimeCard: View {
    let detail: ActivityDetail

    var body: some View {
        let start = detail.start
        let pts = detail.hrSamples.enumerated().filter { $0.offset % max(1, detail.hrSamples.count / 200) == 0 }.map { $0.element }
        VStack(alignment: .leading, spacing: 8) {
            Text("Heart rate").font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
            Chart {
                ForEach(Array(pts.enumerated()), id: \.offset) { _, p in
                    LineMark(x: .value("Minute", p.date.timeIntervalSince(start) / 60), y: .value("bpm", p.bpm))
                        .foregroundStyle(Pulse.vitals)
                        .interpolationMethod(.catmullRom)
                }
            }
            .chartYScale(domain: .automatic(includesZero: false))
            .frame(height: 140)
        }
        .payaCard(padding: 16)
    }
}

// MARK: - Splits tab

enum ActivityChartMetric: String, CaseIterable, Identifiable {
    case pace, heart, elevation
    var id: String { rawValue }
}

struct ActivitySplitsTab: View {
    let detail: ActivityDetail
    @Binding var selectedDistance: Double?

    @State private var metric: ActivityChartMetric = .pace
    @State private var selX: Double?

    private var unit: Double { ActivityUnits.unitLength }

    private func label(_ m: ActivityChartMetric) -> String {
        switch m {
        case .pace: return detail.kind.usesSpeed ? Tr.t("Speed") : Tr.t("Pace")
        case .heart: return Tr.t("Heart rate")
        case .elevation: return Tr.t("Elevation")
        }
    }

    private func value(_ p: ActivityProfilePoint) -> Double? {
        switch metric {
        case .pace:
            guard let s = p.speed, s > 0.3 else { return nil }
            if detail.kind.usesSpeed { return s * 3600 / unit }
            return min(1500, 1000 / s * (unit / 1000))   // seconds per chosen unit
        case .heart: return p.hr
        case .elevation: return p.altitude.map { ActivityUnits.useMiles ? $0 * 3.28084 : $0 }
        }
    }

    private var available: [ActivityChartMetric] {
        ActivityChartMetric.allCases.filter { m in
            switch m {
            case .heart: return detail.profile.contains { $0.hr != nil }
            default: return true
            }
        }
    }

    private var selectedPoint: ActivityProfilePoint? {
        guard let x = selX else { return nil }
        let d = x * unit
        return detail.profile.min { abs($0.distance - d) < abs($1.distance - d) }
    }

    private func formatted(_ v: Double) -> String {
        switch metric {
        case .pace: return detail.kind.usesSpeed ? num1(v) : ActivityUnits.clock(v)
        case .heart: return "\(Int(v.rounded()))"
        case .elevation: return "\(Int(v.rounded()))"
        }
    }

    private var unitLabel: String {
        switch metric {
        case .pace: return detail.kind.usesSpeed ? ActivityUnits.speedUnit : ActivityUnits.paceUnit
        case .heart: return "bpm"
        case .elevation: return ActivityUnits.useMiles ? "ft" : "m"
        }
    }

    var body: some View {
        VStack(spacing: 14) {
            chartCard
            splitsTable
        }
        .onChange(of: selX) { _, new in
            selectedDistance = new.map { $0 * unit }
        }
    }

    private var chartCard: some View {
        let pts = detail.profile.compactMap { p -> (Double, Double)? in
            guard let v = value(p) else { return nil }
            return (p.distance / unit, v)
        }
        let color: Color = metric == .heart ? Pulse.vitals : (metric == .elevation ? Pulse.hydration : detail.kind.color)
        return VStack(alignment: .leading, spacing: 10) {
            Picker("", selection: $metric) {
                ForEach(available) { Text(label($0)).tag($0) }
            }
            .pickerStyle(.segmented)

            HStack(alignment: .firstTextBaseline, spacing: 4) {
                if let p = selectedPoint, let v = value(p) {
                    Text(formatted(v)).font(.pulse(size: 24, weight: .bold, design: .rounded)).foregroundColor(Pulse.textPrimary)
                    Text(unitLabel).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                    Spacer()
                    Text(String(format: "%.2f %@", p.distance / unit, ActivityUnits.distanceUnit))
                        .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                } else {
                    Text("Drag across the chart to see each point on the map")
                        .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
                }
            }
            .frame(height: 30)

            if pts.count > 3 {
                Chart {
                    ForEach(Array(pts.enumerated()), id: \.offset) { _, p in
                        LineMark(x: .value("Distance", p.0), y: .value("Value", p.1))
                            .foregroundStyle(color)
                            .interpolationMethod(.catmullRom)
                        AreaMark(x: .value("Distance", p.0), y: .value("Value", p.1))
                            .foregroundStyle(LinearGradient(colors: [color.opacity(0.25), .clear], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.catmullRom)
                    }
                    if let x = selX {
                        RuleMark(x: .value("Selected", x))
                            .foregroundStyle(Pulse.ink.opacity(0.5))
                    }
                }
                .chartXSelection(value: $selX)
                .chartYScale(domain: metric == .pace && !detail.kind.usesSpeed
                             ? .automatic(includesZero: false, reversed: true)
                             : .automatic(includesZero: false))
                .chartYAxis {
                    AxisMarks(position: .leading) { v in
                        AxisGridLine().foregroundStyle(Pulse.ink.opacity(0.08))
                        AxisValueLabel {
                            if let d = v.as(Double.self) { Text(formatted(d)).font(.pulse(.caption)) }
                        }
                    }
                }
                .chartXAxisLabel(ActivityUnits.distanceUnit, alignment: .trailing)
                .frame(height: 180)
            } else {
                Text("Not enough data for this chart").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            }
        }
        .payaCard(padding: 16)
    }

    private var splitsTable: some View {
        let splits = detail.splits
        let full = splits.filter { !$0.isPartial }
        let fastest = full.min { $0.seconds < $1.seconds }?.index
        let slowest = full.max { $0.seconds < $1.seconds }?.index
        let maxSpeed = splits.map(\.metersPerSecond).max() ?? 1
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Splits per \(ActivityUnits.distanceUnit)").font(.pulse(.bodySm)).foregroundColor(Pulse.textPrimary)
                Spacer()
            }
            if splits.isEmpty {
                Text("Splits appear after the first \(ActivityUnits.distanceUnit).").font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            } else {
                HStack(spacing: 8) {
                    Text(ActivityUnits.distanceUnit.uppercased()).frame(width: 36, alignment: .leading)
                    Text(detail.kind.usesSpeed ? "SPEED" : "PACE").frame(width: 56, alignment: .leading)
                    Spacer()
                    Text("HR").frame(width: 40, alignment: .trailing)
                    Text("ELEV").frame(width: 56, alignment: .trailing)
                }
                .font(.pulse(size: 13, weight: .bold)).foregroundColor(Pulse.textTertiary)

                ForEach(splits) { s in
                    let tint: Color = s.index == fastest ? Pulse.positive : (s.index == slowest ? Pulse.hydration : detail.kind.color)
                    HStack(spacing: 8) {
                        Text(s.isPartial ? String(format: "%.2f", s.distance / unit) : "\(s.index)")
                            .font(.pulse(.caption)).foregroundColor(Pulse.textSecondary)
                            .frame(width: 36, alignment: .leading)
                        Text(detail.kind.usesSpeed ? ActivityUnits.speed(metersPerSecond: s.metersPerSecond) : ActivityUnits.pace(secPerKm: s.secPerKm))
                            .font(.pulse(size: 13, weight: .bold, design: .rounded)).monospacedDigit()
                            .foregroundColor(Pulse.textPrimary)
                            .frame(width: 56, alignment: .leading)
                        GeometryReader { geo in
                            RoundedRectangle(cornerRadius: 3).fill(tint.opacity(0.85))
                                .frame(width: max(4, geo.size.width * s.metersPerSecond / maxSpeed))
                        }
                        .frame(height: 10)
                        Text(s.avgHR.map(String.init) ?? "—")
                            .font(.pulse(.caption)).monospacedDigit().foregroundColor(Pulse.textTertiary)
                            .frame(width: 40, alignment: .trailing)
                        Text(ActivityUnits.elevation(s.elevationGain))
                            .font(.pulse(.caption)).monospacedDigit().foregroundColor(Pulse.textTertiary)
                            .frame(width: 56, alignment: .trailing)
                    }
                    .padding(.vertical, 3)
                }
                if fastest != nil {
                    HStack(spacing: 12) {
                        HStack(spacing: 4) { Circle().fill(Pulse.positive).frame(width: 6, height: 6); Text("Fastest") }
                        HStack(spacing: 4) { Circle().fill(Pulse.hydration).frame(width: 6, height: 6); Text("Slowest") }
                    }
                    .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary).padding(.top, 2)
                }
            }
        }
        .payaCard(padding: 16)
    }
}
