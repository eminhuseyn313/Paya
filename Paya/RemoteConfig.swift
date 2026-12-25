import Foundation

/// Lets Paya change card on/off, tips, lesson text and copy WITHOUT an app update.
/// It is one public JSON file (docs/adaptive-config.json on the Paya site). The app only
/// downloads it (plain GET, no account, no ID, no health data) and caches it. If the
/// download fails the last good copy, or the built-in defaults, are used.
@MainActor
enum RemoteConfig {
    static let url = URL(string: "https://eminhuseyn313.github.io/Paya/adaptive-config.json")!
    private static let cacheKey = "adaptive_remote_config_v1"
    private static let fetchedKey = "adaptive_remote_config_fetched_v1"
    private static let dismissedKey = "adaptive_tips_dismissed_v1"
    private static let attemptKey = "adaptive_remote_config_attempt_v1"

    static var current: RemoteConfigData {
        get {
            guard let d = UserDefaults.standard.data(forKey: cacheKey) else { return RemoteConfigData() }
            return (try? decoder.decode(RemoteConfigData.self, from: d)) ?? RemoteConfigData()
        }
    }
    private static var decoder: JSONDecoder { let d = JSONDecoder(); d.dateDecodingStrategy = .iso8601; return d }

    /// At most one download every 12 hours.
    static func refreshIfStale() async {
        if let last = UserDefaults.standard.object(forKey: fetchedKey) as? Date, Date().timeIntervalSince(last) < 12 * 3600 { return }
        // A failed download (e.g. the TLS error in the Dec 25 log) retried on every Home visit: at most once an hour now.
        if let tried = UserDefaults.standard.object(forKey: attemptKey) as? Date, Date().timeIntervalSince(tried) < 3600 { return }
        UserDefaults.standard.set(Date(), forKey: attemptKey)
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 8)
        req.httpMethod = "GET"
        guard let (data, resp) = try? await URLSession.shared.data(for: req),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let cfg = try? decoder.decode(RemoteConfigData.self, from: data),
              cfg.version >= current.version else { return }
        UserDefaults.standard.set(data, forKey: cacheKey)
        UserDefaults.standard.set(Date(), forKey: fetchedKey)
    }

    static var language: String { SFormat.appLanguageCode }   // Dec 25: "system" read as the real language

    static func localized(_ map: [String: String]) -> String? { map[language] ?? map["en"] }

    /// Remote copy for an English source string, or nil to use the built-in text.
    static func override(_ key: String) -> String? { current.copy?[key].flatMap { localized($0) } }

    static var dismissedTips: Set<String> {
        Set(UserDefaults.standard.stringArray(forKey: dismissedKey) ?? [])
    }
    static func dismissTip(_ id: String) {
        UserDefaults.standard.set(Array(dismissedTips.union([id])), forKey: dismissedKey)
    }
}
