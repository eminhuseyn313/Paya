import Foundation

// MARK: - Weather at the time of an activity
//
// Open-Meteo (free, no key). Privacy: the request carries only the start
// point rounded to 2 decimals (~1 km) and a UTC date range, no user
// identifier. Results are cached on device per workout so each activity is
// looked up at most once. Apple's own workout metadata (temperature,
// humidity) is used first when present.

enum ActivityWeatherService {

    private static let cachePrefix = "paya_activity_weather_"

    static func cached(workoutId: String) -> ActivityWeather? {
        guard let data = UserDefaults.standard.data(forKey: cachePrefix + workoutId) else { return nil }
        return try? JSONDecoder().decode(ActivityWeather.self, from: data)
    }

    private static func save(_ w: ActivityWeather, workoutId: String) {
        if let data = try? JSONEncoder().encode(w) {
            UserDefaults.standard.set(data, forKey: cachePrefix + workoutId)
        }
    }

    static func clearCache() {
        for key in UserDefaults.standard.dictionaryRepresentation().keys where key.hasPrefix(cachePrefix) {
            UserDefaults.standard.removeObject(forKey: key)
        }
    }

    static func weather(workoutId: String, latitude: Double, longitude: Double,
                        start: Date, end: Date, health: ActivityWeather?) async -> ActivityWeather? {
        if let c = cached(workoutId: workoutId) { return c }

        let lat = (latitude * 100).rounded() / 100
        let lon = (longitude * 100).rounded() / 100

        let day = DateFormatter()
        day.dateFormat = "yyyy-MM-dd"
        day.timeZone = TimeZone(identifier: "UTC")
        let startDay = day.string(from: start.addingTimeInterval(-3600))
        let endDay = day.string(from: end.addingTimeInterval(3600))

        let ageDays = Date().timeIntervalSince(start) / 86400
        // Forecast API serves the last ~3 months and has no archive lag;
        // older activities need the archive endpoint.
        let host = ageDays <= 80 ? "api.open-meteo.com/v1/forecast" : "archive-api.open-meteo.com/v1/archive"
        let fields = "temperature_2m,apparent_temperature,relative_humidity_2m,precipitation,wind_speed_10m,weathercode,is_day"
        let urlString = "https://\(host)?latitude=\(lat)&longitude=\(lon)&start_date=\(startDay)&end_date=\(endDay)&hourly=\(fields)&timezone=GMT"
        guard let url = URL(string: urlString) else { return health }

        do {
            let (data, resp) = try await URLSession.shared.data(from: url)
            guard (resp as? HTTPURLResponse)?.statusCode == 200 else { return health }
            let decoded = try JSONDecoder().decode(Response.self, from: data)
            let h = decoded.hourly

            let fmt = DateFormatter()
            fmt.dateFormat = "yyyy-MM-dd'T'HH:mm"
            fmt.timeZone = TimeZone(identifier: "UTC")
            fmt.locale = Locale(identifier: "en_US_POSIX")

            let lo = start.addingTimeInterval(-1800), hi = end.addingTimeInterval(1800)
            var idx: [Int] = []
            for (i, t) in h.time.enumerated() {
                if let d = fmt.date(from: t), d >= lo, d <= hi { idx.append(i) }
            }
            if idx.isEmpty {
                // Very short activity: nearest hour.
                let mid = start.addingTimeInterval(end.timeIntervalSince(start) / 2)
                if let nearest = h.time.enumerated().min(by: {
                    abs((fmt.date(from: $0.element) ?? .distantPast).timeIntervalSince(mid)) <
                    abs((fmt.date(from: $1.element) ?? .distantPast).timeIntervalSince(mid))
                }) { idx = [nearest.offset] }
            }
            guard !idx.isEmpty else { return health }

            func avg(_ a: [Double?]?) -> Double? {
                guard let a else { return nil }
                let v = idx.compactMap { $0 < a.count ? a[$0] : nil }
                return v.isEmpty ? nil : v.reduce(0, +) / Double(v.count)
            }
            let midIdx = idx[idx.count / 2]
            var w = ActivityWeather(source: "open-meteo")
            w.temperatureC = health?.temperatureC ?? avg(h.temperature_2m)
            w.apparentC = avg(h.apparent_temperature)
            w.humidity = health?.humidity ?? avg(h.relative_humidity_2m)
            w.windKmh = avg(h.wind_speed_10m)
            if let p = h.precipitation {
                let v = idx.compactMap { $0 < p.count ? p[$0] : nil }
                w.precipitationMm = v.isEmpty ? nil : v.reduce(0, +)
            }
            if let codes = h.weathercode, midIdx < codes.count { w.weatherCode = codes[midIdx] }
            if let d = h.is_day, midIdx < d.count, let flag = d[midIdx] { w.isDay = flag == 1 }
            save(w, workoutId: workoutId)
            return w
        } catch {
            return health
        }
    }

    private struct Response: Decodable {
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double?]?
            let apparent_temperature: [Double?]?
            let relative_humidity_2m: [Double?]?
            let precipitation: [Double?]?
            let wind_speed_10m: [Double?]?
            let weathercode: [Int?]?
            let is_day: [Int?]?
        }
        let hourly: Hourly
    }
}
