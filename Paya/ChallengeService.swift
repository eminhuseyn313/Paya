import SwiftUI
import SwiftData
import HealthKit

// MARK: - Backlog GG: group challenges, data (Emin's picks, Dec 26)
//
// One person can be in several challenges at once (11A carousel), each with 2–20 people.
// Every phone sends only its own daily totals for each challenge it is in:
//   value        the counted number (3A raw: km, steps, minutes…), always sent, the race needs it
//   steps/km/min only with "Numbers" on (8A)
//   volume/sets  only with "Volume and sets" on (gym)
//   muscle map   only with "Body map" on (7A), as 0…1 per muscle group, no weights
// Workouts typed in by hand ("was user entered" in Apple Health) never count (3A).
// Health and the database are never touched on the main thread; SwiftData reads stay small
// (only the days of the challenges).

/// Numbers of one day, before they go into a ChallengeDailyRow.
struct ChallengeDay {
    var active = false
    var value = 0.0
}

@MainActor @Observable
final class ChallengeService {
    static let shared = ChallengeService()
    static let maxPeople = 20
    static let colors = ["FF7A45", "60A5FA", "A594F9", "2DD4BF", "FBBF24", "F472B6", "4ADE80", "F87171", "38BDF8", "A3E635"]

    private let api = SupabaseClient.shared

    var challenges: [Challenge] = []
    var loading = false
    var lastError: String? = nil
    /// A challenge invite that arrived through the shared invite link (see routeInvite).
    var pendingJoin: (challengeId: UUID, code: String)? = nil
    /// Friends' faces from crew_photos ("Mənim şəklim"), separate from the crew's own copy.
    private(set) var photos: [UUID: UIImage] = [:]
    private var myNames: [UUID: String] = [:]
    private var lastRefresh: Date = .distantPast

    var isSignedIn: Bool { api.isSignedIn && api.userId != nil }
    /// Challenges still running come first, then the newest finished ones.
    var sorted: [Challenge] {
        challenges.sorted { a, b in
            if a.isOver != b.isOver { return !a.isOver }
            return a.row.startsOn > b.row.startsOn
        }
    }

    // MARK: Load

    func refresh(context: ModelContext, force: Bool = false) async {
        guard let uid = api.userId, api.isSignedIn else { challenges = []; return }
        // Home appears often; one load a minute is enough (the detail screen forces it).
        guard force || Date().timeIntervalSince(lastRefresh) > 60 else { return }
        lastRefresh = .now
        loading = true
        defer { loading = false }
        do {
            let mine = try await api.fetch(table: "challenge_members", type: ChallengeMemberRow.self,
                                           query: "user_id=eq.\(uid.uuidString)&left_at=is.null&order=joined_at.desc&limit=30")
            guard !mine.isEmpty else { challenges = []; lastError = nil; return }
            for m in mine { myNames[m.challengeId] = m.displayName }
            let ids = mine.map { $0.challengeId.uuidString }.joined(separator: ",")
            let rows = try await api.fetch(table: "challenges", type: ChallengeRow.self, query: "id=in.(\(ids))")
            // Dec 27 (Gym Duo slow to show the real numbers): the reads that don't depend on my upload run
            // side by side with it; only the daily numbers wait for my days to go up (so today's are in).
            let batonSince = CrewDay.key(Calendar.current.date(byAdding: .day, value: -14, to: .now) ?? .now)
            async let memberRows = api.fetch(table: "challenge_members", type: ChallengeMemberRow.self,
                                             query: "challenge_id=in.(\(ids))&left_at=is.null&order=joined_at.asc")
            async let blockRows = api.fetch(table: "crew_blocks", type: CrewBlockRow.self, query: "blocker=eq.\(uid.uuidString)")
            async let clapRows = api.fetch(table: "challenge_claps", type: ChallengeClapRow.self,
                                           query: "challenge_id=in.(\(ids))&day=eq.\(CrewDay.key(.now))")
            async let batonRows = api.fetch(table: "challenge_baton", type: ChallengeBatonRow.self,
                                            query: "challenge_id=in.(\(ids))&day=gte.\(batonSince)")
            // My days go up first, so everyone (me included) sees today's numbers.
            await pushMyDays(rows: rows, memberships: mine, context: context)
            let members = try await memberRows
            let blocks = (try? await blockRows) ?? []
            let blocked = Set(blocks.map(\.blocked))
            let since = rows.map(\.startsOn).min() ?? CrewDay.key(.now)
            let daily = try await api.fetch(table: "challenge_daily", type: ChallengeDailyRow.self,
                                            query: "challenge_id=in.(\(ids))&day=gte.\(since)")
            let claps = (try? await clapRows) ?? []
            let batons = (try? await batonRows) ?? []
            challenges = rows.map { row in
                let list = members.filter { $0.challengeId == row.id && !blocked.contains($0.userId) }
                let people: [ChallengePerson] = list.enumerated().map { i, m in
                    let dayRows = daily.filter { $0.challengeId == row.id && $0.userId == m.userId }
                    return ChallengePerson(
                        id: m.userId, name: m.displayName, isMe: m.userId == uid,
                        colorHex: m.userId == uid ? Self.colors[0] : Self.colors[(i % (Self.colors.count - 1)) + 1],
                        team: m.team, sharesNumbers: m.shareNumbers, sharesDetails: m.shareDetails,
                        sharesMuscles: m.shareMuscles, muscles: m.shareMuscles ? ChallengeMuscle.dict(m.muscles) : [:],
                        days: Dictionary(dayRows.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a }))
                }
                return Challenge(row: row, people: people,
                                 claps: claps.filter { $0.challengeId == row.id },
                                 batons: batons.filter { $0.challengeId == row.id })
            }
            lastError = nil
            ChallengeBadges.shared.update(challenges)
            await ChallengeAlerts.check(challenges)
            await fetchPhotos()
        } catch {
            lastError = ServerProblem.text(for: error, action: ("Couldn't load your challenges.", "Yarışlar yüklənmədi."))
        }
    }

    func challenge(_ id: UUID) -> Challenge? { challenges.first { $0.id == id } }

    private func fetchPhotos() async {
        let ids = Set(challenges.flatMap(\.people).filter { !$0.isMe }.map(\.id))
        guard !ids.isEmpty else { photos = [:]; return }
        let list = ids.map(\.uuidString).joined(separator: ",")
        guard let rows = try? await api.fetch(table: "crew_photos", type: CrewPhotoStore.Row.self, query: "user_id=in.(\(list))") else { return }
        var out: [UUID: UIImage] = [:]
        for r in rows {
            if let s = r.photoJpeg, let d = Data(base64Encoded: s), let img = UIImage(data: d) { out[r.userId] = img }
        }
        photos = out
    }

    // MARK: Upload my days

    private func pushMyDays(rows: [ChallengeRow], memberships: [ChallengeMemberRow], context: ModelContext) async {
        guard let uid = api.userId, !rows.isEmpty else { return }
        let cal = Calendar.current
        let today = cal.startOfDay(for: .now)
        // Only the days of running challenges (a finished one keeps the numbers it had).
        let live = rows.filter { (CrewDay.date($0.endsOn) ?? .distantPast) > today.addingTimeInterval(-86_400 * 2) }
        guard !live.isEmpty, let start = live.compactMap({ CrewDay.date($0.startsOn) }).min() else { return }
        let from = max(start, cal.date(byAdding: .day, value: -120, to: today) ?? start)
        let snap = await ChallengeSnapshot.load(from: from, to: .now, context: context)
        var daily: [ChallengeDailyRow] = []
        var memberRows: [ChallengeMemberRow] = []
        let muscles = snap.muscles
        for row in live {
            guard let s = CrewDay.date(row.startsOn), var m = memberships.first(where: { $0.challengeId == row.id }) else { continue }
            let last = (CrewDay.date(row.endsOn) ?? .now).addingTimeInterval(-1)
            for day in CrewDay.range(from: max(s, from), to: min(.now, last)) {
                let d = snap.day(day, sport: row.sportValue, metric: row.metricValue)
                daily.append(ChallengeDailyRow(
                    challengeId: row.id, userId: uid, day: day, active: d.active, value: (d.value * 10).rounded() / 10,
                    steps: m.shareNumbers ? snap.steps[day].map { Int($0) } : nil,
                    distanceKm: m.shareNumbers ? snap.walkKm[day].map { ($0 * 10).rounded() / 10 } : nil,
                    minutes: m.shareNumbers ? snap.exerciseMin[day].map { Int($0) } : nil,
                    volumeKg: m.shareDetails ? snap.gym[day].map { ($0.volume * 10).rounded() / 10 } : nil,
                    sets: m.shareDetails ? snap.gym[day].map(\.sets) : nil))
            }
            if m.shareMuscles {
                m.muscles = ChallengeMuscle.list(muscles)
                m.musclesAt = .now
                memberRows.append(m)
            }
        }
        // Sent in pieces, so a long challenge never makes one huge request.
        var i = 0
        while i < daily.count {
            let part = Array(daily[i..<min(daily.count, i + 200)])
            try? await api.upsert(table: "challenge_daily", rows: part)
            i += 200
        }
        if !memberRows.isEmpty { try? await api.upsert(table: "challenge_members", rows: memberRows) }
    }

    // MARK: Create, invite, join

    /// Starts a challenge with me in it and returns a 6-letter invite code.
    func create(sport: ChallengeSport, metric: ChallengeMetric, kind: ChallengeKind, target: Double,
                days: Int, myName: String, context: ModelContext) async throws -> (id: UUID, code: String) {
        guard let uid = api.userId else { throw SupabaseClient.SyncError.auth("Not signed in") }
        let id = UUID()
        let cal = Calendar.current
        let start = cal.startOfDay(for: .now)
        let end = cal.date(byAdding: .day, value: max(1, min(120, days)), to: start) ?? start
        let row = ChallengeRow(id: id, createdBy: uid, sport: sport.rawValue, metric: metric.rawValue, kind: kind.rawValue,
                               target: max(1, target), startsOn: CrewDay.key(start), endsOn: CrewDay.key(end))
        try await api.upsert(table: "challenges", rows: [row])
        try await api.upsert(table: "challenge_members", rows: [member(challengeId: id, uid: uid, name: myName, code: nil, team: 0)])
        let code = try await newInvite(challengeId: id)
        await refresh(context: context, force: true)
        return (id, code)
    }

    private func member(challengeId: UUID, uid: UUID, name: String, code: String?, team: Int) -> ChallengeMemberRow {
        ChallengeMemberRow(challengeId: challengeId, userId: uid, displayName: clean(name), inviteCode: code, team: team,
                           shareNumbers: true, shareDetails: false, shareMuscles: false, muscles: nil, musclesAt: nil, leftAt: nil)
    }

    func newInvite(challengeId: UUID) async throws -> String {
        guard let uid = api.userId else { throw SupabaseClient.SyncError.auth("Not signed in") }
        let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let code = String((0..<6).compactMap { _ in letters.randomElement() })
        try await api.upsert(table: "challenge_invites", rows: [ChallengeInviteRow(code: code, challengeId: challengeId, createdBy: uid)])
        return code
    }

    /// Same link page as the Gym Duo invite (c = challenge id, k = code); the app tells them apart.
    func inviteLink(challengeId: UUID, code: String) -> URL { CrewService.shared.inviteLink(crewId: challengeId, code: code) }

    /// The shared invite link carries a crew or a challenge. A challenge invite is kept here
    /// (the Home carousel shows its join sheet) and nil is returned; a crew invite is returned as it came.
    func routeInvite(_ invite: (crewId: UUID, code: String)?) async -> (crewId: UUID, code: String)? {
        guard let invite else { return nil }
        guard isSignedIn else { return invite }
        // Dec 27 (Şöşü's phone: a walk challenge opened the Gym Duo duel sheet and failed): one failed
        // check used to mean "it's a duel". Now it asks twice before deciding.
        guard await isChallengeInvite(id: invite.crewId, code: invite.code) else { return invite }
        CrewInviteInbox.clear()
        pendingJoin = (invite.crewId, invite.code.uppercased())
        return nil
    }

    /// True when this id + code is a live group-challenge invite. Retries once after a short wait,
    /// so a slow first call after opening the link doesn't send a challenge invite to the duel sheet.
    func isChallengeInvite(id: UUID, code: String) async -> Bool {
        let params = ["c": id.uuidString, "k": code.uppercased()]
        if let ok = try? await api.rpcBool("challenge_invite_ok", params: params) { return ok }
        try? await Task.sleep(nanoseconds: 1_500_000_000)
        return (try? await api.rpcBool("challenge_invite_ok", params: params)) ?? false
    }

    func join(challengeId: UUID, code: String, myName: String, context: ModelContext) async throws {
        guard let uid = api.userId else { throw SupabaseClient.SyncError.auth("Not signed in") }
        // 4B: a newcomer goes to the smaller team (the creator is on team 0). Readable only after joining,
        // so the team is set right after, from the members list.
        try await api.upsert(table: "challenge_members", rows: [member(challengeId: challengeId, uid: uid, name: myName, code: code.uppercased(), team: 0)])
        await refresh(context: context, force: true)
        if let c = challenge(challengeId), c.kind == .teams {
            let others = c.people.filter { !$0.isMe }
            let t0 = others.filter { $0.team == 0 }.count, t1 = others.filter { $0.team == 1 }.count
            if t1 < t0 { await setTeam(c, team: 1, context: context) }
        }
        pendingJoin = nil
    }

    // MARK: Settings, team, claps, baton, block, report, leave

    private func myRow(_ c: Challenge) -> ChallengeMemberRow? {
        guard let uid = api.userId, let me = c.me else { return nil }
        return ChallengeMemberRow(challengeId: c.id, userId: uid, displayName: myNames[c.id] ?? me.name, inviteCode: nil,
                                  team: me.team, shareNumbers: me.sharesNumbers, shareDetails: me.sharesDetails,
                                  shareMuscles: me.sharesMuscles, muscles: me.sharesMuscles ? ChallengeMuscle.list(me.muscles) : nil,
                                  musclesAt: me.sharesMuscles ? .now : nil, leftAt: nil)
    }

    /// 8A: what I share in this challenge. Turning a switch off also clears what was sent (nulls).
    func setSharing(_ c: Challenge, numbers: Bool, details: Bool, muscles: Bool, context: ModelContext) async {
        guard var row = myRow(c) else { return }
        row.shareNumbers = numbers
        row.shareDetails = details
        row.shareMuscles = muscles
        if !muscles { row.muscles = nil; row.musclesAt = nil }
        try? await api.upsert(table: "challenge_members", rows: [row])
        await refresh(context: context, force: true)
    }

    func setTeam(_ c: Challenge, team: Int, context: ModelContext) async {
        guard var row = myRow(c) else { return }
        row.team = team == 1 ? 1 : 0
        try? await api.upsert(table: "challenge_members", rows: [row])
        await refresh(context: context, force: true)
    }

    func clap(_ c: Challenge, _ p: ChallengePerson) async {
        guard let uid = api.userId, !p.isMe else { return }
        let row = ChallengeClapRow(challengeId: c.id, fromUser: uid, toUser: p.id, day: CrewDay.key(.now))
        if let i = challenges.firstIndex(where: { $0.id == c.id }), !challenges[i].claps.contains(row) { challenges[i].claps.append(row) }
        try? await api.upsert(table: "challenge_claps", rows: [row])
    }

    /// Clap from the overtake notification button (no screen open).
    func clap(challengeId: UUID, toUser: UUID) async {
        guard let uid = api.userId, api.isSignedIn else { return }
        try? await api.upsert(table: "challenge_claps", rows: [ChallengeClapRow(challengeId: challengeId, fromUser: uid, toUser: toUser, day: CrewDay.key(.now))])
    }

    func hasClapped(_ c: Challenge, _ p: ChallengePerson) -> Bool {
        guard let uid = api.userId else { return false }
        return c.claps.contains { $0.fromUser == uid && $0.toUser == p.id }
    }

    func clapsReceived(_ c: Challenge) -> Int {
        guard let uid = api.userId else { return 0 }
        return c.claps.filter { $0.toUser == uid }.count
    }

    /// 12B "Bu günü mən götürürəm": I take today. The first one to take it keeps it.
    @discardableResult
    func takeBaton(_ c: Challenge) async -> Bool {
        guard let uid = api.userId else { return false }
        let today = CrewDay.key(.now)
        if c.batons.contains(where: { $0.day == today }) { return false }
        let row = ChallengeBatonRow(challengeId: c.id, day: today, userId: uid)
        do {
            try await api.upsert(table: "challenge_baton", rows: [row])
            if let i = challenges.firstIndex(where: { $0.id == c.id }) { challenges[i].batons.append(row) }
            return true
        } catch {
            return false
        }
    }

    func block(_ p: ChallengePerson, context: ModelContext) async {
        guard let uid = api.userId else { return }
        try? await api.upsert(table: "crew_blocks", rows: [CrewBlockRow(blocker: uid, blocked: p.id)])
        await refresh(context: context, force: true)
    }

    func report(_ p: ChallengePerson, reason: String?) async {
        guard let uid = api.userId else { return }
        try? await api.upsert(table: "crew_reports", rows: [CrewReportRow(id: UUID(), reporter: uid, reported: p.id, crewId: nil,
                                                                          reason: reason.map { String($0.prefix(200)) })])
    }

    func leave(_ c: Challenge) async {
        guard var row = myRow(c) else { return }
        row.leftAt = .now
        row.shareMuscles = false
        row.muscles = nil
        try? await api.upsert(table: "challenge_members", rows: [row])
        challenges.removeAll { $0.id == c.id }
    }

    private func clean(_ name: String) -> String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Paya" : String(t.prefix(30))
    }
}

// MARK: - My own numbers for the challenge days

/// Everything Paya needs from Apple Health and the log for the days of my challenges, read once per refresh.
@MainActor
struct ChallengeSnapshot {
    struct Gym { var volume = 0.0; var sets = 0 }
    struct Work { let type: HKWorkoutActivityType; let day: String; let minutes: Double; let km: Double; let meters: Double; let ascent: Double }

    var steps: [String: Double] = [:]
    var walkKm: [String: Double] = [:]
    var exerciseMin: [String: Double] = [:]
    var sleepHours: [String: Double] = [:]
    var workouts: [Work] = []
    var gym: [String: Gym] = [:]
    var waterMet: Set<String> = []
    var muscles: [String: Double] = [:]

    static func load(from: Date, to: Date, context: ModelContext) async -> ChallengeSnapshot {
        var s = ChallengeSnapshot()
        let health = SourcePrefs.appleHealthOn
        let store = HealthKitManager.shared.healthStore
        if health {
            async let steps = ChallengeHealth.dailySum(.stepCount, unit: .count(), from: from, to: to, store: store)
            async let km = ChallengeHealth.dailySum(.distanceWalkingRunning, unit: .meterUnit(with: .kilo), from: from, to: to, store: store)
            async let ex = ChallengeHealth.dailySum(.appleExerciseTime, unit: .minute(), from: from, to: to, store: store)
            async let sleep = ChallengeHealth.sleepHours(from: from.addingTimeInterval(-86_400), to: to, store: store)
            async let works = ChallengeHealth.workouts(from: from, to: to, store: store)
            s.steps = await steps
            s.walkKm = await km
            s.exerciseMin = await ex
            s.sleepHours = await sleep
            s.workouts = (await works).map { w in
                Work(type: w.type, day: CrewDay.key(w.start), minutes: w.minutes, km: w.km, meters: w.meters, ascent: w.ascent)
            }
        }
        // Gym: Paya's own log (cardio imported from Apple Health is counted under its sport, not here).
        let pid = ActiveProfile.id
        let start = Calendar.current.startOfDay(for: from)
        let sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= start && $0.isCompleted },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        let cardio: Set<ActivityKind> = [.walk, .run, .hike, .ride, .swim]
        for sess in sessions where !cardio.contains(ActivityKind(sessionLabel: sess.sessionType)) {
            let sets = sess.exercises.flatMap(\.sets).filter { $0.isCompleted && !$0.isWarmUp }
            var g = s.gym[CrewDay.key(sess.date)] ?? Gym()
            g.volume += sets.reduce(0.0) { $0 + max(0, $1.volumeKg) }
            g.sets += sets.count
            s.gym[CrewDay.key(sess.date)] = g
        }
        // 7A: this week's muscles, the same numbers as the Weekly Body Map card.
        let weekAgo = Calendar.current.date(byAdding: .day, value: -7, to: .now) ?? .now
        let week = sessions.filter { $0.date >= weekAgo }
        var weekSessions = week
        if from > weekAgo {
            let wStart = weekAgo
            weekSessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= wStart && $0.isCompleted }))) ?? week
        }
        for mv in VolumeLandmarkEngine.weeklyVolume(sessions: weekSessions) {
            s.muscles[mv.muscleGroup] = (min(1, max(0.15, Double(mv.sets) / Double(max(1, mv.landmark.mavHigh)))) * 100).rounded() / 100
        }
        // Water: days where the glass goal was reached.
        let target = max(1, WaterStore.dailyTargetMl)
        let logs = (try? context.fetch(FetchDescriptor<HealthLog>(
            predicate: #Predicate<HealthLog> { $0.profileId == pid && $0.date >= start }))) ?? []
        for l in logs where l.waterMl >= target { s.waterMet.insert(CrewDay.key(l.date)) }
        return s
    }

    /// The counted number of one day for one challenge, and whether the day counts as active.
    func day(_ key: String, sport: ChallengeSport, metric: ChallengeMetric) -> ChallengeDay {
        switch sport {
        case .gym:
            guard let g = gym[key] else { return ChallengeDay() }
            switch metric {
            case .volume: return ChallengeDay(active: true, value: g.volume)
            case .sets: return ChallengeDay(active: true, value: Double(g.sets))
            default: return ChallengeDay(active: true, value: 1)
            }
        case .walk:
            if metric == .km {
                let v = walkKm[key] ?? 0
                return ChallengeDay(active: v >= 3, value: v)
            }
            let v = steps[key] ?? 0
            return ChallengeDay(active: v >= 5_000, value: v)
        case .all:
            let v = exerciseMin[key] ?? 0
            return ChallengeDay(active: v >= 10, value: v)
        case .sleep:
            let v = sleepHours[key] ?? 0
            return ChallengeDay(active: v >= 7, value: v)
        case .water:
            return waterMet.contains(key) ? ChallengeDay(active: true, value: 1) : ChallengeDay()
        default:
            let types = sport.workoutTypes
            let list = workouts.filter { $0.day == key && types.contains($0.type) }
            guard !list.isEmpty else { return ChallengeDay() }
            let v: Double
            switch metric {
            case .km: v = list.reduce(0) { $0 + $1.km }
            case .meters: v = list.reduce(0) { $0 + $1.meters }
            case .ascent: v = list.reduce(0) { $0 + $1.ascent }
            default: v = list.reduce(0) { $0 + $1.minutes }
            }
            return ChallengeDay(active: true, value: v)
        }
    }
}

/// Apple Health reads for challenges. Off the main thread; hand-typed entries are left out (3A).
nonisolated enum ChallengeHealth {
    struct RawWorkout: Sendable { let type: HKWorkoutActivityType; let start: Date; let minutes: Double; let km: Double; let meters: Double; let ascent: Double }

    private static var notTypedIn: NSPredicate {
        HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyWasUserEntered, operatorType: .notEqualTo, value: true)
    }
    private static func key(_ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: d)
    }

    /// One total per day (yyyy-MM-dd).
    static func dailySum(_ id: HKQuantityTypeIdentifier, unit: HKUnit, from: Date, to: Date, store: HKHealthStore) async -> [String: Double] {
        guard HKHealthStore.isHealthDataAvailable(), let type = HKQuantityType.quantityType(forIdentifier: id) else { return [:] }
        let cal = Calendar.current
        let anchor = cal.startOfDay(for: from)
        let pred = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: anchor, end: to, options: []), notTypedIn])
        return await withCheckedContinuation { cont in
            let q = HKStatisticsCollectionQuery(quantityType: type, quantitySamplePredicate: pred, options: .cumulativeSum,
                                                anchorDate: anchor, intervalComponents: DateComponents(day: 1))
            q.initialResultsHandler = { _, results, _ in
                var out: [String: Double] = [:]
                results?.enumerateStatistics(from: anchor, to: to) { st, _ in
                    if let v = st.sumQuantity()?.doubleValue(for: unit), v > 0 { out[key(st.startDate)] = v }
                }
                cont.resume(returning: out)
            }
            store.execute(q)
        }
    }

    /// Hours asleep per night, under the day you woke up. Overlapping sources (phone + Watch) are merged.
    static func sleepHours(from: Date, to: Date, store: HKHealthStore) async -> [String: Double] {
        guard HKHealthStore.isHealthDataAvailable(), let type = HKObjectType.categoryType(forIdentifier: .sleepAnalysis) else { return [:] }
        let pred = HKQuery.predicateForSamples(withStart: from, end: to, options: [])
        let samples: [HKCategorySample] = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: type, predicate: pred, limit: HKObjectQueryNoLimit,
                                  sortDescriptors: [NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)]) { _, s, _ in
                cont.resume(returning: (s as? [HKCategorySample]) ?? [])
            }
            store.execute(q)
        }
        let asleep: Set<Int> = [HKCategoryValueSleepAnalysis.asleepUnspecified.rawValue, HKCategoryValueSleepAnalysis.asleepCore.rawValue,
                                HKCategoryValueSleepAnalysis.asleepDeep.rawValue, HKCategoryValueSleepAnalysis.asleepREM.rawValue]
        var byNight: [String: [(Date, Date)]] = [:]
        for s in samples where asleep.contains(s.value) {
            byNight[key(s.endDate.addingTimeInterval(6 * 3600)), default: []].append((s.startDate, s.endDate))
        }
        var out: [String: Double] = [:]
        for (k, list) in byNight {
            var total = 0.0
            var curStart: Date? = nil, curEnd: Date? = nil
            for (a, b) in list.sorted(by: { $0.0 < $1.0 }) {
                if let e = curEnd, a <= e { curEnd = max(e, b) }
                else {
                    if let s0 = curStart, let e0 = curEnd { total += e0.timeIntervalSince(s0) }
                    curStart = a; curEnd = b
                }
            }
            if let s0 = curStart, let e0 = curEnd { total += e0.timeIntervalSince(s0) }
            if total > 0 { out[k] = total / 3600 }
        }
        return out
    }

    /// Workouts of every kind, typed-in ones left out.
    static func workouts(from: Date, to: Date, store: HKHealthStore) async -> [RawWorkout] {
        guard HKHealthStore.isHealthDataAvailable() else { return [] }
        let pred = NSCompoundPredicate(andPredicateWithSubpredicates: [
            HKQuery.predicateForSamples(withStart: Calendar.current.startOfDay(for: from), end: to, options: []), notTypedIn])
        let list: [HKWorkout] = await withCheckedContinuation { cont in
            let q = HKSampleQuery(sampleType: HKObjectType.workoutType(), predicate: pred, limit: HKObjectQueryNoLimit, sortDescriptors: nil) { _, s, _ in
                cont.resume(returning: (s as? [HKWorkout]) ?? [])
            }
            store.execute(q)
        }
        func sum(_ w: HKWorkout, _ id: HKQuantityTypeIdentifier, _ unit: HKUnit) -> Double {
            guard let t = HKQuantityType.quantityType(forIdentifier: id) else { return 0 }
            return w.statistics(for: t)?.sumQuantity()?.doubleValue(for: unit) ?? 0
        }
        return list.map { w in
            let kmId: HKQuantityTypeIdentifier = w.workoutActivityType == .cycling || w.workoutActivityType == .handCycling ? .distanceCycling : .distanceWalkingRunning
            let km = w.workoutActivityType == .swimming ? 0 : sum(w, kmId, .meterUnit(with: .kilo))
            let meters = w.workoutActivityType == .swimming ? sum(w, .distanceSwimming, .meter()) : 0
            let ascent = (w.metadata?[HKMetadataKeyElevationAscended] as? HKQuantity)?.doubleValue(for: .meter()) ?? 0
            return RawWorkout(type: w.workoutActivityType, start: w.startDate, minutes: w.duration / 60, km: km, meters: meters, ascent: ascent)
        }
    }
}
