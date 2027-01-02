import Foundation

/// Jan 2 2027 (Emin: "Paya is for everybody"; expert review: his one-time data fixes ran on other phones).
/// Data fixes written for the owner's own workouts (his 25 Dec workout, his rope pulldown typo, day C's
/// Machine Lateral Raise, flat 12-rep targets) already ran on his phone, where their flags are set, so they
/// never run again there. Everywhere else they must not touch anything: each one only marks itself done.
/// Nothing is removed; a new owner-only fix would need its own check before it changes data.
nonisolated enum OwnerOnlyFixes {
    static let mayRun = false
}
