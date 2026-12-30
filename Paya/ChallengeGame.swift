import SwiftUI
import UserNotifications

// MARK: - Backlog GG 9A badges and 10A overtake alert (Emin's picks, Dec 26)

// MARK: 9A · Badges

struct ChallengeBadgeDef: Identifiable {
    let id: String
    let sport: ChallengeSport
    let title: String
    /// How to earn it, one short line (shown when tapped).
    let how: String
}

@MainActor @Observable
final class ChallengeBadges {
    static let shared = ChallengeBadges()
    private static let key = "gg_badges_v1"

    /// Badge id → day it was earned. Kept on this phone; it stays after a challenge ends.
    private(set) var earned: [String: String] = (UserDefaults.standard.dictionary(forKey: ChallengeBadges.key) as? [String: String]) ?? [:]
    /// Badges earned since the grid was last opened (a dot on the button).
    private(set) var fresh: Set<String> = Set(UserDefaults.standard.stringArray(forKey: ChallengeBadges.key + "_fresh") ?? [])

    static var all: [ChallengeBadgeDef] {
        [
            ChallengeBadgeDef(id: "first", sport: .all, title: NCopy.t("First challenge", "İlk yarış"),
                              how: NCopy.t("Join or start a challenge", "Bir yarışa qoşul və ya başlat")),
            ChallengeBadgeDef(id: "km10", sport: .walk, title: NCopy.t("First 10 km", "İlk 10 km"),
                              how: NCopy.t("10 km in one challenge", "Bir yarışda 10 km")),
            ChallengeBadgeDef(id: "streak7", sport: .all, title: NCopy.t("7-day streak", "7 günlük seriya"),
                              how: NCopy.t("7 active days in a row", "Ardıcıl 7 aktiv gün")),
            ChallengeBadgeDef(id: "swim1k", sport: .swim, title: NCopy.t("1 km swim", "1 km üzmə"),
                              how: NCopy.t("1,000 m in a swim challenge", "Üzgüçülük yarışında 1000 m")),
            ChallengeBadgeDef(id: "finish", sport: .run, title: NCopy.t("Finish line", "Finiş xətti"),
                              how: NCopy.t("Reach a finish line", "Finiş xəttinə çat")),
            ChallengeBadgeDef(id: "podium", sport: .ball, title: NCopy.t("Podium", "Podium"),
                              how: NCopy.t("Top 3 when a challenge of 3+ ends", "3+ nəfərlik yarış bitəndə ilk 3-də ol")),
            ChallengeBadgeDef(id: "comeback", sport: .hiit, title: NCopy.t("Comeback", "Geri dönüş"),
                              how: NCopy.t("Move again after 3 quiet days", "3 hərəkətsiz gündən sonra yenidən hərəkət et")),
            ChallengeBadgeDef(id: "sleep8", sport: .sleep, title: NCopy.t("8 h · 5 nights", "8 saat · 5 gecə"),
                              how: NCopy.t("5 nights of 8 hours in a sleep challenge", "Yuxu yarışında 5 gecə 8 saat")),
            ChallengeBadgeDef(id: "water7", sport: .water, title: NCopy.t("Water master", "Su ustası"),
                              how: NCopy.t("Water goal 7 days in a row", "7 gün ardıcıl su hədəfi")),
            ChallengeBadgeDef(id: "team", sport: .ball, title: NCopy.t("Team player", "Komanda oyunçusu"),
                              how: NCopy.t("Your team wins", "Komandan qalib gəlsin")),
            ChallengeBadgeDef(id: "relay7", sport: .all, title: NCopy.t("Relay 7", "Estafet 7"),
                              how: NCopy.t("A 7-day chain you carried at least once", "Ən az bir günü sən daşıdığın 7 günlük zəncir")),
            ChallengeBadgeDef(id: "summit", sport: .hike, title: NCopy.t("Summit", "Zirvə"),
                              how: NCopy.t("500 m of climb in a hike challenge", "Yürüş yarışında 500 m qalxma")),
        ]
    }

    func isEarned(_ id: String) -> Bool { earned[id] != nil }
    var count: Int { Self.all.filter { isEarned($0.id) }.count }

    func markSeen() {
        fresh = []
        UserDefaults.standard.set([String](), forKey: Self.key + "_fresh")
    }

    /// Checks every badge against my own numbers in my challenges. Badges are never taken back.
    func update(_ list: [Challenge]) {
        var now: Set<String> = []
        if !list.isEmpty { now.insert("first") }
        for c in list {
            guard let me = c.me else { continue }
            let keys = c.dayKeys
            let total = me.value(over: keys)
            if c.metric == .km && total >= 10 { now.insert("km10") }
            if c.sport == .swim && c.metric == .meters && total >= 1_000 { now.insert("swim1k") }
            if c.sport == .hike && c.metric == .ascent && total >= 500 { now.insert("summit") }
            if Self.longestRun(me, keys) >= 7 {
                now.insert("streak7")
                if c.sport == .water { now.insert("water7") }
            }
            if c.sport == .sleep && keys.filter({ (me.days[$0]?.value ?? 0) >= 8 }).count >= 5 { now.insert("sleep8") }
            if c.kind == .race && total >= c.row.target { now.insert("finish") }
            if c.kind == .teams && c.isOver {
                let mine = c.teamTotal(me.team), other = c.teamTotal(me.team == 0 ? 1 : 0)
                if mine > other { now.insert("team") }
                if mine >= c.row.target { now.insert("finish") }
            }
            if c.isOver && c.people.count >= 3 && c.kind != .relay && c.rank(of: me) <= 3 { now.insert("podium") }
            if c.kind == .relay && c.relayLength >= 7 && keys.suffix(c.relayLength).contains(where: { c.carrier(of: $0)?.isMe == true }) {
                now.insert("relay7")
            }
            if Self.hasComeback(me, keys) { now.insert("comeback") }
        }
        let new = now.subtracting(earned.keys)
        guard !new.isEmpty else { return }
        let today = CrewDay.key(.now)
        for id in new { earned[id] = today }
        fresh.formUnion(new)
        UserDefaults.standard.set(earned, forKey: Self.key)
        UserDefaults.standard.set(Array(fresh), forKey: Self.key + "_fresh")
    }

    private static func longestRun(_ p: ChallengePerson, _ keys: [String]) -> Int {
        var best = 0, cur = 0
        for k in keys {
            if p.days[k]?.active == true { cur += 1; best = max(best, cur) } else { cur = 0 }
        }
        return best
    }

    /// Active, then 3+ quiet days, then active again.
    private static func hasComeback(_ p: ChallengePerson, _ keys: [String]) -> Bool {
        var seenActive = false, gap = 0
        for k in keys {
            if p.days[k]?.active == true {
                if seenActive && gap >= 3 { return true }
                seenActive = true
                gap = 0
            } else if seenActive {
                gap += 1
            }
        }
        return false
    }
}

// MARK: 10A · Overtake alert

/// "Nigar səni ötdü · 1,2 km fərq". Checked every time Paya loads the challenges (opening the app,
/// Home, the background refresh). At most 1 a day, through the shared notification gate (NC),
/// so it waits while you sleep, train or drive.
@MainActor
enum ChallengeAlerts {
    nonisolated static let categoryId = "gg_overtake"
    nonisolated static let clapAction = "gg_overtake_clap"
    nonisolated static let startAction = "gg_overtake_start"
    private static let ranksKey = "gg_last_ranks_v1"   // challenge id → [user id: value]
    private static let dayKey = "gg_overtake_day"

    static var category: UNNotificationCategory {
        UNNotificationCategory(identifier: categoryId,
                               actions: [UNNotificationAction(identifier: clapAction, title: NCopy.t("Clap", "Alqışla"), options: []),
                                         UNNotificationAction(identifier: startAction, title: NCopy.t("Start", "Başla"), options: [.foreground])],
                               intentIdentifiers: [], options: [])
    }

    static func check(_ list: [Challenge]) async {
        var store = (UserDefaults.standard.dictionary(forKey: ranksKey) as? [String: [String: Double]]) ?? [:]
        var alert: (Challenge, ChallengePerson, Double)? = nil
        for c in list where c.kind != .relay && !c.isOver {
            guard let me = c.me else { continue }
            let keys = c.dayKeys
            let mine = me.value(over: keys)
            let before = store[c.id.uuidString] ?? [:]
            var now: [String: Double] = [:]
            for p in c.people { now[p.id.uuidString] = p.value(over: keys) }
            store[c.id.uuidString] = now
            guard let myBefore = before[me.id.uuidString] else { continue }   // first look: nothing to compare
            for p in c.people where !p.isMe {
                guard let theirBefore = before[p.id.uuidString] else { continue }
                let theirs = now[p.id.uuidString] ?? 0
                // They were behind me (or level), now they are ahead.
                if theirBefore <= myBefore && theirs > mine {
                    let gap = theirs - mine
                    if alert == nil || gap < (alert?.2 ?? .infinity) { alert = (c, p, gap) }
                }
            }
        }
        // Finished or left challenges stop being remembered.
        let ids = Set(list.map { $0.id.uuidString })
        store = store.filter { ids.contains($0.key) }
        UserDefaults.standard.set(store, forKey: ranksKey)

        guard let found = alert else { return }
        let (c, p, gap) = found
        let today = CrewDay.key(.now)
        guard UserDefaults.standard.string(forKey: dayKey) != today else { return }
        UserDefaults.standard.set(today, forKey: dayKey)
        let content = UNMutableNotificationContent()
        content.title = c.sport.title
        content.body = NCopy.f("%@ passed you · %@ behind", "%@ səni ötdü · %@ fərq", p.name, c.metric.withUnit(gap))
        content.sound = .default
        content.categoryIdentifier = categoryId
        content.userInfo = ["gg_challenge": c.id.uuidString, "gg_user": p.id.uuidString, "destination": "home"]
        await NotifyGate.deliver(content, id: "gg_overtake_\(today)", kind: .challenge)
    }

    /// The two buttons. Returns true when it handled the response.
    nonisolated static func handle(_ response: UNNotificationResponse, done: @escaping () -> Void) -> Bool {
        let action = response.actionIdentifier
        guard action == clapAction || action == startAction else { return false }
        let info = response.notification.request.content.userInfo
        let c = (info["gg_challenge"] as? String).flatMap(UUID.init(uuidString:))
        let u = (info["gg_user"] as? String).flatMap(UUID.init(uuidString:))
        Task { @MainActor in
            if action == clapAction, let c, let u {
                await ChallengeService.shared.clap(challengeId: c, toUser: u)
            } else if action == startAction {
                UserDefaults.standard.set(1, forKey: PayaIntentNavigation.requestedTabKey)   // Train tab
                NotificationCenter.default.post(name: PayaNotificationDelegate.didNavigateNotification, object: nil)
            }
            done()
        }
        return true
    }
}
