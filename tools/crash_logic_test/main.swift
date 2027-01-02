import Foundation
// Jan 2 2027: build 1016 crashed 3 times (4:04, 4:12, 4:15 PM) in SpeechDictationService.start -> installTap,
// right after a set was logged ("AirPods asks reps"). The formats below are the cases that throw inside
// installTap; the app now refuses them before tapping. Run: SWIFT_BIN=... tools/crash_logic_test/run.sh
var fails = 0
func check(_ name: String, _ ok: Bool) { print(ok ? "ok  : \(name)" : "FAIL: \(name)"); if !ok { fails += 1 } }
typealias F = AudioTapFormat

check("iPhone mic 48 kHz mono is fine", F.isValid(sampleRate: 48_000, channels: 1))
check("AirPods mic 16 kHz mono is fine", F.isValid(sampleRate: 16_000, channels: 1))
check("empty format (no mic yet) refused", !F.isValid(sampleRate: 0, channels: 0))
check("0 Hz with a channel refused", !F.isValid(sampleRate: 0, channels: 1))
check("no channels refused", !F.isValid(sampleRate: 48_000, channels: 0))
check("NaN refused", !F.isValid(sampleRate: .nan, channels: 1))
// The crash case: engine made while the iPhone mic was active (48 kHz), AirPods then took the route (16 kHz).
check("stale 48 kHz tap on 16 kHz AirPods refused", !F.matchesHardware(tapSampleRate: 48_000, hardwareSampleRate: 16_000))
check("fresh format matching the mic accepted", F.matchesHardware(tapSampleRate: 16_000, hardwareSampleRate: 16_000))
check("first start allowed", F.mayStart(isRecording: false, isStarting: false))
check("second start while starting refused", !F.mayStart(isRecording: false, isStarting: true))
check("start while recording refused", !F.mayStart(isRecording: true, isStarting: false))

// Jan 2 2027 expert review: Siri "Log my weight" saved 150 lb as 150 kg.
let lbKg = IntentWeight.kilograms(value: 150, unitSymbol: "lb", prefersLbs: false)
check("150 lb said in pounds is 68 kg", abs(lbKg - 68.04) < 0.05)
check("70 kg said in kilos stays 70", IntentWeight.kilograms(value: 70, unitSymbol: "kg", prefersLbs: true) == 70)
check("bare 150 for a pounds user is 68 kg", abs(IntentWeight.kilograms(value: 150, unitSymbol: "", prefersLbs: true) - 68.04) < 0.05)
check("bare 70 for a kg user is 70 kg", IntentWeight.kilograms(value: 70, unitSymbol: "", prefersLbs: false) == 70)
check("1500 kg refused", !IntentWeight.isPlausibleKg(1500))
check("68 kg accepted", IntentWeight.isPlausibleKg(68))
// Biological age: women were judged by the male VO2max norm.
check("female VO2 norm lower than male", BioAgeNorms.vo2Expected(age: 25, sexRaw: "female") < BioAgeNorms.vo2Expected(age: 25, sexRaw: "male"))
check("unset sex between the two", BioAgeNorms.vo2Expected(age: 25, sexRaw: "") > BioAgeNorms.vo2Expected(age: 25, sexRaw: "female"))
// Reminders: "Workout at 18:30" for 12-hour phones.
let us = ClockText.hm(minutes: 18 * 60 + 30, locale: Locale(identifier: "en_US"))
check("US phone reads 6:30 PM (got \(us))", us.contains("6:30") && us.uppercased().contains("PM"))
let az = ClockText.hm(minutes: 18 * 60 + 30, locale: Locale(identifier: "az_AZ"))
check("Azerbaijan phone reads 18:30 (got \(az))", az.contains("18:30"))

print(fails == 0 ? "ALL CRASH CHECKS PASS" : "\(fails) FAILED")
exit(fails == 0 ? 0 : 1)
