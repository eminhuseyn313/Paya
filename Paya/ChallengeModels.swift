import SwiftUI
import HealthKit

// MARK: - Backlog GG: Gym Duo group challenges (Emin's picks, Dec 26)
//
// 1A sport tiles · 2B finish line · 3A raw number · 4B team vs team · 5B podium · 6B you vs friend
// 7A this week's muscles (with permission) · 8A switch list · 9A badges · 10A overtake alert
// 11A card carousel on Home · 12B relay chain.
//
// A challenge is separate from the Gym Duo crew (CrewService): the crew keeps its photo duel,
// weekly board and everything else; challenges sit next to it in the Home carousel.
// Tables: supabase/migrations/20261226000000_challenges.sql (also in safe_setup.sql).
// Words: NCopy.t(English, Azerbaijani), the same helper the notifications use.

/// The 13 sports of the mock (1A). Each has the numbers it can count.
enum ChallengeSport: String, CaseIterable, Identifiable, Codable {
    case gym, walk, run, swim, ride, hike, yoga, ball, dance, hiit, all, sleep, water
    var id: String { rawValue }

    var title: String {
        switch self {
        case .gym: return NCopy.t("Gym", "Zal")
        case .walk: return NCopy.t("Walking", "Gəzinti")
        case .run: return NCopy.t("Running", "Qaçış")
        case .swim: return NCopy.t("Swimming", "Üzgüçülük")
        case .ride: return NCopy.t("Cycling", "Velosiped")
        case .hike: return NCopy.t("Hiking", "Yürüş")
        case .yoga: return NCopy.t("Yoga", "Yoqa")
        case .ball: return NCopy.t("Team sports", "Komanda idmanı")
        case .dance: return NCopy.t("Dance", "Rəqs")
        case .hiit: return NCopy.t("HIIT / cardio", "HIIT / kardio")
        case .all: return NCopy.t("Any movement", "İstənilən hərəkət")
        case .sleep: return NCopy.t("Sleep", "Yuxu")
        case .water: return NCopy.t("Water", "Su")
        }
    }

    var icon: String {
        switch self {
        case .gym: return "dumbbell.fill"
        case .walk: return "figure.walk"
        case .run: return "figure.run"
        case .swim: return "figure.pool.swim"
        case .ride: return "figure.outdoor.cycle"
        case .hike: return "figure.hiking"
        case .yoga: return "figure.yoga"
        case .ball: return "soccerball"
        case .dance: return "figure.dance"
        case .hiit: return "figure.highintensity.intervaltraining"
        case .all: return "flame.fill"
        case .sleep: return "moon.fill"
        case .water: return "drop.fill"
        }
    }

    var color: Color {
        switch self {
        case .gym: return Color(crewHex: "FF7A45")
        case .walk: return Color(crewHex: "4ADE80")
        case .run: return Color(crewHex: "F87171")
        case .swim: return Color(crewHex: "60A5FA")
        case .ride: return Color(crewHex: "2DD4BF")
        case .hike: return Color(crewHex: "A3E635")
        case .yoga: return Color(crewHex: "A594F9")
        case .ball: return Color(crewHex: "FBBF24")
        case .dance: return Color(crewHex: "F472B6")
        case .hiit: return Color(crewHex: "FB923C")
        case .all: return Color(crewHex: "FDE047")
        case .sleep: return Color(crewHex: "818CF8")
        case .water: return Color(crewHex: "38BDF8")
        }
    }

    /// What can be counted, first = default.
    var metrics: [ChallengeMetric] {
        switch self {
        case .gym: return [.days, .volume, .sets]
        case .walk: return [.steps, .km]
        case .run, .ride: return [.km, .minutes]
        case .swim: return [.meters, .minutes]
        case .hike: return [.km, .ascent]
        case .yoga, .ball, .dance, .hiit, .all: return [.minutes]
        case .sleep: return [.hours]
        case .water: return [.goalDays]
        }
    }

    /// Apple Health workout types that count for this sport (gym, steps, sleep and water come from elsewhere).
    var workoutTypes: Set<HKWorkoutActivityType> {
        switch self {
        case .walk: return [.walking]
        case .run: return [.running]
        case .swim: return [.swimming]
        case .ride: return [.cycling, .handCycling]
        case .hike: return [.hiking]
        case .yoga: return [.yoga, .pilates, .mindAndBody, .flexibility, .taiChi]
        case .ball: return [.soccer, .basketball, .tennis, .volleyball, .americanFootball, .handball, .badminton,
                            .tableTennis, .rugby, .hockey, .squash, .cricket, .baseball, .racquetball, .pickleball]
        case .dance: return [.cardioDance, .socialDance]
        case .hiit: return [.highIntensityIntervalTraining, .mixedCardio, .crossTraining, .jumpRope, .kickboxing,
                            .boxing, .elliptical, .stairClimbing, .stepTraining, .rowing]
        default: return []
        }
    }
}

/// What a challenge counts (3A: the raw number, no handicap).
enum ChallengeMetric: String, CaseIterable, Identifiable, Codable {
    case days, volume, sets, steps, km, minutes, meters, ascent, hours
    case goalDays = "goal_days"
    var id: String { rawValue }

    var title: String {
        switch self {
        case .days: return NCopy.t("Training days", "Məşq günü")
        case .volume: return NCopy.t("Volume", "Cəmi yük")
        case .sets: return NCopy.t("Sets", "Set")
        case .steps: return NCopy.t("Steps", "Addım")
        case .km: return "km"
        case .minutes: return NCopy.t("Minutes", "Dəqiqə")
        case .meters: return NCopy.t("Metres", "Metr")
        case .ascent: return NCopy.t("Climb, m", "Qalxma, m")
        case .hours: return NCopy.t("Hours", "Saat")
        case .goalDays: return NCopy.t("Goal days", "Hədəf günü")
        }
    }

    /// Short unit after a number ("42 km", "12 400 addım").
    var unit: String {
        switch self {
        case .days, .goalDays: return NCopy.t("days", "gün")
        case .volume: return "kg"
        case .sets: return NCopy.t("sets", "set")
        case .steps: return NCopy.t("steps", "addım")
        case .km: return "km"
        case .minutes: return NCopy.t("min", "dəq")
        case .meters, .ascent: return "m"
        case .hours: return NCopy.t("h", "saat")
        }
    }

    /// Finish line suggested for a 30-day race, and the step of the + / − buttons.
    var defaultTarget: Double {
        switch self {
        case .days: return 12
        case .volume: return 100_000
        case .sets: return 300
        case .steps: return 300_000
        case .km: return 100
        case .minutes: return 600
        case .meters: return 10_000
        case .ascent: return 2_000
        case .hours: return 210
        case .goalDays: return 25
        }
    }
    var targetStep: Double {
        switch self {
        case .days, .goalDays: return 1
        case .volume: return 10_000
        case .sets: return 25
        case .steps: return 25_000
        case .km: return 10
        case .minutes: return 60
        case .meters: return 1_000
        case .ascent: return 250
        case .hours: return 10
        }
    }

    func format(_ v: Double) -> String {
        let f = NumberFormatter()
        f.numberStyle = .decimal
        f.locale = BW.locale
        f.maximumFractionDigits = (self == .km || self == .hours) && v < 100 ? 1 : 0
        return f.string(from: NSNumber(value: v)) ?? String(Int(v))
    }
    func withUnit(_ v: Double) -> String { "\(format(v)) \(unit)" }
}

/// 2B finish line · 4B team vs team · 12B relay chain.
enum ChallengeKind: String, Codable, CaseIterable, Identifiable {
    case race, teams, relay
    var id: String { rawValue }
    var title: String {
        switch self {
        case .race: return NCopy.t("Finish line", "Finiş xətti")
        case .teams: return NCopy.t("Team vs team", "Komanda komandaya qarşı")
        case .relay: return NCopy.t("Relay chain", "Estafet zənciri")
        }
    }
    var line: String {
        switch self {
        case .race: return NCopy.t("First to reach it wins", "İlk çatan qalib")
        case .teams: return NCopy.t("The team total counts", "Komandanın cəmi sayılır")
        case .relay: return NCopy.t("Someone moves every day", "Hər gün kimsə hərəkət etsin")
        }
    }
    var icon: String {
        switch self {
        case .race: return "flag.checkered"
        case .teams: return "person.2.fill"
        case .relay: return "link"
        }
    }
}

// MARK: Rows (snake_case on the server)

struct ChallengeRow: Codable, Identifiable, Hashable {
    var id: UUID
    var createdBy: UUID
    var sport: String
    var metric: String
    var kind: String
    var target: Double
    var startsOn: String
    var endsOn: String
    var createdAt: Date? = nil

    enum CodingKeys: String, CodingKey { case id, createdBy, sport, metric, kind, target, startsOn, endsOn, createdAt }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(id, forKey: .id)
        try c.encode(createdBy, forKey: .createdBy)
        try c.encode(sport, forKey: .sport)
        try c.encode(metric, forKey: .metric)
        try c.encode(kind, forKey: .kind)
        try c.encode(target, forKey: .target)
        try c.encode(startsOn, forKey: .startsOn)
        try c.encode(endsOn, forKey: .endsOn)
    }

    var sportValue: ChallengeSport { ChallengeSport(rawValue: sport) ?? .all }
    var metricValue: ChallengeMetric { ChallengeMetric(rawValue: metric) ?? .minutes }
    var kindValue: ChallengeKind { ChallengeKind(rawValue: kind) ?? .race }
}

struct ChallengeMemberRow: Codable, Hashable {
    var challengeId: UUID
    var userId: UUID
    var displayName: String
    var inviteCode: String?
    var team: Int
    var shareNumbers: Bool
    var shareDetails: Bool
    var shareMuscles: Bool
    var muscles: [ChallengeMuscle]?
    var musclesAt: Date?
    var leftAt: Date?

    enum CodingKeys: String, CodingKey {
        case challengeId, userId, displayName, inviteCode, team, shareNumbers, shareDetails, shareMuscles, muscles, musclesAt, leftAt
    }

    /// muscles and left_at are always written, so switching sharing off clears the map on the server.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(challengeId, forKey: .challengeId)
        try c.encode(userId, forKey: .userId)
        try c.encode(displayName, forKey: .displayName)
        try c.encodeIfPresent(inviteCode, forKey: .inviteCode)
        try c.encode(team, forKey: .team)
        try c.encode(shareNumbers, forKey: .shareNumbers)
        try c.encode(shareDetails, forKey: .shareDetails)
        try c.encode(shareMuscles, forKey: .shareMuscles)
        if shareMuscles, let muscles { try c.encode(muscles, forKey: .muscles) } else { try c.encodeNil(forKey: .muscles) }
        if shareMuscles, let musclesAt { try c.encode(musclesAt, forKey: .musclesAt) } else { try c.encodeNil(forKey: .musclesAt) }
        if let leftAt { try c.encode(leftAt, forKey: .leftAt) } else { try c.encodeNil(forKey: .leftAt) }
    }
}

/// One muscle group of the shared map (7A). A list, not a dictionary, so the server's
/// snake_case key conversion never touches the group names ("Chest" stays "Chest").
struct ChallengeMuscle: Codable, Hashable {
    var group: String
    var level: Double

    static func list(_ d: [String: Double]) -> [ChallengeMuscle] {
        d.sorted { $0.key < $1.key }.prefix(40).map { ChallengeMuscle(group: $0.key, level: $0.value) }
    }
    static func dict(_ l: [ChallengeMuscle]?) -> [String: Double] {
        Dictionary((l ?? []).map { ($0.group, min(1, max(0, $0.level))) }, uniquingKeysWith: { a, _ in a })
    }
}

struct ChallengeInviteRow: Codable {
    var code: String
    var challengeId: UUID
    var createdBy: UUID
}

struct ChallengeDailyRow: Codable, Hashable {
    var challengeId: UUID
    var userId: UUID
    var day: String
    var active: Bool
    var value: Double
    var steps: Int?
    var distanceKm: Double?
    var minutes: Int?
    var volumeKg: Double?
    var sets: Int?

    enum CodingKeys: String, CodingKey { case challengeId, userId, day, active, value, steps, distanceKm, minutes, volumeKg, sets }

    /// Explicit nulls, so switching a number off also clears what was sent before.
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(challengeId, forKey: .challengeId)
        try c.encode(userId, forKey: .userId)
        try c.encode(day, forKey: .day)
        try c.encode(active, forKey: .active)
        try c.encode(value, forKey: .value)
        if let steps { try c.encode(steps, forKey: .steps) } else { try c.encodeNil(forKey: .steps) }
        if let distanceKm { try c.encode(distanceKm, forKey: .distanceKm) } else { try c.encodeNil(forKey: .distanceKm) }
        if let minutes { try c.encode(minutes, forKey: .minutes) } else { try c.encodeNil(forKey: .minutes) }
        if let volumeKg { try c.encode(volumeKg, forKey: .volumeKg) } else { try c.encodeNil(forKey: .volumeKg) }
        if let sets { try c.encode(sets, forKey: .sets) } else { try c.encodeNil(forKey: .sets) }
    }
}

struct ChallengeClapRow: Codable, Hashable {
    var challengeId: UUID
    var fromUser: UUID
    var toUser: UUID
    var day: String
}

struct ChallengeBatonRow: Codable, Hashable {
    var challengeId: UUID
    var day: String
    var userId: UUID
}

// MARK: What the screens use

struct ChallengePerson: Identifiable, Hashable {
    let id: UUID
    let name: String
    let isMe: Bool
    let colorHex: String
    let team: Int
    let sharesNumbers: Bool
    let sharesDetails: Bool
    let sharesMuscles: Bool
    let muscles: [String: Double]
    var days: [String: ChallengeDailyRow]

    func value(over keys: [String]) -> Double { keys.reduce(0) { $0 + (days[$1]?.value ?? 0) } }
    func activeDays(over keys: [String]) -> Int { keys.filter { days[$0]?.active == true }.count }
    var color: Color { Color(crewHex: colorHex) }
    var initial: String { String(name.prefix(1)).uppercased() }

    /// Days in a row with activity, counted back from today (today counts once it has activity).
    func streak(endingAt keys: [String]) -> Int {
        var n = 0
        for (i, k) in keys.reversed().enumerated() {
            if days[k]?.active == true { n += 1 }
            else if i == 0 { continue }   // today not done yet: the streak still stands
            else { break }
        }
        return n
    }

    /// Sums of the extra numbers, nil when this person doesn't share them (8A).
    func extra(_ path: KeyPath<ChallengeDailyRow, Int?>, over keys: [String]) -> Int? {
        guard sharesNumbers || isMe else { return nil }
        let v = keys.compactMap { days[$0]?[keyPath: path] }
        return v.isEmpty ? nil : v.reduce(0, +)
    }
    func distance(over keys: [String]) -> Double? {
        guard sharesNumbers || isMe else { return nil }
        let v = keys.compactMap { days[$0]?.distanceKm }
        return v.isEmpty ? nil : v.reduce(0, +)
    }
}

struct Challenge: Identifiable, Hashable {
    var row: ChallengeRow
    var people: [ChallengePerson]
    var claps: [ChallengeClapRow]
    var batons: [ChallengeBatonRow]
    var id: UUID { row.id }

    var sport: ChallengeSport { row.sportValue }
    var metric: ChallengeMetric { row.metricValue }
    var kind: ChallengeKind { row.kindValue }
    var me: ChallengePerson? { people.first(where: \.isMe) }

    /// Day keys from the start to today (never past the last day).
    var dayKeys: [String] {
        guard let s = CrewDay.date(row.startsOn) else { return CrewDay.lastDays(30) }
        let last = (CrewDay.date(row.endsOn) ?? .now).addingTimeInterval(-1)
        return CrewDay.range(from: s, to: min(.now, last))
    }

    var daysLeft: Int {
        guard let end = CrewDay.date(row.endsOn) else { return 0 }
        let cal = Calendar.current
        return max(0, cal.dateComponents([.day], from: cal.startOfDay(for: .now), to: end).day ?? 0)
    }

    /// 3A: ranked by the raw number. Ties go to the one who has more active days.
    var ranked: [ChallengePerson] {
        let keys = dayKeys
        return people.sorted {
            let a = $0.value(over: keys), b = $1.value(over: keys)
            if a != b { return a > b }
            return $0.activeDays(over: keys) > $1.activeDays(over: keys)
        }
    }

    func rank(of p: ChallengePerson) -> Int { (ranked.firstIndex(where: { $0.id == p.id }) ?? 0) + 1 }

    /// 4B: team totals (team 0 and team 1).
    func teamTotal(_ t: Int) -> Double {
        let keys = dayKeys
        return people.filter { $0.team == t }.reduce(0) { $0 + $1.value(over: keys) }
    }

    /// 2B: the first person (or team) past the finish line, and when.
    var finished: Bool {
        switch kind {
        case .race: return (ranked.first?.value(over: dayKeys) ?? 0) >= row.target
        case .teams: return max(teamTotal(0), teamTotal(1)) >= row.target
        case .relay: return relayLength >= Int(row.target)
        }
    }
    var isOver: Bool { daysLeft == 0 || finished }

    /// 12B: days in a row on which at least one person moved, counted back from today.
    var relayLength: Int {
        var n = 0
        for (i, k) in dayKeys.reversed().enumerated() {
            if people.contains(where: { $0.days[k]?.active == true }) { n += 1 }
            else if i == 0 { continue }   // today is still open
            else { break }
        }
        return n
    }

    /// Who carried a day: the baton holder if they moved, else the first person who moved.
    func carrier(of day: String) -> ChallengePerson? {
        if let b = batons.first(where: { $0.day == day }), let p = people.first(where: { $0.id == b.userId }),
           p.days[day]?.active == true { return p }
        return people.first(where: { $0.days[day]?.active == true })
    }
    func batonHolder(of day: String) -> ChallengePerson? {
        guard let b = batons.first(where: { $0.day == day }) else { return nil }
        return people.first(where: { $0.id == b.userId })
    }
}
