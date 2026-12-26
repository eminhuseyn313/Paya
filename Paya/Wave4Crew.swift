import SwiftUI
import SwiftData

// MARK: - Backlog wave 4 (Dec 23, Emin picked A for all 4)
//
// 1A Friends' status: a row of faces on Home, each with a ring: green = trained today,
//    orange (pulsing) = at the gym now, grey = not yet. One line when a friend trains the
//    same split today, with a "Go together" share.
// 2A Weekly duel: you vs a friend, a tug bar scored as % of each person's OWN weekly goal,
//    so a beginner and a strong lifter compete fairly. Scored automatically, Monday to Sunday.
//
// Both build on Gym Duo (CrewService, crew_daily). The live "at the gym" flag, today's split
// and the weekly goal live in one small new table, crew_status (supabase migration
// 20261223010000_crew_status.sql, also appended to gym-duo-tables.sql). No weights, no sets.

struct CrewStatusRow: Codable, Hashable {
    var userId: UUID
    var todayDay: String?         // yyyy-MM-dd
    var todayFocus: String?       // SplitKind raw value
    var trainingSince: Date?
    var weekGoal: Int?

    enum CodingKeys: String, CodingKey { case userId, todayDay, todayFocus, trainingSince, weekGoal }

    /// Explicit null so "not training any more" clears the flag on the server.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(userId, forKey: .userId)
        if let todayDay { try c.encode(todayDay, forKey: .todayDay) } else { try c.encodeNil(forKey: .todayDay) }
        if let todayFocus { try c.encode(todayFocus, forKey: .todayFocus) } else { try c.encodeNil(forKey: .todayFocus) }
        if let trainingSince { try c.encode(trainingSince, forKey: .trainingSince) } else { try c.encodeNil(forKey: .trainingSince) }
        if let weekGoal { try c.encode(weekGoal, forKey: .weekGoal) } else { try c.encodeNil(forKey: .weekGoal) }
    }

    var isToday: Bool { todayDay == CrewDay.key(.now) }
    var focus: SplitKind? { isToday ? todayFocus.flatMap(SplitKind.init(rawValue:)) : nil }
    /// At the gym now: started within the last 3 hours and not finished.
    var isLive: Bool { (trainingSince.map { Date.now.timeIntervalSince($0) < 3 * 3600 }) ?? false }
}

@MainActor @Observable
final class CrewStatusService {
    static let shared = CrewStatusService()
    private let api = SupabaseClient.shared

    var rows: [UUID: CrewStatusRow] = [:]
    private var lastPushed: CrewStatusRow?

    func status(_ id: UUID) -> CrewStatusRow? { rows[id] }

    /// My row: today's split, whether a workout is running now, my weekly goal.
    func pushMine(context: ModelContext) async {
        guard api.isSignedIn, let uid = api.userId, CrewService.shared.crew != nil else { return }
        let plan = TrainingDayStore.allSnapshots(context: context)
        let goal = plan.filter { (1...7).contains($0.weekday) }.count
        var focus: SplitKind = .rest
        if let today = TrainingDayStore.today(context: context) {
            let muscles = CustomSessionStore.effectiveExercises(forCode: today.code, context: context).map(\.muscleGroup)
            focus = SplitKind.from(muscles: muscles) ?? SplitKind.from(focus: today.focus) ?? .full
        }
        var since: Date?
        if ActiveSessionStore.hasPendingSession, let snap = ActiveSessionStore.load() {
            since = snap.startTime
            let muscles = snap.exercises.map(\.muscleGroup)
            focus = SplitKind.from(muscles: muscles) ?? focus
        }
        let row = CrewStatusRow(userId: uid, todayDay: CrewDay.key(.now), todayFocus: focus.rawValue,
                                trainingSince: since, weekGoal: goal > 0 ? min(7, goal) : nil)
        rows[uid] = row
        guard row != lastPushed else { return }
        do {
            try await api.upsert(table: "crew_status", rows: [row])
            lastPushed = row
        } catch { /* table not created yet, or offline: try again next time */ }
    }

    func refresh() async {
        let ids = CrewService.shared.people.map { $0.id.uuidString }
        guard api.isSignedIn, !ids.isEmpty else { return }
        if let list = try? await api.fetch(table: "crew_status", type: CrewStatusRow.self,
                                           query: "user_id=in.(\(ids.joined(separator: ",")))") {
            for r in list where r.userId != api.userId { rows[r.userId] = r }
        }
    }

    /// Push + read, then again every 2 minutes while the card is on screen.
    func loop(context: ModelContext) async {
        while !Task.isCancelled {
            await pushMine(context: context)
            await refresh()
            await CrewPhotoStore.shared.fetch(CrewService.shared.people)   // Dec 25 (QA): a friend's new photo shows without restarting
            try? await Task.sleep(nanoseconds: 120 * 1_000_000_000)
        }
    }
}

// MARK: - Shared avatar

struct CrewFace: View {
    let person: CrewPerson
    let size: CGFloat
    @Environment(\.modelContext) private var modelContext
    @State private var picture: UIImage?

    var body: some View {
        Group {
            if let pic = person.isMe ? picture : CrewPhotoStore.shared.photo(for: person) {
                CrewFill(image: pic)   // BF2: head-and-shoulders crop, friend photos too
            } else {
                Text(verbatim: String(person.name.prefix(1)).uppercased())
                    .font(.pulse(size: size * 0.42, weight: .bold))
                    .foregroundColor(Pulse.onFill)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color(hex: person.colorHex))
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .task { if person.isMe { picture = myCrewPicture(modelContext).flatMap { CrewPhotoStore.portrait($0) } } }
        .accessibilityHidden(true)
    }
}

// MARK: - 1A Friends' status: today strip

struct FriendStatusStrip: View {
    @Environment(\.modelContext) private var modelContext
    @State private var crew = CrewService.shared
    @State private var status = CrewStatusService.shared
    @State private var selected: CrewPerson?
    @State private var pulse = false

    private enum Mark { case done, live, none }

    private func state(_ p: CrewPerson) -> Mark {
        if status.status(p.id)?.isLive == true { return .live }
        return p.trained(on: CrewDay.key(.now)) ? .done : .none
    }

    var body: some View {
        if crew.crew != nil, crew.people.count >= 2 {
            let people = crew.people
            let doneCount = people.filter { state($0) == .done }.count
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text(W3.t("Crew · today").uppercased())
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    Spacer()
                    Text(verbatim: "\(doneCount)/\(people.count)")
                        .font(.pulse(size: 17, weight: .bold))
                        .monospacedDigit()
                        .foregroundColor(Pulse.textPrimary)
                }
                HStack(alignment: .top, spacing: 0) {
                    ForEach(people) { p in
                        Button { Haptics.light(); selected = p } label: { face(p) }
                            .buttonStyle(.plain)
                            .frame(maxWidth: .infinity)
                    }
                }
                if let mate = sameSplitMate(people) {
                    HStack(spacing: 12) {
                        Image(systemName: mate.kind.icon)
                            .font(.pulse(size: 16, weight: .bold))
                            .foregroundColor(mate.kind.color)
                            .frame(width: 36, height: 36)
                            .background(Circle().fill(mate.kind.color.opacity(0.18)))
                        VStack(alignment: .leading, spacing: 1) {
                            Text(verbatim: W3.f("%@ trains %@ today too", mate.person.name, mate.kind.title))
                                .font(.pulse(size: 15, weight: .semibold))
                                .foregroundColor(Pulse.textPrimary)
                                .lineLimit(1)
                            Text(state(mate.person) == .live ? W3.t("At the gym now") : W3.t("Not started yet"))
                                .font(.pulse(size: 13))
                                .foregroundColor(Pulse.textSecondary)
                        }
                        Spacer(minLength: 0)
                    }
                    ShareLink(item: W3.f("Shall we train together today? %@", mate.kind.title)) {
                        Text(W3.t("Go together"))
                            .font(.pulse(size: 16, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(Pulse.energy)
                }
            }
            .pulseSurface(radius: 24, padding: 16)
            .task { await status.loop(context: modelContext) }
            .onAppear { pulse = !UIAccessibility.isReduceMotionEnabled }
            .sheet(item: $selected) { p in detail(p).presentationDetents([.height(220)]) }
        }
    }

    private func face(_ p: CrewPerson) -> some View {
        let st = state(p)
        let ring: Color = st == .done ? Pulse.positive : st == .live ? Pulse.energy : Pulse.textTertiary.opacity(0.35)
        return VStack(spacing: 6) {
            CrewFace(person: p, size: 46)
                .padding(3)
                .overlay(Circle().stroke(ring, lineWidth: 3))
                .overlay(
                    Circle().stroke(Pulse.energy.opacity(st == .live && pulse ? 0 : 0.6), lineWidth: st == .live ? 6 : 0)
                        .scaleEffect(st == .live && pulse ? 1.25 : 1)
                        .animation(st == .live && pulse ? .easeOut(duration: 1.6).repeatForever(autoreverses: false) : .default, value: pulse)
                )
            Text(verbatim: st == .done ? "✓" : st == .live ? W3.t("At gym") : (p.isMe ? W3.t("You") : String(p.name.prefix(8))))
                .font(.pulse(size: 13, weight: .bold))
                .foregroundColor(st == .done ? Pulse.positive : st == .live ? Pulse.energy : Pulse.textTertiary)
                .lineLimit(1)
        }
        .frame(minWidth: 60, minHeight: 44)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: "\(p.name), " + (st == .done ? W3.t("Trained today") : st == .live ? W3.t("At the gym now") : W3.t("Not started yet"))))
    }

    private func sameSplitMate(_ people: [CrewPerson]) -> (person: CrewPerson, kind: SplitKind)? {
        guard let me = people.first(where: \.isMe), let mine = status.status(me.id)?.focus, mine != .rest else { return nil }
        guard let p = people.first(where: { !$0.isMe && status.status($0.id)?.focus == mine && !$0.trained(on: CrewDay.key(.now)) })
                ?? people.first(where: { !$0.isMe && status.status($0.id)?.focus == mine }) else { return nil }
        return (p, mine)
    }

    private func detail(_ p: CrewPerson) -> some View {
        let st = state(p)
        let s = status.status(p.id)
        let today = p.days[CrewDay.key(.now)]
        return VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 12) {
                CrewFace(person: p, size: 52)
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: p.isMe ? W3.t("You") : p.name).font(.pulse(size: 22, weight: .bold)).foregroundColor(Pulse.textPrimary)
                    Text(verbatim: st == .done ? W3.t("Trained today") : st == .live ? W3.t("At the gym now") : W3.t("Not started yet"))
                        .font(.pulse(size: 14)).foregroundColor(Pulse.textSecondary)
                }
            }
            HStack(spacing: 16) {
                if let k = s?.focus {
                    Label(k.title, systemImage: k.icon).font(.pulse(size: 15, weight: .semibold)).foregroundColor(k.color)
                }
                if let since = s?.trainingSince, st == .live {
                    Text(verbatim: W3.f("%lld min", Int(Date.now.timeIntervalSince(since) / 60)))
                        .font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                } else if let sets = today?.sets, st == .done {
                    Text(verbatim: W3.f("%lld sets", sets)).font(.pulse(size: 15, weight: .semibold)).foregroundColor(Pulse.textSecondary)
                }
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 2A Weekly duel: tug bar

struct WeeklyDuelCard: View {
    @State private var crew = CrewService.shared
    @State private var status = CrewStatusService.shared
    @AppStorage("wave4_duel_opponent") private var opponentId = ""

    private var weekKeys: [String] { Self.keys(weekOf: .now) }
    private static func keys(weekOf d: Date) -> [String] {
        let start = GymWeek.start(of: d)
        return (0..<7).compactMap { GymWeek.calendar.date(byAdding: .day, value: $0, to: start) }.map { CrewDay.key($0) }
    }

    private func goal(_ p: CrewPerson) -> Int { max(1, status.status(p.id)?.weekGoal ?? 3) }
    private func pct(_ p: CrewPerson, _ keys: [String]) -> Int {
        let days = keys.filter { p.trained(on: $0) }.count
        return min(100, Int((Double(days) / Double(goal(p)) * 100).rounded()))
    }

    var body: some View {
        if crew.crew != nil, let me = crew.me, let rival = opponent(me) {
            let mine = pct(me, weekKeys), theirs = pct(rival, weekKeys)
            let today = GymWeek.calendar.startOfDay(for: .now)
            let end = GymWeek.calendar.date(byAdding: .day, value: 7, to: GymWeek.start()) ?? today
            let left = max(0, GymWeek.calendar.dateComponents([.day], from: today, to: end).day ?? 0)
            VStack(spacing: 14) {
                HStack {
                    Text(W3.t("Weekly duel").uppercased())
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.textSecondary)
                    Spacer()
                    if crew.people.count > 2 {
                        Menu {
                            ForEach(crew.people.filter { !$0.isMe }) { p in
                                Button(p.name) { opponentId = p.id.uuidString }
                            }
                        } label: {
                            Label(rival.name, systemImage: "chevron.up.chevron.down")
                                .font(.pulse(size: 13, weight: .semibold))
                                .frame(minHeight: 44)
                        }
                    }
                }
                HStack {
                    side(me, mine)
                    Spacer()
                    VStack(spacing: 2) {
                        Text(verbatim: left > 0 ? W3.f("%lld days left", left) : W3.t("Last day"))
                            .font(.pulse(size: 13))
                            .foregroundColor(Pulse.textSecondary)
                        Text(verbatim: "vs").font(.pulse(size: 15, weight: .bold)).foregroundColor(Pulse.textTertiary)
                    }
                    Spacer()
                    side(rival, theirs)
                }
                // Emin Dec 25 pick B: each person's own bar against their own weekly goal (was a tug bar that read 60/40 for 100% vs 67%).
                VStack(spacing: 8) {
                    goalBar(mine, color: Pulse.energy)
                    goalBar(theirs, color: Color(hex: rival.colorHex))
                }
                .accessibilityHidden(true)
                Text(W3.t("% of your own goal, so strength doesn't matter"))
                    .font(.pulse(size: 13))
                    .foregroundColor(Pulse.textSecondary)
                if let last = lastWeek(me, rival) {
                    Text(verbatim: last)
                        .font(.pulse(size: 13, weight: .semibold))
                        .foregroundColor(Pulse.positive)
                }
            }
            .pulseSurface(radius: 24, padding: 16)
            .accessibilityElement(children: .combine)
        }
    }

    private func goalBar(_ value: Int, color: Color) -> some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Pulse.ink.opacity(0.12))
                Capsule().fill(color).frame(width: max(value > 0 ? 14 : 0, g.size.width * CGFloat(min(100, value)) / 100))
            }
        }
        .frame(height: 12)
        .animation(.easeOut(duration: 0.3), value: value)
    }

    private func side(_ p: CrewPerson, _ value: Int) -> some View {
        VStack(spacing: 6) {
            CrewFace(person: p, size: 52)
            Text(verbatim: "\(value)%").font(.pulse(size: 22, weight: .bold)).monospacedDigit().foregroundColor(Pulse.textPrimary)
        }
    }

    private func opponent(_ me: CrewPerson) -> CrewPerson? {
        let others = crew.people.filter { !$0.isMe }
        if let pick = others.first(where: { $0.id.uuidString == opponentId }) { return pick }
        // Default: the friend closest to you this week, so the duel stays close.
        let mine = pct(me, weekKeys)
        return others.min { abs(pct($0, weekKeys) - mine) < abs(pct($1, weekKeys) - mine) }
    }

    private func lastWeek(_ me: CrewPerson, _ rival: CrewPerson) -> String? {
        guard let d = GymWeek.calendar.date(byAdding: .day, value: -7, to: .now) else { return nil }
        let keys = Self.keys(weekOf: d)
        let a = pct(me, keys), b = pct(rival, keys)
        guard a + b > 0 else { return nil }
        if a == b { return W3.t("Last week: a draw") }
        return a > b ? W3.t("Last week: you won") : W3.f("Last week: %@ won", rival.name)
    }
}
