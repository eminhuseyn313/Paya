// Backlog wave 6 (Emin's picks, Dec 23):
//   1A  Puls cards as two dials: heart load this week vs your usual, and heart-rate recovery
//   2A  Crew feed: today's finished workouts as a list, clap per person
//   3B  Gym Duo year race: two running lines, who is ahead month by month
//   4B  Targets explained: a plate (protein / fat / carbs) around today's calories, goal switch
//   5B  Rest days: workout-linked supplements move to one morning time with a reminder
//       (logic lives in DoseStore + DoseReminders; RestDayDoses below holds the time)
// Nothing existing is removed: the old tiles and cards stay where they were.

import SwiftUI
import SwiftData

// MARK: - 1A Puls dials

struct PulseGaugesCard: View {
    let sessions: [TrainingSession]
    @State private var weeksAgo = 0

    private struct Reading { let p: Double; let label: String; let tint: Color; let sub: String }

    private func range(_ offset: Int) -> (Date, Date) {
        let cal = GymWeek.calendar
        let start = cal.date(byAdding: .day, value: -7 * offset, to: GymWeek.start()) ?? .now
        return (start, cal.date(byAdding: .day, value: 7, to: start) ?? .now)
    }

    private func weekLoad(_ offset: Int) -> Double {
        let (a, b) = range(offset)
        return sessions.filter { $0.isCompleted && $0.date >= a && $0.date < b }
            .compactMap(\.sessionTrimpScore).reduce(0, +)
    }

    /// This week's heart load against the 4 weeks before it. 0.8 to 1.3 counts as your usual.
    private func load(_ offset: Int) -> Reading? {
        let past = (offset + 1...offset + 4).map(weekLoad).filter { $0 > 0 }
        guard !past.isEmpty else { return nil }
        let usual = past.reduce(0, +) / Double(past.count)
        let ratio = weekLoad(offset) / max(1, usual)
        let label: String, tint: Color
        switch ratio {
        case ..<0.8: label = W3.t("Low"); tint = Pulse.positive
        case ..<1.3: label = W3.t("Normal"); tint = Pulse.positive
        case ..<1.6: label = W3.t("High"); tint = Pulse.warning
        default: label = W3.t("High"); tint = Pulse.critical
        }
        return Reading(p: min(1, ratio / 2), label: label, tint: tint, sub: W3.t("load"))
    }

    /// Latest one-minute heart-rate drop up to the end of that week. Bigger drop = better.
    private func recovery(_ offset: Int) -> Reading? {
        let end = range(offset).1
        guard let hrr = sessions.filter({ $0.date < end }).sorted(by: { $0.date < $1.date })
            .compactMap(\.hrRecovery60).last else { return nil }
        let label: String, tint: Color
        switch hrr {
        case 25...: label = W3.t("Good"); tint = Pulse.positive
        case 13..<25: label = W3.t("Fair"); tint = Pulse.warning
        default: label = W3.t("Slow"); tint = Pulse.critical
        }
        return Reading(p: 1 - min(1, Double(hrr) / 40), label: label, tint: tint, sub: W3.f("recovery · %lld bpm", hrr))
    }

    var body: some View {
        let l = load(weeksAgo), r = recovery(weeksAgo)
        if load(0) != nil || recovery(0) != nil {
            VStack(spacing: 12) {
                HStack {
                    Text(W3.t("Heart").uppercased())
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    Spacer()
                }
                HStack(spacing: 12) {
                    dial(l)
                    dial(r)
                }
                Picker("", selection: $weeksAgo) {
                    Text(W3.t("This week")).tag(0)
                    Text(W3.t("2 weeks ago")).tag(2)
                }
                .pickerStyle(.segmented)
                Text(W3.t("Needle in green = your usual, in red = too much"))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
                    .multilineTextAlignment(.center)
            }
            .pulseSurface()
        }
    }

    @ViewBuilder private func dial(_ r: Reading?) -> some View {
        VStack(spacing: 4) {
            Dial(p: r?.p)
                .frame(height: 84)
            Text(verbatim: r?.label ?? "–")
                .font(.pulse(size: 20, weight: .bold))
                .foregroundColor(r?.tint ?? Pulse.textTertiary)
            Text(verbatim: r?.sub ?? W3.t("No data yet"))
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(r?.sub ?? "") \(r?.label ?? "")"))
    }

    /// Half circle from green (left) to red (right) with a needle.
    private struct Dial: View {
        let p: Double?
        var body: some View {
            Canvas { ctx, size in
                let lw: CGFloat = 12
                let r = min(size.width / 2, size.height) - lw / 2 - 2
                let c = CGPoint(x: size.width / 2, y: size.height - 4)
                func pt(_ t: Double, _ rad: CGFloat) -> CGPoint {
                    let a = Double.pi * (1 - t)      // t 0 = left, 1 = right, over the top
                    return CGPoint(x: c.x + CGFloat(cos(a)) * rad, y: c.y - CGFloat(sin(a)) * rad)
                }
                var arc = Path()
                arc.move(to: pt(0, r))
                for i in 1...48 { arc.addLine(to: pt(Double(i) / 48, r)) }
                ctx.stroke(arc,
                           with: .linearGradient(Gradient(colors: [Pulse.positive, Pulse.warning, Pulse.critical]),
                                                 startPoint: CGPoint(x: c.x - r, y: 0), endPoint: CGPoint(x: c.x + r, y: 0)),
                           style: StrokeStyle(lineWidth: lw, lineCap: .round, lineJoin: .round))
                if let p {
                    var needle = Path()
                    needle.move(to: c)
                    needle.addLine(to: pt(max(0, min(1, p)), r - 10))
                    ctx.stroke(needle, with: .color(Pulse.textPrimary), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 6, y: c.y - 6, width: 12, height: 12)), with: .color(Pulse.textPrimary))
                }
            }
        }
    }
}

// MARK: - 2A Crew feed: today list

struct CrewTodayFeed: View {
    @State private var crew = CrewService.shared
    @State private var status = CrewStatusService.shared

    var body: some View {
        let today = CrewDay.key(.now)
        let done = crew.people.filter { $0.trained(on: today) }
            .sorted { ($0.days[today]?.sessionAt ?? .distantPast) > ($1.days[today]?.sessionAt ?? .distantPast) }
        if crew.crew != nil, crew.people.count >= 2 {
            VStack(alignment: .leading, spacing: 10) {
                Text(W3.t("Today · crew").uppercased())
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                if done.isEmpty {
                    Text(W3.t("No workouts yet today"))
                        .font(.pulse(size: 15))
                        .foregroundColor(Pulse.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                ForEach(done) { p in row(p, today: today) }
                Text(W3.t("Starts fresh at midnight"))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textTertiary)
                    .frame(maxWidth: .infinity)
            }
            .pulseSurface()
        }
    }

    private func kind(_ p: CrewPerson, today: String) -> SplitKind {
        if let raw = status.status(p.id)?.todayFocus, let k = SplitKind(rawValue: raw) { return k }
        return SplitKind.from(focus: p.days[today]?.sessionName ?? "") ?? .full
    }

    private func row(_ p: CrewPerson, today: String) -> some View {
        let d = p.days[today]
        let k = kind(p, today: today)
        let claps = crew.claps.filter { $0.toUser == p.id }.count
        var parts = [k.title]
        if let s = d?.sets, s > 0 { parts.append(BW.f("%lld sets", s)) }
        if let at = d?.sessionAt { parts.append(at.formatted(date: .omitted, time: .shortened)) }
        return HStack(spacing: 12) {
            CrewFace(person: p, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: p.isMe ? BW.t("You") : p.name)
                    .font(.pulse(size: 16, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                HStack(spacing: 6) {
                    Image(systemName: k.icon).font(.system(size: 12, weight: .bold)).foregroundColor(k.color)
                    Text(verbatim: parts.joined(separator: " · "))
                        .font(.pulse(size: 13))
                        .foregroundColor(Pulse.textSecondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 8)
            if p.isMe {
                Label { Text(verbatim: "\(claps)") } icon: { Image(systemName: "hands.clap.fill") }
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                    .frame(minWidth: 44, minHeight: 44)
            } else {
                let mine = crew.hasClapped(p)
                Button { Task { await crew.clap(p); Haptics.success() } } label: {
                    Label { Text(verbatim: "\(claps)") } icon: { Image(systemName: mine ? "hands.clap.fill" : "hands.clap") }
                        .font(.pulse(size: 15, weight: .semibold))
                        .foregroundColor(mine ? Pulse.energy : Pulse.textPrimary)
                        .padding(.horizontal, 12)
                        .frame(minWidth: 44, minHeight: 44)
                        .background(Pulse.surfaceElevated, in: Capsule())
                }
                .buttonStyle(.plain)
                .disabled(mine)
                .accessibilityLabel(BW.f("Clap for %@", p.name))
            }
        }
    }
}

// MARK: - 3B Gym Duo year race

struct YearRaceCard: View {
    let me: CrewPerson
    let versus: CrewPerson
    @State private var month = Calendar.current.component(.month, from: .now) - 1

    private var year: Int { Calendar.current.component(.year, from: .now) }
    private var lastMonth: Int { Calendar.current.component(.month, from: .now) - 1 }

    private func monthly(_ p: CrewPerson) -> [Int] {
        let prefix = String(year) + "-"
        var out = Array(repeating: 0, count: 12)
        for r in p.days.values where r.trained && r.day.hasPrefix(prefix) {
            if let m = Int(r.day.dropFirst(5).prefix(2)), (1...12).contains(m) { out[m - 1] += 1 }
        }
        return out
    }

    private func running(_ a: [Int]) -> [Int] {
        var sum = 0
        return a.map { sum += $0; return sum }
    }

    private var formatter: DateFormatter { let f = DateFormatter(); f.locale = BW.locale; return f }

    var body: some View {
        let a = running(monthly(me)), b = running(monthly(versus))
        let mine = a[month], theirs = b[month]
        let top = Double(max(10, a[lastMonth], b[lastMonth]))
        let letters = formatter.veryShortStandaloneMonthSymbols ?? []
        let names = formatter.standaloneMonthSymbols ?? []
        let lead: String = mine == theirs ? W3.f("Level · %lld days each", mine)
            : (mine > theirs ? W3.f("You lead · %lld days", mine - theirs) : W3.f("%@ leads · %lld days", versus.name, theirs - mine))
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(W3.t("Year race").uppercased())
                    .font(.pulse(size: 13, weight: .semibold))
                    .foregroundColor(Pulse.textSecondary)
                Spacer()
                Text(verbatim: lead)
                    .font(.pulse(size: 15, weight: .bold))
                    .foregroundColor(Pulse.textPrimary)
            }
            Canvas { ctx, size in
                let step: CGFloat = size.width / 11
                let lines: [([Int], String)] = [(b, versus.colorHex), (a, me.colorHex)]
                for (v, hex) in lines {
                    var pts: [CGPoint] = []
                    for i in 0...month {
                        let frac = CGFloat(Double(v[i]) / top)
                        let y: CGFloat = size.height - 6 - frac * (size.height - 12)
                        pts.append(CGPoint(x: CGFloat(i) * step, y: y))
                    }
                    var path = Path()
                    path.addLines(pts)
                    let color = Color(crewHex: hex)
                    ctx.stroke(path, with: .color(color), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    if let end = pts.last {
                        ctx.fill(Path(ellipseIn: CGRect(x: end.x - 5, y: end.y - 5, width: 10, height: 10)), with: .color(color))
                    }
                }
            }
            .frame(height: 170)
            .padding(.horizontal, 6)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(BW.t("You")) \(mine), \(versus.name) \(theirs)"))
            HStack(spacing: 0) {
                ForEach(0..<min(12, letters.count), id: \.self) { i in
                    Text(verbatim: letters[i]).font(.pulse(size: 13))
                        .foregroundColor(i == month ? Pulse.textPrimary : Pulse.textTertiary)
                        .frame(maxWidth: .infinity)
                }
            }
            HStack(spacing: 8) {
                arrow("chevron.left", W3.t("Earlier month"), enabled: month > 0) { month -= 1 }
                Text(verbatim: month < names.count ? names[month].capitalized(with: BW.locale) : "")
                    .font(.pulse(size: 15, weight: .semibold))
                    .foregroundColor(Pulse.textPrimary)
                    .frame(maxWidth: .infinity)
                arrow("chevron.right", W3.t("Later month"), enabled: month < lastMonth) { month += 1 }
            }
            HStack(spacing: 16) {
                legend(me.colorHex, "\(BW.t("You")) · \(mine)")
                legend(versus.colorHex, "\(versus.name) · \(theirs)")
            }
        }
        .pulseSurface()
    }

    private func arrow(_ icon: String, _ label: String, enabled: Bool, _ act: @escaping () -> Void) -> some View {
        Button { Haptics.light(); act() } label: {
            Image(systemName: icon).font(.system(size: 16, weight: .bold))
                .frame(width: 44, height: 44)
                .background(Pulse.surfaceElevated, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .opacity(enabled ? 1 : 0.35)
        .accessibilityLabel(label)
    }

    private func legend(_ hex: String, _ text: String) -> some View {
        HStack(spacing: 6) {
            Circle().fill(Color(crewHex: hex)).frame(width: 10, height: 10)
            Text(verbatim: text).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
    }
}

// MARK: - 4B Targets explained: the plate

struct TargetPlateCard: View {
    var profile: PersonProfile? = nil
    var showGoals = true
    @Environment(\.modelContext) private var modelContext
    @Environment(AppState.self) private var appState

    var body: some View {
        if let p = profile ?? ProfileStore.current(context: modelContext) { plate(p) }
    }

    private func plate(_ p: PersonProfile) -> some View {
        let training = appState.isTrainingDay
        let kcal = training ? p.trainingDayCalories : p.restDayCalories
        let protein = p.proteinTargetG
        let fat = kcal * 0.27 / 9
        let carbs = max(0, (kcal - protein * 4 - fat * 9) / 4)
        let total = max(1, protein * 4 + fat * 9 + carbs * 4)
        let pP = protein * 4 / total, pF = fat * 9 / total
        let sex: Double = p.sexRaw.lowercased() == "female" ? -161 : 5
        let maintenance = (10 * p.currentWeightKg + 6.25 * p.heightCm - 5 * Double(p.currentAge) + sex) * 1.55
        let diff = Int(((kcal - maintenance) / 10).rounded()) * 10
        let diffText = diff == 0 ? "±0" : (diff > 0 ? "+\(diff)" : "−\(abs(diff))")
        return VStack(spacing: 14) {
            Text(W3.t("Your daily target").uppercased())
                .font(.pulse(size: 13, weight: .semibold))
                .foregroundColor(Pulse.textSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            ZStack {
                ring(from: 0, to: pP, Pulse.hydration)
                ring(from: pP, to: pP + pF, Pulse.warning)
                ring(from: pP + pF, to: 1, Pulse.positive)
                VStack(spacing: 2) {
                    Text(verbatim: "\(Int(kcal))")
                        .font(.pulse(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                    Text(W3.t("kcal / day")).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
                }
            }
            .frame(width: 190, height: 190)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text(verbatim: "\(Int(kcal)) \(W3.t("kcal / day"))"))
            HStack {
                macro(W3.t("Protein"), protein, Pulse.hydration)
                macro(W3.t("Fat"), fat, Pulse.warning)
                macro(W3.t("Carbs"), carbs, Pulse.positive)
            }
            if showGoals {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        ForEach(TrainingGoal.allCases, id: \.self) { g in
                            Button { setGoal(g, p) } label: {
                                Text(verbatim: g.displayName)
                                    .font(.pulse(size: 14, weight: .semibold))
                                    .foregroundColor(g == p.goal ? Pulse.onFill : Pulse.textPrimary)
                                    .padding(.horizontal, 14)
                                    .frame(minHeight: 44)
                                    .background(g == p.goal ? Pulse.energy : Pulse.surfaceElevated, in: Capsule())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            Text(verbatim: "\(Int(p.currentWeightKg.rounded())) \(W3.t("kg")) · \(training ? W3.t("training day") : W3.t("rest day")) · \(diffText) \(W3.t("kcal"))")
                .font(.pulse(size: 13))
                .foregroundColor(Pulse.textTertiary)
        }
        .pulseSurface()
    }

    private func ring(from a: Double, to b: Double, _ color: Color) -> some View {
        Circle()
            .trim(from: a, to: max(a, b - 0.006))
            .stroke(color, style: StrokeStyle(lineWidth: 26, lineCap: .butt))
            .rotationEffect(.degrees(-90))
            .padding(13)
    }

    private func macro(_ title: String, _ grams: Double, _ color: Color) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(Int(grams.rounded())) \(W3.t("g"))")
                .font(.pulse(size: 18, weight: .bold)).monospacedDigit()
                .foregroundColor(color)
            Text(verbatim: title).font(.pulse(size: 13)).foregroundColor(Pulse.textSecondary)
        }
        .frame(maxWidth: .infinity)
    }

    /// Same as the goal page: new goal, targets for it, supplements for it.
    private func setGoal(_ g: TrainingGoal, _ p: PersonProfile) {
        let changed = p.goal != g
        p.goal = g
        let t = GoalEngine.targets(goal: g, bodyWeightKg: p.currentWeightKg, age: p.currentAge,
                                   heightCm: p.heightCm, sexRaw: p.sexRaw)
        p.proteinTargetG = t.proteinG
        p.trainingDayCalories = t.trainingDayCalories
        p.restDayCalories = t.restDayCalories
        try? modelContext.save()
        appState.syncFromPersonProfile(p)
        if changed { UserSupplementStore.syncForGoal(g, context: modelContext) }
        Haptics.medium()
    }
}

// MARK: - 5B Rest-day dose time

/// On a rest day, supplements and medicines tied to a workout show at one morning time
/// and get a reminder then (Emin's pick 5B). Training days keep the workout timing.
enum RestDayDoses {
    static let timeKey = "wave6_rest_dose_time"
    static var time: String { UserDefaults.standard.string(forKey: timeKey) ?? "09:00" }

    /// A planned training day on this weekday (the training-day setup, else the program).
    @MainActor static func isTrainingDay(_ d: Date, context: ModelContext) -> Bool {
        let days = TrainingDayStore.allSnapshots(context: context).filter { (1...7).contains($0.weekday) }
        if days.isEmpty { return ProgramData.sessionType(for: d) != nil }
        let wd = Calendar.current.component(.weekday, from: d)
        return days.contains { $0.weekday == wd }
    }

    /// Today counts as a rest day: nothing planned, no workout done and none running now.
    @MainActor static func isRestToday(trainedToday: Bool, context: ModelContext) -> Bool {
        !trainedToday && !UserDefaults.standard.bool(forKey: "paya_session_active") && !isTrainingDay(.now, context: context)
    }
}
