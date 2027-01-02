import Foundation

/// Jan 2 2027 (expert review): reminders said "Workout at 18:30" to people whose phone uses 12-hour time.
/// A time of day in the phone's own format ("6:30 PM" or "18:30").
nonisolated enum ClockText {
    static func hm(minutes: Int, locale: Locale = .autoupdatingCurrent) -> String {
        let m = ((minutes % 1440) + 1440) % 1440
        var comps = DateComponents()
        comps.hour = m / 60
        comps.minute = m % 60
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "UTC") ?? .current
        guard let date = cal.date(from: comps) else { return String(format: "%02d:%02d", m / 60, m % 60) }   // preflight-ok: fallback only
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = cal.timeZone
        f.dateStyle = .none
        f.timeStyle = .short
        return f.string(from: date)
    }
}
