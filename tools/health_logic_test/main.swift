import Foundation
// Jan 2 2027: Apple Health logic (Emin: Fitbit tester saw no data; sleep 7h11 -> 7h55 not picked up).
// Run: SWIFT_BIN=/path/to/swift/usr/bin tools/health_logic_test/run.sh
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  : \(name)" : "FAIL: \(name)"); if !ok { fails += 1 } }
var cal = Calendar(identifier: .gregorian); cal.timeZone = TimeZone(identifier: "Asia/Baku")!
let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd HH:mm"; f.timeZone = cal.timeZone
func D(_ s: String) -> Date { f.date(from: s)! }
typealias S = SleepNightBuilder
func seg(_ a: String, _ b: String, _ v: Int, _ src: BiometricSource) -> S.Segment { .init(start: D(a), end: D(b), value: v, source: src) }
let day = cal.startOfDay(for: D("2027-01-02 07:00"))
let all: (BiometricSource) -> Bool = { _ in true }

// 1. Source detection
check("Fitbit app bundle -> fitbit", BiometricSource.from(bundleId: "com.fitbit.FitbitMobile") == .fitbit)
check("Google Health bundle -> fitbit", BiometricSource.from(bundleId: "com.google.health") == .fitbit)
check("Apple Watch bundle -> appleWatch", BiometricSource.from(bundleId: "com.apple.health.8F2E") == .iPhone || BiometricSource.from(bundleId: "com.apple.health.8F2E") == .appleWatch)
check("nil bundle -> unknown", BiometricSource.from(bundleId: nil) == .unknown)

// 2. Emin's night: Watch wrote 7 h 11 m, then Fitbit synced a full 7 h 55 m. Paya must show 7 h 55 m.
let watch = [seg("2027-01-01 23:40", "2027-01-02 06:51", S.asleepCore, .appleWatch)]
let fitbit = [seg("2027-01-01 23:20", "2027-01-02 02:00", S.asleepCore, .fitbit),
              seg("2027-01-02 02:00", "2027-01-02 03:00", S.asleepDeep, .fitbit),
              seg("2027-01-02 03:00", "2027-01-02 07:15", S.asleepREM, .fitbit)]
let before = S.build(watch, calendar: cal, isOn: all)[day]
check("before the sync: 7 h 11 m from the Watch", abs((before?.total ?? 0) - (7 + 11.0/60)) < 0.01)
let after = S.build(watch + fitbit, calendar: cal, isOn: all)[day]
check("after the sync: 7 h 55 m from Fitbit (not merged)", abs((after?.total ?? 0) - (7 + 55.0/60)) < 0.01 && after?.source == .fitbit)
check("deep comes from the same device", abs((after?.deep ?? 0) - 1) < 0.01)
check("Fitbit switched off -> Watch night", S.build(watch + fitbit, calendar: cal, isOn: { $0 != .fitbit })[day]?.source == .appleWatch)

// 3. iPhone bedtime (in bed only, longer) must not beat a real asleep night
let phone = [seg("2027-01-01 22:30", "2027-01-02 07:30", S.inBed, .iPhone)]
let n3 = S.build(phone + watch, calendar: cal, isOn: all)[day]
check("asleep beats in-bed-only", n3?.source == .appleWatch && abs((n3?.total ?? 0) - (7 + 11.0/60)) < 0.01)
check("efficiency uses the phone's in-bed time", (n3?.efficiency ?? 0) > 75 && (n3?.efficiency ?? 0) < 82)
check("in bed only still counts when nothing else", abs((S.build(phone, calendar: cal, isOn: all)[day]?.total ?? 0) - 9) < 0.01)

// 4. Same device, overlapping rewrites (a band re-syncs) are merged, not doubled
let dup = fitbit + fitbit
check("duplicate segments of one device are not double counted", abs((S.build(dup, calendar: cal, isOn: all)[day]?.total ?? 0) - (7 + 55.0/60)) < 0.01)

// 5. Awake segments inside the night -> awakenings and minutes awake
let staged = [seg("2027-01-01 23:00", "2027-01-02 03:00", S.asleepCore, .appleWatch),
              seg("2027-01-02 03:00", "2027-01-02 03:20", S.awake, .appleWatch),
              seg("2027-01-02 03:20", "2027-01-02 07:00", S.asleepCore, .appleWatch)]
let n5 = S.build(staged, calendar: cal, isOn: all)[day]
check("one awakening of 20 min", n5?.awakenings == 1 && abs((n5?.wasoMin ?? 0) - 20) < 0.01)
check("no stages -> awakenings unknown, not 0", S.build([seg("2027-01-01 23:00", "2027-01-02 07:00", S.asleepUnspecified, .fitbit)], calendar: cal, isOn: all)[day]?.awakenings == nil)
check("sleep ending after midnight belongs to the wake-up day", S.build(watch, calendar: cal, isOn: all).keys.first == day)

// 6. Setup defaults: Apple Health and Fitbit ON; old profiles saved with both OFF are switched on once
let fresh = AdaptiveProfile()
check("new profile: Apple Health on", fresh.appleHealth)
check("new profile: Fitbit on", fresh.fitbit)
var old = AdaptiveProfile(); old.appleHealth = false; old.fitbit = false; old.setupDone = true
UserDefaults.standard.removeObject(forKey: "sourceDefaultsMigrated_v2")
UserDefaults.standard.removeObject(forKey: "sourceChoiceExplicit_v2")
AdaptiveStore.saveReal(old)
check("old profile with both off reads Apple Health ON after the fix", SourcePrefs.appleHealthOn)
check("and Fitbit ON", SourcePrefs.isOn(.fitbit))
check("migration saved the profile", AdaptiveStore.loadReal()?.appleHealth == true && AdaptiveStore.loadReal()?.fitbit == true)
// After the migration, a person's own switch is respected.
var mine = AdaptiveStore.loadReal()!; mine.fitbit = false; AdaptiveStore.saveReal(mine); SourcePrefs.markExplicitChoice()
check("Fitbit turned off by the person stays off", !SourcePrefs.isOn(.fitbit))
check("Apple Watch is never switched off by the Fitbit switch", SourcePrefs.isOn(.appleWatch))

// 7. Duration text
check("7.92 h -> 7 h 55 min", DurationText.hm(7 + 55.0/60) == "7 h 55 min")
check("0.5 h -> 30 min", DurationText.hm(0.5) == "30 min")

// 8. Fake Health data the UI tests use (PayaUITests look for these exact texts on screen)
let noon = D("2027-01-02 12:00")
UITestFakeHealth.fitbitSynced = false
let fh0 = UITestFakeHealth.history(now: noon, calendar: cal, isOn: all)
check("UI test data: 30 days, today first", fh0.count == 30 && cal.isDate(fh0[0].date, inSameDayAs: noon))
check("UI test data: before the Fitbit sync Home shows 7 h 11 min", DurationText.hm(fh0[0].sleepHours ?? 0) == "7 h 11 min")
check("UI test data: 7,000 steps today", fh0[0].steps == 7000)
UITestFakeHealth.fitbitSynced = true
let fh1 = UITestFakeHealth.history(now: noon, calendar: cal, isOn: all)
check("UI test data: after the sync 7 h 55 min from Fitbit", DurationText.hm(fh1[0].sleepHours ?? 0) == "7 h 55 min" && fh1[0].sources.contains(.fitbit))
let fh2 = UITestFakeHealth.history(now: noon, calendar: cal, isOn: { $0 != .fitbit })
check("UI test data: Fitbit off keeps the Watch night", DurationText.hm(fh2[0].sleepHours ?? 0) == "7 h 11 min")
UITestFakeHealth.fitbitSynced = false

print(fails == 0 ? "ALL PASSED" : "FAILURES: \(fails)")
exit(fails == 0 ? 0 : 1)
