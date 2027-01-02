import Foundation
// Jan 2 2027 (Emin: Flare showed on a friend's phone; Paya must work for everybody, not only his case).
// Checks the one rule that decides whether condition features (flare, joint pain, stiffness, pre-flare alerts,
// condition wording) show: ConditionGate, plus the flare switch in How Paya knows you (AdaptiveStore.flareAllowed).
// Run: SWIFT_BIN=/path/to/swift/usr/bin tools/persona_logic_test/run.sh
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  : \(name)" : "FAIL: \(name)"); if !ok { fails += 1 } }

func fresh() -> UserDefaults {
    let d = UserDefaults(suiteName: "persona_\(UUID().uuidString)")!
    ConditionGate.defaults = d
    AdaptiveStore.defaults = d
    return d
}

// 1. A brand new person (the friend's phone): nothing on.
_ = fresh()
check("new person: condition features off", !ConditionGate.isOnNow)
check("new person before setup: flare hidden", !AdaptiveStore.flareAllowed(isFlareDay: false))
check("new person who logs a flare day themselves sees it", AdaptiveStore.flareAllowed(isFlareDay: true))

// 2. Setup finished, no condition, tracking off.
_ = fresh()
var p = AdaptiveProfile(); p.setupDone = true; p.trackFlare = false
AdaptiveStore.saveReal(p)
ConditionGate.rememberProfile(ConditionGate.profileHasCondition(false, conditions: []))
check("no condition after setup: off", !ConditionGate.isOnNow && !AdaptiveStore.flareAllowed(isFlareDay: false))

// 3. Emin's case: rheumatoid arthritis in the health profile. Everything stays on for him.
_ = fresh()
ConditionGate.rememberProfile(ConditionGate.profileHasCondition(true, conditions: []))
check("condition in profile: on", ConditionGate.isOnNow)
check("condition in profile, before the new setup: flare shown", AdaptiveStore.flareAllowed(isFlareDay: false))
var e = AdaptiveProfile(); e.setupDone = true; e.trackFlare = false
AdaptiveStore.saveReal(e)
check("condition in profile wins over tracking off", AdaptiveStore.flareAllowed(isFlareDay: false))

// 4. A condition picked in the health journey (not the inflammatory switch).
check("journey condition counts", ConditionGate.profileHasCondition(false, conditions: ["lupus"]))
check("empty journey entries do not count", !ConditionGate.profileHasCondition(false, conditions: ["", ""]))

// 5. No condition in the profile, but "Track pain or a condition" turned on.
_ = fresh()
var t = AdaptiveProfile(); t.setupDone = true; t.trackFlare = true
AdaptiveStore.saveReal(t)
check("tracking on opens the features", ConditionGate.isOnNow && AdaptiveStore.flareAllowed(isFlareDay: false))
t.trackFlare = false; AdaptiveStore.saveReal(t)
check("tracking off again closes them", !ConditionGate.isOnNow)

// 6. Upgrade: a saved setup from an older build with tracking on is honoured on first read.
let d6 = fresh()
var old = AdaptiveProfile(); old.setupDone = true; old.trackFlare = true
d6.set(try! JSONEncoder().encode(old), forKey: AdaptiveStore.profileKey)
check("before reading the old setup: off", !ConditionGate.isOnNow)
_ = AdaptiveStore.loadReal()
check("older build's tracking switch carried over", ConditionGate.isOnNow)

// 7. Live profile value beats the stored one (the app state passes it in).
_ = fresh()
ConditionGate.rememberProfile(true)
check("live profile false, nothing else: off", !ConditionGate.isOn(profileHasCondition: false))
check("live profile true: on", ConditionGate.isOn(profileHasCondition: true))

// Emin's pick 12A (Jan 2): hide what doesn't work yet.
check("invite reward hidden while paid Pro is off", !PublicFeatureGate.showsInviteReward(paidProEnabled: false))
check("invite reward shows once paid Pro is on", PublicFeatureGate.showsInviteReward(paidProEnabled: true))
check("focus row named Workout Focus until app blocking is approved", !PublicFeatureGate.focusRowIsBlocking(familyControlsApproved: false))

print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
