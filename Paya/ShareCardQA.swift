import Foundation

// MARK: - Share-card data check
//
// A card must never print a number a person knows is wrong. Anything outside a believable
// range is dropped (the card then simply does not appear). Nothing is changed in the user's data.

enum ShareCardQA {

    /// Plain-language list of what was dropped, for the debug line in the gallery.
    static func clean(_ input: ShareCardData) -> (data: ShareCardData, dropped: [String]) {
        var d = input
        var dropped: [String] = []
        func drop(_ why: String) { dropped.append(why) }

        if let h = d.sleepHours, h < 0.5 || h > 16 { d.sleepHours = nil; drop("sleep hours \(h)") }
        if let x = d.deepHours, x < 0 || x > 8 { d.deepHours = nil; drop("deep sleep") }
        if let x = d.remHours, x < 0 || x > 8 { d.remHours = nil; drop("REM") }
        if let s = d.sleepHours, let a = d.deepHours, let b = d.remHours, a + b > s + 0.25 {
            d.deepHours = nil; d.remHours = nil; drop("sleep stages longer than sleep")
        }
        if let a = d.awakenings, a < 0 || a > 40 { d.awakenings = nil; drop("wake-ups") }
        if let s = d.stepsToday, s < 0 || s > 80_000 { d.stepsToday = nil; drop("steps today") }
        if let s = d.weekSteps, s < 0 || s > 560_000 { d.weekSteps = nil; drop("week steps") }
        if let r = d.restingHR, r < 30 || r > 130 { d.restingHR = nil; d.restingHRChange = nil; drop("resting HR") }
        if let r = d.readiness, r < 0 || r > 100 { d.readiness = nil; drop("readiness") }
        if let a = d.avgHR, a < 30 || a > 220 { d.avgHR = nil; drop("average HR") }
        if let p = d.peakHR, p < 40 || p > 230 { d.peakHR = nil; drop("peak HR") }
        if d.hrSeries.contains(where: { $0 < 30 || $0 > 230 }) { d.hrSeries = []; drop("HR line") }
        if d.durationSec > 8 * 3600 { d.durationSec = 0; d.hasWorkout = false; drop("session longer than 8 hours") }
        if d.volumeKg < 0 || d.volumeKg > 200_000 { d.volumeKg = 0; drop("volume") }
        d.exerciseLines.removeAll { $0.kg < 0 || $0.kg > 600 || $0.reps > 200 }
        d.prs.removeAll { $0.newKg <= 0 || $0.newKg > 600 || $0.newKg <= $0.oldKg }
        if let p = d.proteinG, p < 0 || p > 600 { d.proteinG = nil; drop("protein") }
        if let c = d.calories, c < 0 || c > 12_000 { d.calories = nil; drop("calories") }
        d.foodsToday.removeAll { $0.kcal < 0 || $0.kcal > 4_000 }
        if let w = d.waterMl, w < 0 || w > 12_000 { d.waterMl = nil; drop("water") }
        if d.weekDays.count != 7 { d.weekDays = Array(repeating: false, count: 7); drop("week days") }
        if d.weekSessions > 14 { d.weekSessions = 14 }
        return (d, dropped)
    }
}
