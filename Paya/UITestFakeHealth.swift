import Foundation

// Made-up Apple Health data for the UI tests (Jan 2 2027). Pure Foundation, so the Linux logic test
// (tools/health_logic_test) checks the same numbers the UI tests look for on screen.
// Last night: an Apple Watch night of 7 h 11 min. After the fake Fitbit sync: a fuller 7 h 55 min night,
// the case Emin hit on Jan 2 (Health showed 7 h 55, Paya kept 7 h 11).
enum UITestFakeHealth {
    nonisolated(unsafe) static var fitbitSynced = false

    static func segments(now: Date = Date(), calendar: Calendar = .current) -> [SleepNightBuilder.Segment] {
        let today = calendar.startOfDay(for: now)
        func t(_ h: Double) -> Date { today.addingTimeInterval(h * 3600) }
        var s = [SleepNightBuilder.Segment(start: t(-20.0 / 60), end: t(6 + 51.0 / 60), value: SleepNightBuilder.asleepCore, source: .appleWatch)]
        if fitbitSynced {
            s += [SleepNightBuilder.Segment(start: t(-40.0 / 60), end: t(2), value: SleepNightBuilder.asleepCore, source: .fitbit),
                  SleepNightBuilder.Segment(start: t(2), end: t(3), value: SleepNightBuilder.asleepDeep, source: .fitbit),
                  SleepNightBuilder.Segment(start: t(3), end: t(7.25), value: SleepNightBuilder.asleepREM, source: .fitbit)]
        }
        return s
    }

    /// A month of plausible days, today first, so every Health card has something to show.
    static func history(now: Date = Date(), calendar: Calendar = .current, isOn: (BiometricSource) -> Bool) -> [DailySummary] {
        let nights = SleepNightBuilder.build(segments(now: now, calendar: calendar), calendar: calendar, isOn: isOn)
        var out: [DailySummary] = []
        for back in 0..<30 {
            guard let day = calendar.date(byAdding: .day, value: -back, to: calendar.startOfDay(for: now)) else { continue }
            var d = DailySummary(date: day)
            if back == 0 {
                if let n = nights[day] {
                    d.sleepHours = n.total; d.sleepDeep = n.deep; d.sleepREM = n.rem
                    d.sources.insert(n.source)
                }
            } else {
                d.sleepHours = 7 + Double(back % 3) * 0.25
                d.sources.insert(.appleWatch)
            }
            d.restingHR = 58 + Double(back % 4)
            d.hrv = 48 + Double(back % 5)
            d.steps = 7000 + (back % 6) * 500
            d.activeEnergy = 420
            d.weight = 83
            if isOn(.fitbit) && back < 7 { d.sources.insert(.fitbit) }
            out.append(d)
        }
        return out
    }
}
