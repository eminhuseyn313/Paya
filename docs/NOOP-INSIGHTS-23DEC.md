# Noop-style insights, approved by Emin Dec 23 (D3, D4, D6, D7, D10)

Ideas from github.com/ryanbr/noop (feature list only, PolyForm Noncommercial: no code copied).
All code is in NEW files. Nothing existing was removed, hidden or changed. Not compiled here (no Swift compiler).

| # | What the user sees | File |
|---|---|---|
| D3 | Home banner "Bədənin yorğun görünür · Bu gün yüngül saxla" when 2+ of resting pulse +5, HRV -20%, wrist temp +0.6 °C, breathing +1 move together (last 2 days vs 28-day normal). Tap shows each sign. Max 1 notification a day. Hidden when nothing is wrong. | Paya/NoopInsights/NoopInsightCards.swift (IllnessWatchCard) |
| D4 | "Bu gecənin yuxusu 8 s 20 dəq · Yatma vaxtı 23:10", last 7 nights, sleep debt, wake-time stepper. Debt carries 55% of each night's shortfall. | SleepTargetCard |
| D6 | "Fitnes yaşın 29 · Pasport 33", weekly (Saturday), from resting pulse + last 4 weeks of workouts (Nes 2011 model). "Necə hesablanır?" sheet. | FitnessAgeCard |
| D7 | "Sakit vaxt 64%", one bar per hour (tap shows the hour's word). Hours with 1,000+ steps count as moving, not stress. | StressByHourCard |
| D10 | Watch page "HRV ölç": 1 min still, then HRV vs 14-day normal; if the watch recorded no HRV, shows calm pulse and says so. | PayaWatch Watch App/HRVCheckView.swift |

Maths: Paya/NoopInsights/NoopInsightEngines.swift. Strings (az/tr/ru/en): Paya/NoopInsights/NoopL10n.swift.

## Placement (one line each, in files the redesign work owns)
- Home (PulseDashboard): `IllnessWatchCard()` right under the readiness hero.
- Sağlamlıq (PulseHealthView): `SleepTargetCard()` next to `SleepDebtCard()` (keep both), `StressByHourCard()` in the stress area.
- İrəliləyiş (PulseProgressView): `FitnessAgeCard()` next to `VO2MaxCard`.
- Watch ContentView TabView: `HRVCheckView().tag(11)` after `BreathworkView().tag(6)`.

## Unverified
- Build on Xcode; whether Apple Watch records HRV inside a 1-minute mind-and-body session (if not, D10 shows calm pulse).
- Wrist temperature needs Apple Watch Series 8+ / Ultra; Fitbit sends fewer signs through Apple Health.
