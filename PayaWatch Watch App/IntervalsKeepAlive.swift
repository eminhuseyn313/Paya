import Foundation
import Observation

// MARK: - Intervals keep-alive flag
//
// While the Intervals timer is recording as a HIIT workout, the root view must
// NOT swap the pages for the full workout screen (that would destroy the
// Intervals timer). ContentView reads `isRunning` for that one decision.

@MainActor
@Observable
final class IntervalsKeepAlive {
    static let shared = IntervalsKeepAlive()
    var isRunning = false
    private init() {}
}
