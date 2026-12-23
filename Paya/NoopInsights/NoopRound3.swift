import SwiftUI
import SwiftData
import UniformTypeIdentifiers

// Emin's round 3 picks (Dec 23): D5 B habit month calendar, D13 B import from
// Hevy / Strong by sharing the export file to Paya (or picking it in the data hub).
// New file only. Idea source: github.com/ryanbr/noop feature list; no code copied.

// MARK: - D5 B Habit month calendar

struct HabitCalendarCard: View {
    @Environment(\.modelContext) private var context
    @State private var logs: [BehaviorLog] = []
    @State private var hrvByDay: [Date: Double] = [:]
    @State private var normal: Double?
    @State private var selected: String?

    private let cal = Calendar.current

    var body: some View {
        VStack(spacing: 0) {   // not Group: an empty Group never runs .task, so a hidden card would never load
            if let tag = selected, let n = normal {
                VStack(alignment: .leading, spacing: 12) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(usedTags, id: \.self) { id in
                                Button { selected = id } label: {
                                    Text(name(id)).font(.pulse(.caption))
                                        .padding(.horizontal, 12).frame(minHeight: 36)
                                        .background(Capsule().fill(id == tag ? Pulse.energy.opacity(0.22) : Color.white.opacity(0.06)))
                                        .foregroundColor(id == tag ? Pulse.energyText : Pulse.textSecondary)
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                    let days = last28
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                        ForEach(days, id: \.self) { d in cell(d, tag: tag, normal: n) }
                    }
                    let tagged = days.filter { has(tag, on: $0) }.compactMap { nextHRV($0) }
                    let bad = tagged.filter { $0 < n }.count
                    HStack {
                        Text(NoopL10n.f("Bad mornings: %d / %d days", bad, tagged.count))
                            .font(.pulse(.headline)).foregroundColor(Pulse.textPrimary)
                        Spacer()
                    }
                    HStack(spacing: 14) {
                        legend(Pulse.critical, NoopL10n.t("bad morning"))
                        legend(Pulse.positive, NoopL10n.t("good morning"))
                    }
                }
                .payaCard(padding: 16)
            }
        }
        .task { await load() }
    }

    private var usedTags: [String] {
        var count: [String: Int] = [:]
        for l in logs { for t in l.tagIds { count[t, default: 0] += 1 } }
        return count.filter { $0.value >= 2 }.sorted { $0.value > $1.value }.map(\.key)
    }

    private var last28: [Date] {
        let today = cal.startOfDay(for: Date())
        return (0..<28).reversed().compactMap { cal.date(byAdding: .day, value: -$0, to: today) }
    }

    private func has(_ tag: String, on d: Date) -> Bool {
        logs.contains { cal.isDate($0.date, inSameDayAs: d) && $0.tagIds.contains(tag) }
    }

    /// The morning after the tagged day decides the colour.
    private func nextHRV(_ d: Date) -> Double? {
        guard let next = cal.date(byAdding: .day, value: 1, to: d) else { return nil }
        return hrvByDay[cal.startOfDay(for: next)]
    }

    private func cell(_ d: Date, tag: String, normal: Double) -> some View {
        let tagged = has(tag, on: d)
        let v = tagged ? nextHRV(d) : nil
        let color: Color = v == nil ? Color.white.opacity(tagged ? 0.25 : 0.06) : (v! >= normal ? Pulse.positive : Pulse.critical)
        return Text("\(cal.component(.day, from: d))")
            .font(.pulse(.caption))
            .frame(maxWidth: .infinity, minHeight: 36)
            .background(RoundedRectangle(cornerRadius: 8).fill(tagged ? color.opacity(0.35) : color))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(tagged ? color : .clear, lineWidth: 2))
            .foregroundColor(tagged ? Pulse.textPrimary : Pulse.textTertiary)
    }

    private func legend(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 6) { Circle().fill(c).frame(width: 8, height: 8); Text(t) }
            .font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
    }

    private func name(_ id: String) -> String {
        guard let def = BehaviorTags.tag(for: id) else { return id }
        return Tr.t(def.label)
    }

    private func load() async {
        logs = BehaviorStore.recentLogs(daysBack: 35, context: context)
        let h = await NoopHistory.load()
        var map: [Date: Double] = [:]
        for d in h { if let v = d.hrv { map[cal.startOfDay(for: d.date)] = v } }
        hrvByDay = map
        let vals = Array(map.values)
        normal = vals.count >= 7 ? vals.reduce(0, +) / Double(vals.count) : nil
        selected = usedTags.first
    }
}

// MARK: - D13 B Import from Hevy / Strong

enum LiftImport {
    enum App: String { case hevy = "Hevy", strong = "Strong" }
    struct Set_ { let weight: Double; let reps: Int; let warmup: Bool }
    struct Exercise_ { let name: String; var sets: [Set_] }
    struct Workout { let date: Date; let title: String; let minutes: Int; var exercises: [Exercise_] }
    struct Result { let app: App; let workouts: [Workout]; let weightsInPounds: Bool }

    /// Detects Hevy or Strong from the header row.
    static func parse(_ text: String) -> Result? {
        let rows = NoopCSV.parse(text)
        guard let head = rows.first?.map({ $0.lowercased().trimmingCharacters(in: .whitespaces) }) else { return nil }
        func col(_ k: String) -> Int? { head.firstIndex(of: k) }
        if let iT = col("exercise_title"), let iS = col("start_time") {
            return Result(app: .hevy, workouts: build(rows: rows.dropFirst(), date: iS, end: col("end_time"), title: col("title"),
                                                     exercise: iT, weight: col("weight_kg") ?? col("weight_lbs"), reps: col("reps"),
                                                     type: col("set_type"), duration: nil),
                          weightsInPounds: col("weight_kg") == nil && col("weight_lbs") != nil)
        }
        if let iE = col("exercise name"), let iD = col("date") {
            return Result(app: .strong, workouts: build(rows: rows.dropFirst(), date: iD, end: nil, title: col("workout name"),
                                                       exercise: iE, weight: col("weight"), reps: col("reps"),
                                                       type: nil, duration: col("duration")),
                          weightsInPounds: false)
        }
        return nil
    }

    private static let formats: [DateFormatter] = ["d MMM yyyy, HH:mm", "yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ssZ", "yyyy-MM-dd HH:mm", "MM/dd/yyyy HH:mm"].map {
        let f = DateFormatter(); f.locale = Locale(identifier: "en_US_POSIX"); f.dateFormat = $0; return f
    }
    private static func date(_ s: String) -> Date? {
        let t = s.trimmingCharacters(in: .whitespaces)
        for f in formats { if let d = f.date(from: t) { return d } }
        return nil
    }

    /// Strong writes duration like "1h 5m" or "45m".
    private static func minutes(_ s: String) -> Int {
        var m = 0
        if let h = s.range(of: #"(\d+)\s*h"#, options: .regularExpression) { m += (Int(s[h].filter(\.isNumber)) ?? 0) * 60 }
        if let mm = s.range(of: #"(\d+)\s*m"#, options: .regularExpression) { m += Int(s[mm].filter(\.isNumber)) ?? 0 }
        return m
    }

    private static func build(rows: ArraySlice<[String]>, date iD: Int, end iEnd: Int?, title iTitle: Int?, exercise iEx: Int,
                              weight iW: Int?, reps iR: Int?, type iType: Int?, duration iDur: Int?) -> [Workout] {
        var order: [String] = [], map: [String: Workout] = [:]
        for r in rows {
            func s(_ i: Int?) -> String { guard let i, i < r.count else { return "" }; return r[i] }
            guard let d = date(s(iD)) else { continue }
            let key = s(iD) + "|" + s(iTitle)
            if map[key] == nil {
                var mins = 0
                if let e = date(s(iEnd)) { mins = max(0, Int(e.timeIntervalSince(d) / 60)) } else if iDur != nil { mins = minutes(s(iDur)) }
                map[key] = Workout(date: d, title: s(iTitle).isEmpty ? "Workout" : s(iTitle), minutes: mins, exercises: [])
                order.append(key)
            }
            let exName = s(iEx).trimmingCharacters(in: .whitespaces)
            guard !exName.isEmpty else { continue }
            let set = Set_(weight: NoopCSV.number(s(iW)) ?? 0, reps: Int(NoopCSV.number(s(iR)) ?? 0),
                           warmup: s(iType).lowercased().contains("warm"))
            if let i = map[key]!.exercises.firstIndex(where: { $0.name == exName }) { map[key]!.exercises[i].sets.append(set) }
            else { map[key]!.exercises.append(Exercise_(name: exName, sets: [set])) }
        }
        return order.compactMap { map[$0] }.sorted { $0.date < $1.date }
    }

    /// Best working-set weight per exercise (records shown after import).
    static func records(_ r: Result, pounds: Bool) -> [(name: String, kg: Double)] {
        var best: [String: Double] = [:]
        for w in r.workouts { for e in w.exercises { for s in e.sets where !s.warmup && s.reps > 0 {
            best[e.name] = max(best[e.name] ?? 0, s.weight * (pounds ? 0.45359237 : 1))
        } } }
        return best.filter { $0.value > 0 }.sorted { $0.value > $1.value }.map { ($0.key, $0.value) }
    }

    /// Saves each workout as a finished Paya session with its sets. Workouts already
    /// imported (same app, start time and title) are skipped, so importing twice is safe.
    @MainActor
    static func save(_ r: Result, pounds: Bool, context: ModelContext) -> Int {
        let pid = ActiveProfile.id
        let existing = Set(((try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate { $0.externalWorkoutId != nil && $0.profileId == pid }))) ?? []).compactMap(\.externalWorkoutId))
        let library = ExerciseDatabase.shared.exercises
        let f = ISO8601DateFormatter()
        var added = 0
        for w in r.workouts {
            let key = "\(r.app.rawValue.lowercased()):\(f.string(from: w.date))|\(w.title)"
            guard !existing.contains(key) else { continue }
            let s = TrainingSession(sessionType: w.title, date: w.date, durationMinutes: w.minutes, isCompleted: true,
                                    notes: NoopL10n.f("Imported from %@", r.app.rawValue))
            s.profileId = pid
            s.sourceRaw = r.app.rawValue.lowercased()
            s.externalWorkoutId = key
            context.insert(s)
            for (i, e) in w.exercises.enumerated() {
                let match = library.first { $0.name.compare(e.name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
                let log = ExerciseLog(exerciseId: match?.id ?? "custom-" + e.name.lowercased().replacingOccurrences(of: " ", with: "-"),
                                      exerciseName: match?.name ?? e.name, orderIndex: i,
                                      muscleGroup: match?.primaryMuscles.first ?? "")
                context.insert(log)
                s.exercises.append(log)
                for (j, st) in e.sets.enumerated() {
                    let set = SetLog(setNumber: j + 1, weightKg: st.weight * (pounds ? 0.45359237 : 1), reps: st.reps, isCompleted: true)
                    set.isWarmUp = st.warmup
                    context.insert(set)
                    log.sets.append(set)
                }
            }
            added += 1
        }
        try? context.save()
        return added
    }
}

struct LiftImportView: View {
    let result: LiftImport.Result
    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var pounds: Bool
    @State private var saved: Int?

    init(result: LiftImport.Result) {
        self.result = result
        _pounds = State(initialValue: result.weightsInPounds)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(NoopL10n.f("From %@", result.app.rawValue)).font(.pulse(.caption)).foregroundColor(Pulse.textTertiary)
            Text(NoopL10n.t("Your history")).font(.pulse(.title)).foregroundColor(Pulse.textPrimary)
            months
            HStack {
                Label("\(LiftImport.records(result, pounds: pounds).count)", systemImage: "trophy.fill")
                Spacer()
                Label("\(result.workouts.count)", systemImage: "dumbbell.fill")
            }
            .font(.pulse(.headline)).foregroundColor(Pulse.textPrimary)
            if result.app == .strong {
                Picker("", selection: $pounds) { Text(NoopL10n.t("kg")).tag(false); Text(NoopL10n.t("lb")).tag(true) }
                    .pickerStyle(.segmented)
            }
            if let n = saved {
                let top = LiftImport.records(result, pounds: pounds).first
                Label(top.map { NoopL10n.f("Carry on: %@ %@ kg", $0.name, String(format: "%.1f", $0.kg)) } ?? NoopL10n.f("%d workouts saved", n),
                      systemImage: "checkmark.circle.fill")
                    .font(.pulse(.headline)).foregroundColor(Pulse.positive)
                Button(NoopL10n.t("Close")) { dismiss() }.buttonStyle(.bordered)
            } else {
                Button { saved = LiftImport.save(result, pounds: pounds, context: context) } label: {
                    Text(NoopL10n.t("Save")).font(.pulse(.headline)).frame(maxWidth: .infinity, minHeight: 50)
                }
                .buttonStyle(.borderedProminent).tint(Pulse.energy)
            }
            Spacer()
        }
        .padding(20)
    }

    /// Workouts per month, last 12 months that have any.
    private var months: some View {
        let cal = Calendar.current
        var count: [Date: Int] = [:]
        for w in result.workouts {
            if let m = cal.date(from: cal.dateComponents([.year, .month], from: w.date)) { count[m, default: 0] += 1 }
        }
        let keys = count.keys.sorted().suffix(12)
        let mx = max(1, count.values.max() ?? 1)
        let f = DateFormatter(); f.dateFormat = "yyyy"
        return VStack(spacing: 4) {
            HStack(alignment: .bottom, spacing: 3) {
                ForEach(Array(keys), id: \.self) { k in
                    RoundedRectangle(cornerRadius: 3).fill(Pulse.energy)
                        .frame(height: max(4, CGFloat(count[k] ?? 0) / CGFloat(mx) * 60)).frame(maxWidth: .infinity)
                }
            }
            .frame(height: 60, alignment: .bottom)
            HStack {
                Text(keys.first.map { f.string(from: $0) } ?? "")
                Spacer()
                Text(keys.last.map { f.string(from: $0) } ?? "")
            }
            .font(.pulse(.micro)).foregroundColor(Pulse.textTertiary)
        }
    }
}

/// Opens LiftImportView when a Hevy or Strong CSV is shared to Paya. Attach once at
/// the app's root: `.noopLiftImportHandler()`. Needs Paya to accept CSV files
/// (Info.plist document type public.comma-separated-values-text).
struct LiftImportHandler: ViewModifier {
    @State private var result: LiftImport.Result?
    @State private var failed = false

    func body(content: Content) -> some View {
        content
            .onOpenURL { url in
                guard url.isFileURL, ["csv", "txt"].contains(url.pathExtension.lowercased()) else { return }
                let ok = url.startAccessingSecurityScopedResource()
                defer { if ok { url.stopAccessingSecurityScopedResource() } }
                if let text = try? String(contentsOf: url, encoding: .utf8), let r = LiftImport.parse(text), !r.workouts.isEmpty {
                    result = r
                } else { failed = true }
            }
            .sheet(isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
                if let r = result { LiftImportView(result: r) }
            }
            .alert(NoopL10n.t("This file is not a Hevy or Strong export"), isPresented: $failed) { Button(NoopL10n.t("OK")) {} }
    }
}

extension View {
    func noopLiftImportHandler() -> some View { modifier(LiftImportHandler()) }
}

/// Picker version for the data hub ("Məlumatını gətir" → Hevy / Strong).
struct LiftImportPickerButton: View {
    let app: LiftImport.App
    @State private var picking = false
    @State private var result: LiftImport.Result?
    @State private var failed = false

    var body: some View {
        Button { picking = true } label: {
            HStack {
                Text(app.rawValue).font(.pulse(.body)).foregroundColor(Pulse.textPrimary)
                Spacer()
                Text(NoopL10n.t("Share or pick the file")).font(.pulse(.caption)).foregroundColor(Pulse.energyText)
            }
            .frame(minHeight: 44)
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.commaSeparatedText, .plainText]) { res in
            guard case .success(let url) = res else { return }
            let ok = url.startAccessingSecurityScopedResource()
            defer { if ok { url.stopAccessingSecurityScopedResource() } }
            if let t = try? String(contentsOf: url, encoding: .utf8), let r = LiftImport.parse(t), !r.workouts.isEmpty { result = r } else { failed = true }
        }
        .sheet(isPresented: Binding(get: { result != nil }, set: { if !$0 { result = nil } })) {
            if let r = result { LiftImportView(result: r) }
        }
        .alert(NoopL10n.t("This file is not a Hevy or Strong export"), isPresented: $failed) { Button(NoopL10n.t("OK")) {} }
    }
}
