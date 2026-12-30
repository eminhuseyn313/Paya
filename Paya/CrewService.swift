import Foundation
import SwiftData

// MARK: - Gym Duo / Crew: data (backlog wave 1, item 3 · Emin liked 3A and 3B, Dec 23)
// Talks to the tables in supabase/migrations/20261223000000_gym_duo_crews.sql through the
// existing SupabaseClient REST helpers (upsert / fetch). One crew = 2 people (shown as the
// photo duel, 3A) or 3 to 6 people (shown as the weekly board, 3B).
// Each phone uploads only its own daily summary: trained yes/no, total volume, set count,
// record count, last session name and time. Per-set weights never leave the phone, and
// volume / sets / records go up as NULL when the person turned that sharing off.

struct CrewRow: Codable, Identifiable, Hashable {
    var id: UUID
    var createdBy: UUID
    var stake: String?
    var startsOn: String      // yyyy-MM-dd
    var endsOn: String
    /// Read only (never written): tells which 30-day round this is.
    var createdAt: Date? = nil

    enum CodingKeys: String, CodingKey { case id, createdBy, stake, startsOn, endsOn, createdAt }

    /// stake is always written (null when removed), so taking a stake off really clears it.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(createdBy, forKey: .createdBy)
        if let stake { try c.encode(stake, forKey: .stake) } else { try c.encodeNil(forKey: .stake) }
        try c.encode(startsOn, forKey: .startsOn)
        try c.encode(endsOn, forKey: .endsOn)
    }
}

struct CrewMemberRow: Codable, Hashable {
    var crewId: UUID
    var userId: UUID
    var displayName: String
    var inviteCode: String?
    var shareVolume: Bool
    var shareSets: Bool
    var leftAt: Date?

    enum CodingKeys: String, CodingKey { case crewId, userId, displayName, inviteCode, shareVolume, shareSets, leftAt }

    /// left_at is always written (null when active) so a person who left can join again.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(crewId, forKey: .crewId)
        try c.encode(userId, forKey: .userId)
        try c.encode(displayName, forKey: .displayName)
        try c.encodeIfPresent(inviteCode, forKey: .inviteCode)
        try c.encode(shareVolume, forKey: .shareVolume)
        try c.encode(shareSets, forKey: .shareSets)
        if let leftAt { try c.encode(leftAt, forKey: .leftAt) } else { try c.encodeNil(forKey: .leftAt) }
    }
}

struct CrewInviteRow: Codable {
    var code: String
    var crewId: UUID
    var createdBy: UUID
}

struct CrewDailyRow: Codable, Hashable {
    var userId: UUID
    var day: String           // yyyy-MM-dd
    var trained: Bool
    var volumeKg: Double?
    var sets: Int?
    var prs: Int?
    var sessionName: String?
    var sessionAt: Date?

    enum CodingKeys: String, CodingKey { case userId, day, trained, volumeKg, sets, prs, sessionName, sessionAt }

    /// Writes explicit nulls so turning sharing off also clears numbers uploaded earlier.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(userId, forKey: .userId)
        try c.encode(day, forKey: .day)
        try c.encode(trained, forKey: .trained)
        if let volumeKg { try c.encode(volumeKg, forKey: .volumeKg) } else { try c.encodeNil(forKey: .volumeKg) }
        if let sets { try c.encode(sets, forKey: .sets) } else { try c.encodeNil(forKey: .sets) }
        if let prs { try c.encode(prs, forKey: .prs) } else { try c.encodeNil(forKey: .prs) }
        if let sessionName { try c.encode(sessionName, forKey: .sessionName) } else { try c.encodeNil(forKey: .sessionName) }
        if let sessionAt { try c.encode(sessionAt, forKey: .sessionAt) } else { try c.encodeNil(forKey: .sessionAt) }
    }
}

struct CrewClapRow: Codable, Hashable {
    var crewId: UUID
    var fromUser: UUID
    var toUser: UUID
    var day: String
}

struct CrewBlockRow: Codable { var blocker: UUID; var blocked: UUID }
struct CrewReportRow: Codable { var id: UUID; var reporter: UUID; var reported: UUID; var crewId: UUID?; var reason: String? }

/// One person in the crew, with what the screens need.
struct CrewPerson: Identifiable, Hashable {
    let id: UUID
    let name: String
    let isMe: Bool
    let colorHex: String
    var days: [String: CrewDailyRow]   // keyed by yyyy-MM-dd

    func trained(on day: String) -> Bool { days[day]?.trained ?? false }
    var lastSession: CrewDailyRow? {
        days.values.filter { $0.trained && $0.sessionAt != nil }.max { ($0.sessionAt ?? .distantPast) < ($1.sessionAt ?? .distantPast) }
    }

    /// Totals over a list of days. nil when the person does not share that number.
    func total(_ metric: CrewMetric, over list: [String]) -> Double? {
        switch metric {
        case .days: return Double(list.filter { trained(on: $0) }.count)
        case .volume:
            let v = list.compactMap { days[$0]?.volumeKg }
            return list.contains { days[$0]?.trained == true } && v.isEmpty ? nil : v.reduce(0, +)
        case .sets:
            let v = list.compactMap { days[$0]?.sets }
            return list.contains { days[$0]?.trained == true } && v.isEmpty ? nil : Double(v.reduce(0, +))
        case .records:
            let v = list.compactMap { days[$0]?.prs }
            return list.contains { days[$0]?.trained == true } && v.isEmpty ? nil : Double(v.reduce(0, +))
        }
    }
}

enum CrewMetric: String, CaseIterable, Identifiable {
    case days, volume, sets, records
    var id: String { rawValue }
}

enum CrewDay {
    static let fmt: DateFormatter = {
        let f = DateFormatter()
        f.calendar = Calendar(identifier: .gregorian)
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = .current
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()
    static func key(_ d: Date) -> String { fmt.string(from: d) }
    static func date(_ s: String) -> Date? { fmt.date(from: s) }
    /// Day keys from `from` to `to`, both included.
    static func range(from: Date, to: Date) -> [String] {
        var out: [String] = []
        var d = Calendar.current.startOfDay(for: from)
        let end = Calendar.current.startOfDay(for: to)
        while d <= end, out.count < 400 {
            out.append(key(d))
            d = Calendar.current.date(byAdding: .day, value: 1, to: d) ?? end.addingTimeInterval(86_400)
        }
        return out
    }
    static func lastDays(_ n: Int) -> [String] {
        range(from: Calendar.current.date(byAdding: .day, value: -(n - 1), to: .now) ?? .now, to: .now)
    }
    static func thisWeek() -> [String] {
        let cal = Calendar.current
        let start = cal.dateInterval(of: .weekOfYear, for: .now)?.start ?? .now
        return range(from: start, to: cal.date(byAdding: .day, value: 6, to: start) ?? .now)
    }
}

@MainActor @Observable
final class CrewService {
    static let shared = CrewService()

    private let api = SupabaseClient.shared
    static let colors = ["FF7A45", "60A5FA", "A594F9", "2DD4BF", "FBBF24", "F472B6"]

    var crew: CrewRow? = nil
    var people: [CrewPerson] = []
    var claps: [CrewClapRow] = []
    var loading = false
    var lastError: String? = nil
    var myShareVolume = true
    var myShareSets = true
    /// My name as saved on my member row (so saving settings or leaving never renames me).
    private var myDisplayName: String? = nil

    var me: CrewPerson? { people.first(where: \.isMe) }
    var isSignedIn: Bool { api.isSignedIn && api.userId != nil }

    // MARK: Load

    /// Dec 27 (Emin: "It takes a time to load Gym Duo information, the actual one"). Before, the card showed
    /// "Invite a friend" until 8 server calls had run one after another, and my own upload ran first.
    /// Now: the last good copy shows at once (saved on the phone), the calls run side by side, the upload
    /// runs after the screen is filled, and two cards asking at the same time share one refresh.
    /// True once a saved copy or a server answer is in, so the card never shows "Invite a friend" while loading.
    private(set) var hasLoadedOnce = false
    private var inflight: Task<Void, Never>? = nil
    private var lastSuccess: Date? = nil
    private var olderFetchedFor: String? = nil
    private var olderRows: [CrewDailyRow] = []

    /// Dec 30 (Emin: "Gym Duo app açılanda yüklənməmiş olur"): called when the app opens or comes back, so the
    /// card has its numbers before Home scrolls to it (Home is a lazy list: the card's own load waited for that).
    /// Coming back after a minute or more asks the server again; a failed load tries once more after 3 s.
    func warmUp(context: ModelContext) async {
        guard isSignedIn else { return }
        loadCacheIfNeeded()
        let stale = lastSuccess.map { Date().timeIntervalSince($0) > 60 } ?? true
        await refresh(context: context, force: stale)
        if lastSuccess == nil || lastError != nil {
            try? await Task.sleep(nanoseconds: 3_000_000_000)
            guard !Task.isCancelled else { return }
            await refresh(context: context, force: true)
        }
        await ChallengeService.shared.refresh(context: context)
    }

    func refresh(context: ModelContext, force: Bool = false) async {
        guard api.userId != nil, api.isSignedIn else { crew = nil; people = []; hasLoadedOnce = true; return }
        loadCacheIfNeeded()
        if let running = inflight {
            await running.value
            if !force { return }
        }
        if !force, let last = lastSuccess, Date().timeIntervalSince(last) < 20 { return }
        let task = Task { await self.load(context: context) }
        inflight = task
        await task.value
        inflight = nil
    }

    private func load(context: ModelContext) async {
        guard let uid = api.userId else { return }
        loading = true
        defer { loading = false; hasLoadedOnce = true }
        do {
            let mine = try await api.fetch(table: "crew_members", type: CrewMemberRow.self,
                                           query: "user_id=eq.\(uid.uuidString)&left_at=is.null&order=joined_at.desc&limit=1")
            guard let membership = mine.first else {
                crew = nil; people = []; claps = []; myDisplayName = nil
                lastSuccess = .now; saveCache(uid: uid)
                return
            }
            myShareVolume = membership.shareVolume
            myShareSets = membership.shareSets
            myDisplayName = membership.displayName
            let crewId = membership.crewId.uuidString
            // Side by side: the crew, its members, my blocks and today's claps.
            async let crewRows = api.fetch(table: "crews", type: CrewRow.self, query: "id=eq.\(crewId)")
            async let memberRows = api.fetch(table: "crew_members", type: CrewMemberRow.self,
                                             query: "crew_id=eq.\(crewId)&left_at=is.null&order=joined_at.asc")
            async let blockRows = api.fetch(table: "crew_blocks", type: CrewBlockRow.self, query: "blocker=eq.\(uid.uuidString)")
            async let clapRows = api.fetch(table: "crew_claps", type: CrewClapRow.self,
                                           query: "crew_id=eq.\(crewId)&day=eq.\(CrewDay.key(.now))")
            var c = (try await crewRows).first
            let members = try await memberRows
            let blocked = Set((try await blockRows).map(\.blocked))
            let todaysClaps = try await clapRows
            // When the 30 days are over, the next 30-day round starts by itself (Emin's pick A, Dec 23).
            // Any member's phone may do this; both write the same dates, so it is safe if two do.
            if var cc = c, let next = Self.nextRound(startsOn: cc.startsOn, endsOn: cc.endsOn) {
                cc.startsOn = next.start
                cc.endsOn = next.end
                c = cc
                let up = cc
                Task { try? await self.api.upsert(table: "crews", rows: [up]) }
            }
            let visible = members.filter { !blocked.contains($0.userId) }
            let ids = visible.map { $0.userId.uuidString }.joined(separator: ",")
            let since = CrewDay.key(Calendar.current.date(byAdding: .day, value: -400, to: .now) ?? .now)
            let daily = ids.isEmpty ? [] : try await api.fetch(table: "crew_daily", type: CrewDailyRow.self,
                                                                query: "user_id=in.(\(ids))&day=gte.\(since)")
            crew = c
            claps = todaysClaps
            people = Self.build(visible, rows: daily + olderRows.filter { r in visible.contains { $0.userId == r.userId } }, uid: uid)
            lastError = nil
            lastSuccess = .now
            saveCache(uid: uid)

            // After the screen has the numbers: my upload (it retries next time if it fails), then my own
            // rows again so today's workout shows; and the old history (Wave 7 · 1A "All") once per day.
            let me = uid
            Task {
                if (try? await self.pushMyDays(context: context)) != nil,
                   let fresh = try? await self.api.fetch(table: "crew_daily", type: CrewDailyRow.self,
                                                         query: "user_id=eq.\(me.uuidString)&day=gte.\(since)"),
                   let i = self.people.firstIndex(where: { $0.isMe }) {
                    var p = self.people[i]
                    for r in fresh { p.days[r.day] = r }
                    self.people[i] = p
                    self.saveCache(uid: me)
                }
                let dayKey = CrewDay.key(.now) + ids
                if self.olderFetchedFor != dayKey, !ids.isEmpty,
                   let older = try? await self.api.fetch(table: "crew_daily", type: CrewDailyRow.self,
                                                         query: "user_id=in.(\(ids))&day=lt.\(since)&trained=is.true&order=day.desc") {
                    self.olderFetchedFor = dayKey
                    self.olderRows = older
                    self.people = self.people.map { person in
                        var p = person
                        for r in older where r.userId == p.id && p.days[r.day] == nil { p.days[r.day] = r }
                        return p
                    }
                    self.saveCache(uid: me)
                }
            }
        } catch {
            // A saved copy stays on screen; the line says why it could not be updated.
            lastError = ServerProblem.text(for: error, action: ("Couldn't load your crew.", "Komanda yüklənmədi."))
        }
    }

    private static func build(_ visible: [CrewMemberRow], rows: [CrewDailyRow], uid: UUID) -> [CrewPerson] {
        var byUser: [UUID: [String: CrewDailyRow]] = [:]
        for r in rows { byUser[r.userId, default: [:]][r.day] = byUser[r.userId]?[r.day] ?? r }
        var out = visible.enumerated().map { i, m in
            CrewPerson(id: m.userId, name: m.displayName, isMe: m.userId == uid,
                       colorHex: m.userId == uid ? colors[0] : colors[(i % (colors.count - 1)) + 1],
                       days: byUser[m.userId] ?? [:])
        }
        // Me first, then by join order.
        out.sort { $0.isMe && !$1.isMe }
        return out
    }

    // MARK: Saved copy on the phone (shown at once next time)

    private struct Cache: Codable {
        struct Person: Codable { var id: UUID; var name: String; var isMe: Bool; var colorHex: String; var days: [CrewDailyRow] }
        var uid: UUID
        var crew: CrewRow?
        var people: [Person]
        var claps: [CrewClapRow]
        var shareVolume: Bool
        var shareSets: Bool
        var displayName: String?
    }
    private var cacheTried = false
    private static var cacheURL: URL? {
        FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first?.appendingPathComponent("gym-duo-cache.json")
    }

    /// Shows the saved copy at once (call on appear, before the server answers).
    func loadCacheIfNeeded() {
        // Dec 30: before sign-in has finished there is no user id yet; try again later instead of never.
        guard !cacheTried, api.userId != nil else { return }
        cacheTried = true
        guard crew == nil, people.isEmpty, let uid = api.userId, let url = Self.cacheURL,
              let data = try? Data(contentsOf: url),   // preflight-ok: one small file (a few KB), read once per launch
              let c = try? JSONDecoder().decode(Cache.self, from: data), c.uid == uid else { return }
        crew = c.crew
        people = c.people.map { CrewPerson(id: $0.id, name: $0.name, isMe: $0.isMe, colorHex: $0.colorHex,
                                           days: Dictionary($0.days.map { ($0.day, $0) }, uniquingKeysWith: { a, _ in a })) }
        claps = c.claps.filter { $0.day == CrewDay.key(.now) }
        myShareVolume = c.shareVolume
        myShareSets = c.shareSets
        myDisplayName = c.displayName
        hasLoadedOnce = true
    }

    private func saveCache(uid: UUID) {
        let c = Cache(uid: uid, crew: crew,
                      people: people.map { .init(id: $0.id, name: $0.name, isMe: $0.isMe, colorHex: $0.colorHex, days: Array($0.days.values)) },
                      claps: claps, shareVolume: myShareVolume, shareSets: myShareSets, displayName: myDisplayName)
        guard let url = Self.cacheURL, let data = try? JSONEncoder().encode(c) else { return }
        Task.detached(priority: .utility) { try? data.write(to: url, options: .atomic) }
    }

    // MARK: Upload my last 35 days (only summaries)

    func pushMyDays(context: ModelContext) async throws {
        guard let uid = api.userId else { return }
        let pid = ActiveProfile.id
        let start = Calendar.current.date(byAdding: .day, value: -35, to: Calendar.current.startOfDay(for: .now)) ?? .now
        var sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
            predicate: #Predicate<TrainingSession> { $0.profileId == pid && $0.date >= start && $0.isCompleted },
            sortBy: [SortDescriptor(\.date)]))) ?? []
        // Dec 27 (Emin: "Gym duo data disappears, my wife and me data disappeared"): with no profile id saved
        // the filter above matches nothing. Then read all completed workouts on this phone instead.
        if sessions.isEmpty && pid == nil {
            sessions = (try? context.fetch(FetchDescriptor<TrainingSession>(
                predicate: #Predicate<TrainingSession> { $0.date >= start && $0.isCompleted },
                sortBy: [SortDescriptor(\.date)]))) ?? []
        }
        var byDay: [String: [TrainingSession]] = [:]
        for s in sessions { byDay[CrewDay.key(s.date), default: []].append(s) }
        let rows: [CrewDailyRow] = CrewDay.range(from: start, to: .now).map { day in
            let list = byDay[day] ?? []
            let sets = list.flatMap(\.exercises).flatMap(\.sets).filter { $0.isCompleted && !$0.isWarmUp }
            let volume = sets.reduce(0.0) { $0 + max(0, $1.volumeKg) }
            let prs = list.flatMap(\.exercises).filter(\.isPersonalBest).count
            let last = list.last
            return CrewDailyRow(userId: uid, day: day, trained: !list.isEmpty,
                                volumeKg: myShareVolume && !list.isEmpty ? (volume * 10).rounded() / 10 : nil,
                                sets: myShareSets && !list.isEmpty ? sets.count : nil,
                                prs: myShareSets && !list.isEmpty ? prs : nil,
                                sessionName: last.map { String($0.sessionType.prefix(40)) },
                                sessionAt: last?.date)
        }
        // Dec 27 (same report): this used to send all 35 days, including "not trained" for every day the
        // phone found nothing. One empty read (wrong profile, store still opening) then wiped the trained
        // days on the server for the whole crew to see. Now only trained days are sent: a day the server
        // already has as trained is never turned back into "not trained" by this phone.
        let trainedRows = rows.filter(\.trained)
        guard !trainedRows.isEmpty else { return }
        try await api.upsert(table: "crew_daily", rows: trainedRows)
    }

    // MARK: Create, invite, join

    /// Starts a new crew with me in it and returns a 6-letter invite code.
    func createCrew(myName: String, stake: String?) async throws -> String {
        guard let uid = api.userId else { throw SupabaseClient.SyncError.auth("Not signed in") }
        let id = UUID()
        let start = Calendar.current.startOfDay(for: .now)
        let row = CrewRow(id: id, createdBy: uid, stake: stake, startsOn: CrewDay.key(start),
                          endsOn: CrewDay.key(Calendar.current.date(byAdding: .day, value: 30, to: start) ?? start))
        try await api.upsert(table: "crews", rows: [row])
        try await api.upsert(table: "crew_members", rows: [CrewMemberRow(crewId: id, userId: uid, displayName: clean(myName),
                                                                          inviteCode: nil, shareVolume: true, shareSets: true, leftAt: nil)])
        return try await newInvite(crewId: id)
    }

    func newInvite(crewId: UUID) async throws -> String {
        guard let uid = api.userId else { throw SupabaseClient.SyncError.auth("Not signed in") }
        let letters = Array("ABCDEFGHJKLMNPQRSTUVWXYZ23456789")
        let code = String((0..<6).map { _ in letters.randomElement()! })
        try await api.upsert(table: "crew_invites", rows: [CrewInviteRow(code: code, crewId: crewId, createdBy: uid)])
        return code
    }

    /// The text and link shared with a friend.
    /// T3 (Dec 24): an https link, so WhatsApp and Messages make it tappable. The page
    /// (docs/join.html on Paya's website) opens paya://crew/join with the same c and k.
    func inviteLink(crewId: UUID, code: String) -> URL {
        URL(string: "\(CrewInviteInbox.webBase)?c=\(crewId.uuidString)&k=\(code)")!
    }

    func join(crewId: UUID, code: String, myName: String, context: ModelContext) async throws {
        guard let uid = api.userId else { throw SupabaseClient.SyncError.auth("Not signed in") }
        // The screens show one crew at a time: after joining a new one, leave the old one,
        // so my days stop going to a crew I can no longer see.
        let previous = (crew?.id != crewId) ? myMemberRow(uid: uid) : nil
        try await api.upsert(table: "crew_members", rows: [CrewMemberRow(crewId: crewId, userId: uid, displayName: clean(myName),
                                                                          inviteCode: code.uppercased(), shareVolume: true, shareSets: true, leftAt: nil)])
        if var old = previous {
            old.leftAt = .now
            try? await api.upsert(table: "crew_members", rows: [old])
        }
        await refresh(context: context, force: true)
    }

    // MARK: Settings, claps, stake, block, report, leave

    func setSharing(volume: Bool, sets: Bool, context: ModelContext) async {
        guard let uid = api.userId, let mine = myMemberRow(uid: uid) else { return }
        var row = mine
        row.shareVolume = volume
        row.shareSets = sets
        myShareVolume = volume
        myShareSets = sets
        try? await api.upsert(table: "crew_members", rows: [row])
        await refresh(context: context, force: true)
    }

    func setStake(_ text: String?) async {
        guard var c = crew else { return }
        c.stake = text.map { String($0.prefix(60)) }
        crew = c
        try? await api.upsert(table: "crews", rows: [c])
    }

    func clap(_ person: CrewPerson) async {
        guard let uid = api.userId, let crew, !person.isMe else { return }
        let row = CrewClapRow(crewId: crew.id, fromUser: uid, toUser: person.id, day: CrewDay.key(.now))
        if !claps.contains(row) { claps.append(row) }
        try? await api.upsert(table: "crew_claps", rows: [row])
    }

    func hasClapped(_ person: CrewPerson) -> Bool {
        guard let uid = api.userId else { return false }
        return claps.contains { $0.fromUser == uid && $0.toUser == person.id }
    }

    func clapsReceivedToday() -> Int {
        guard let uid = api.userId else { return 0 }
        return claps.filter { $0.toUser == uid }.count
    }

    func block(_ person: CrewPerson, context: ModelContext) async {
        guard let uid = api.userId else { return }
        try? await api.upsert(table: "crew_blocks", rows: [CrewBlockRow(blocker: uid, blocked: person.id)])
        await refresh(context: context, force: true)
    }

    func report(_ person: CrewPerson, reason: String?) async {
        guard let uid = api.userId else { return }
        try? await api.upsert(table: "crew_reports", rows: [CrewReportRow(id: UUID(), reporter: uid, reported: person.id,
                                                                          crewId: crew?.id, reason: reason.map { String($0.prefix(200)) })])
    }

    func leave(context: ModelContext) async {
        guard let uid = api.userId, let mine = myMemberRow(uid: uid) else { return }
        var row = mine
        row.leftAt = .now
        try? await api.upsert(table: "crew_members", rows: [row])
        crew = nil
        people = []
        claps = []
        myDisplayName = nil
    }

    // MARK: Helpers

    private func myMemberRow(uid: UUID) -> CrewMemberRow? {
        guard let crew else { return nil }
        return CrewMemberRow(crewId: crew.id, userId: uid, displayName: myDisplayName ?? me?.name ?? "Paya",
                             inviteCode: nil, shareVolume: myShareVolume, shareSets: myShareSets, leftAt: nil)
    }

    private func clean(_ name: String) -> String {
        let t = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? "Paya" : String(t.prefix(30))
    }

    /// The round after the one that ended, counted from the old end date in 30-day steps,
    /// so every member's phone arrives at the same dates. nil while the round is still on.
    static func nextRound(startsOn: String, endsOn: String, now: Date = .now) -> (start: String, end: String)? {
        let cal = Calendar.current
        let today = cal.startOfDay(for: now)
        guard let end = CrewDay.date(endsOn), today >= end else { return nil }
        var start = end
        while let n = cal.date(byAdding: .day, value: 30, to: start), n <= today { start = n }
        guard let newEnd = cal.date(byAdding: .day, value: 30, to: start) else { return nil }
        return (CrewDay.key(start), CrewDay.key(newEnd))
    }

    /// 1 for the first 30 days, then 2, 3… as rounds restart by themselves (shown as "Round 2").
    var round: Int {
        guard let crew, let made = crew.createdAt, let s = CrewDay.date(crew.startsOn) else { return 1 }
        let cal = Calendar.current
        let days = cal.dateComponents([.day], from: cal.startOfDay(for: made), to: s).day ?? 0
        return max(1, days / 30 + 1)
    }

    /// Days left in the duel (0 when over).
    var daysLeft: Int {
        guard let crew, let end = CrewDay.date(crew.endsOn) else { return 0 }
        return max(0, Calendar.current.dateComponents([.day], from: Calendar.current.startOfDay(for: .now), to: end).day ?? 0)
    }

    /// Day keys of the current duel, from its start to today (never past its last day,
    /// so the score counts the same 30 days the dot rows show).
    var duelDays: [String] {
        guard let crew, let s = CrewDay.date(crew.startsOn) else { return CrewDay.lastDays(30) }
        let lastDay = CrewDay.date(crew.endsOn)?.addingTimeInterval(-1) ?? .now
        return CrewDay.range(from: s, to: min(.now, lastDay))
    }

    /// All day keys of the duel (past and coming), for the dot rows.
    var duelAllDays: [String] {
        guard let crew, let s = CrewDay.date(crew.startsOn), let e = CrewDay.date(crew.endsOn) else { return CrewDay.lastDays(30) }
        return CrewDay.range(from: s, to: e.addingTimeInterval(-1))
    }
}

/// paya://crew/join?c=<crew id>&k=<code> → kept until the Home card shows the join sheet.
enum CrewInviteInbox {
    static let key = "crew_pending_invite"
    /// The web page an invite link points to (T3). Also accepted here, for when it
    /// opens Paya directly (a universal link, once Paya's site is set up for one).
    static let webBase = "https://eminhuseyn313.github.io/Paya/join.html"
    static func receive(_ url: URL) -> Bool {
        let isApp = url.scheme == "paya" && url.host == "crew"
        let isWeb = url.scheme == "https" && url.host == "eminhuseyn313.github.io" && url.path == "/Paya/join.html"
        guard isApp || isWeb,
              let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems,
              let c = items.first(where: { $0.name == "c" })?.value, UUID(uuidString: c) != nil,
              let k = items.first(where: { $0.name == "k" })?.value, k.count == 6 else { return false }
        UserDefaults.standard.set("\(c)|\(k.uppercased())", forKey: key)
        NotificationCenter.default.post(name: .payaCrewInviteReceived, object: nil)
        return true
    }
    static func take() -> (crewId: UUID, code: String)? {
        guard let s = UserDefaults.standard.string(forKey: key) else { return nil }
        let parts = s.split(separator: "|")
        guard parts.count == 2, let id = UUID(uuidString: String(parts[0])) else { return nil }
        return (id, String(parts[1]))
    }
    static func clear() { UserDefaults.standard.removeObject(forKey: key) }
}

extension Notification.Name {
    static let payaCrewInviteReceived = Notification.Name("payaCrewInviteReceived")
}
