import Foundation

// Moved out of TodayVerdictCard.swift (Jan 2 2027) so the Linux logic tests can compile it.
enum DurationText {
    static func hm(_ hours: Double) -> String {
        let total = Int((abs(hours) * 60).rounded())
        let h = total / 60, m = total % 60
        if h == 0 { return Tr.f("%lld min", m) }
        if m == 0 { return Tr.f("%lld h", h) }
        return Tr.f("%1$lld h %2$lld min", h, m)
    }
    static func minutes(_ mins: Double) -> String { hm(mins / 60) }
}

