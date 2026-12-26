# 10 DECISIONS (moderator ruling on reviews 06, 07, 08, 09)

Status: FINAL. Developers do not reopen these. Where two experts disagreed, the winner is below with the reason.
Rules used to decide: (1) most scientifically defensible, (2) simplest for the owner (ADHD, CLAUDE.md), (3) fewest moving parts, because nothing is compiled here.
Not compiled. All contrast numbers are computed from hex, not measured on a device. Verify on the owner's screenshots.

---------------------------------------------------------------------------
## 0. Conflict log (each side, evidence, ruling)

| # | Conflict | Side A | Side B | RULING and why |
|---|---|---|---|---|
| 1 | textTertiary value | UX: white 60% (~7:1 on canvas). Evidence: arithmetic, same as B | UI: white 62% (~7 canvas, ~6 on 12% tint) | **62%.** UI gave the tint-card number (the real worst case). Difference is tiny; one value wins. |
| 2 | Tertiary use | CX: decoration only, never sentences | UI: lowest allowed for any readable text | **Both, merged.** Value 62%. Sentences the user must read use textSecondary. Tertiary = 13pt semibold hints, timestamps, units. Never below it. |
| 3 | textSecondary | UI: 78% | UX: "never lighter than 70% mid-set" | **78%.** Satisfies both. |
| 4 | Violet (and other metric colours) as TEXT on tint | UI: new lighter "text-on-tint" tokens (aiText etc.), mechanical, 7:1 | Science: white text, colour only ring/dot | **Text-on-tint tokens (UI) for words that name a metric; plain white for anything that carries a judgement or a number.** Reason: tokens make a 155-site sweep mechanical and keep colour = metric identity (spec). White-for-judgement follows Science and CX (colour is never the message). One rule, in 1.3. |
| 5 | Red for low scores | CX/Science: never red | Old code: red under 40/55 | **No red for any wellness metric, ever.** Red (critical) only for delete, sign out, hard error, user-entered symptom. Strong consensus. |
| 6 | Recovery bands | CX: 70/40, green/teal/amber-or-blue | Science: 80/60/40, 4 bands, "soft red-orange" at the bottom | **Science's 4 cut-offs (80/60/40), CX's colours (no red-orange).** Bottom band = calm blue, word "Low". Four bands are finer than three and match the existing 4-case engine, so no engine change. |
| 7 | Effort cap and "Aim" range | Science: cap 70, three bands, drop a band if ACWR>1.3, words first | Old: 55-85 / 35-65 / 10-35 | **Science.** Old top of 85 on a "go" day has no evidence (HRV-guided trials show benefit from fewer hard days, not more). Keep wording "Aim for ..." (spec word) but words first. |
| 8 | Effort formula | Science: redefine as share of 28-day usual training load | Simplest: keep sets + active-energy points | **Keep the current points formula, fix its two defects only:** (a) no invented 600 kcal default; below 7 days of data show "Building your baseline", no range; (b) baseline = 28-day mean of days with data, floored at 300 kcal (stops a rest week + one walk inflating it). Reason: full redefinition is untestable without a compiler. |
| 9 | "Stress" | Science: rename "Body stress (estimate)", gate 7 days, new baseline | CX/spec: Home has a Stress card; features must not silently disappear (CLAUDE.md 1) | **Rename, gate, but never hide.** Card stays in place; under 7 valid days it shows a locked one-liner "Needs 7 days of watch data (N so far)". Satisfies Science (no number) and CLAUDE.md (card does not vanish). |
| 10 | Sleep score formula | Science: duration 80 (7-9 h full), stages 20, cap 90 without stages | Old: 60/20/20 with 8 h = 100 | **Science.** Aligns with ReadinessEngine (7-9 h), NSF/AASM. One shared function (see 2.1). |
| 11 | Sleep band colours | Science: green/teal/amber/blue | Old 80/60 cut-offs, 3 colours (7.5 h = amber) | **Science bands.** 7.5 h now reads Good, not amber. |
| 12 | ACWR bands | Science: 4 bands, no red, no "danger" | Old: 5 bands incl. red "Danger zone" and red under 0.5 | **Science.** The "2-4x injury risk" claim is overclaimed (Impellizzeri 2020, Lolli 2019). Low load is blue, never a warning. |
| 13 | Strain -> Effort | CX/spec: rename everywhere | Science: "Effort (estimate)" | **"Effort" everywhere on screen; "Effort (estimate)" only in the card title on the detail card and in footnotes.** Home tiles/rings just say "Effort" (short, 13pt fits). Code identifiers are NOT renamed (no compiler). |
| 14 | Readiness vs Recovery | Spec: one name | Engine says Readiness | **"Recovery" in every visible string.** File and type names stay. |
| 15 | Type scale | UI: 9 tokens, floor 13 | UX: no `.medium` under 15pt, 17pt for anything acted on | **UI token set, UX weight rule:** under 15pt = semibold minimum; 15-16pt = medium minimum; regular only 17pt+ sentences. Things acted on mid-set = 17pt+ semibold. |
| 16 | Dynamic Type cap | UI: 1.6x for text | Risk: layouts break, nothing compiled | **1.5x for text styles, 1.12-1.2x for display/title/numerals.** Safer; still lifts accessibility sizes. Plus a hard floor of 13pt inside `Font.pulse` as a safety net for files nobody swept. |
| 17 | Rest timer size | UX: 36 -> 56pt | Layout risk in the dock | **56pt**, heavy rounded monospaced, `minimumScaleFactor(0.7)`, `lineLimit(1)`. Read from 1 m while resting is the main job of that screen. |
| 18 | Copy | CX: grade 6-8, <15 words, no shame words | Science: ban "danger/safe/optimal/immediately/injury risk" | **Union of both ban lists** (section 4). |
| 19 | White vs dark text on fills | UI: canvas text on bright fills | UX: amber with white fails | **Canvas #0A0E1A text on every solid metric fill.** White only on `surface`/tint. |
| 20 | Gym mode (UX optional) | UX: force white 85% + semibold in live session | Extra mode = extra code | **Rejected for now.** The new tertiary/secondary values already do this. Revisit after owner screenshots. |

---------------------------------------------------------------------------
## A. DESIGN TOKENS (code-ready)

### A.1 Neutral text (edit PulseDesignSystem.swift lines ~60-61, P1 only)

```swift
static let textPrimary   = Color.white
static let textSecondary = Color.white.opacity(0.78)   // was 0.70
static let textTertiary  = Color.white.opacity(0.62)   // was 0.50
static let textDisabled  = Color.white.opacity(0.40)   // NEW: disabled/decoration only, never information
```

### A.2 Text-on-tint metric colours (add to `Pulse`, P1)

```swift
// For TEXT that names a metric. Fills, rings, icons keep the saturated colour (3:1 is enough there).
static let aiText        = Color(hex: "B8AEFF")  // violet  (fill 8B7BF7)  ~7.5:1 on 12% tint
static let energyText    = Color(hex: "FF8A63")  // orange  (fill FF6B3D)  ~7:1
static let vitalsText    = Color(hex: "FF7FA5")  // rose    (fill FF5A8A)  ~7:1
static let hydrationText = Color(hex: "78B4FF")  // blue    (fill 4A9BFF)  ~7.5:1
static let criticalText  = Color(hex: "FF8080")  // red     (fill FF5A5A)  ~7:1, ERRORS ONLY
// recovery 3DD6C8, nutrition/warning FFB547, positive 4AE68A already pass: keep, no new token.
static let onFill        = Color(hex: "0A0E1A")  // text on any solid bright metric fill
```

Helper (P1, in PulseSemantics.swift): `Pulse.text(on: Color) -> Color` returns the Text variant for ai/energy/vitals/hydration/critical, else the colour unchanged.

### A.3 Opacity rules (all packets)
- Text opacity below 0.62 is banned. `Color.white.opacity(<0.62)` or `color.opacity(<0.8)` as a text foreground becomes the matching token (`textTertiary`, `textSecondary`, or `Pulse.xText`).
- "Not fresh / stale" is shown with `textTertiary` + the word "Not updated" or a clock icon, never by dimming to 0.5 (PulseDesignSystem.swift line ~449 `isFresh ? ... : textTertiary` stays; remove any `.opacity(0.5/0.6)` on the label in PulseKit).
- Tint card fill: max 12%. Where a glow/radial gradient sits under text: 8% or put the text on plain `Pulse.surface`.
- Chart/progress tracks (non-text): white 8% -> **16%** for bars and rest-progress; ring tracks stay 8-10% (rings have the number beside them).
- Dividers/borders: white 10-14% (decorative, unchanged).
- Rest/progress bar height 4 -> 8pt.

### A.4 Type scale (final, 11 tokens; floor 13pt, nothing smaller anywhere)

| Token | Size | Weight | Design | Dynamic Type style | Cap | Use |
|---|---|---|---|---|---|---|
| `timer` | 56 | heavy | rounded, monospacedDigit | largeTitle | 1.12 | Rest countdown only |
| `display` | 48 | bold | rounded | largeTitle | 1.12 | Hero score, ring centre on Home |
| `value` | 40 | bold | rounded, monospacedDigit | title1 | 1.12 | Focused set weight/reps |
| `title` | 28 | bold | rounded | title1 | 1.2 | Screen title, big stat, tile value |
| `numeral` | 22 | bold | rounded, monospacedDigit | title3 | 1.2 | Metrics in rows, stats |
| `headline` | 20 | semibold | default | title3 | 1.3 | Card title, sheet title, next-set preview |
| `body` | 17 | regular (semibold for rows and buttons) | default | body | 1.5 | Sentences, coach text, row titles, Log/Skip |
| `bodySm` | 15 | medium (semibold for titles) | default | subheadline | 1.5 | Secondary rows, undo, button labels |
| `caption` | 13 | semibold | default | footnote | 1.5 | Units, hints, secondary lines |
| `label` | 13 | semibold, tracking +0.5, UPPERCASE | default | footnote | 1.5 | PulseCapsLabel, card eyebrows |
| `micro` | 13 | semibold | default | footnote | 1.5 | Chips, badges, tab text, chart ticks |

(`display` is 48 not 56: the reviewers' 56 collides with `timer`; 48 keeps ring centres inside the ring at 1.12x. Hero ring numbers over 48 are not allowed.)

Weight rules (enforced inside `Font.pulse`): size < 15 and weight lighter than semibold -> semibold. Size 15-16 and weight lighter than medium -> medium.
Line spacing: `.lineSpacing(2)` on any multi-line 13-15pt paragraph.
Numerals: `.minimumScaleFactor(0.85)` + `.lineLimit(1)`. Never on sentences.

### A.5 `Font.pulse` replacement (P1 only; paste over lines ~1078-1101 of PulseDesignSystem.swift)

```swift
enum PulseType {
    case timer, display, value, title, numeral, headline, body, bodySm, caption, label, micro
}

private enum PulseFontScale {            // unchanged cache, same observer
    nonisolated(unsafe) static var cache: [UIFont.TextStyle: CGFloat] = [:]
    nonisolated(unsafe) static var observer: NSObjectProtocol? = {
        NotificationCenter.default.addObserver(forName: UIContentSizeCategory.didChangeNotification, object: nil, queue: .main) { _ in cache.removeAll() }
    }()
    static func factor(_ style: UIFont.TextStyle) -> CGFloat {
        _ = observer
        if let f = cache[style] { return f }
        let f = UIFontMetrics(forTextStyle: style).scaledValue(for: 100) / 100
        cache[style] = f
        return f
    }
}

extension Font {
    /// Size-based entry point kept so thousands of existing calls still compile.
    /// Safety net: floor 13pt, weight floor, new Dynamic Type buckets.
    static func pulse(size rawSize: CGFloat, weight rawWeight: Font.Weight = .regular, design: Font.Design = .default) -> Font {
        let size = max(rawSize, 13)
        var weight = rawWeight
        let light: [Font.Weight] = [.ultraLight, .thin, .light, .regular]
        if size < 15, light.contains(weight) || weight == .medium { weight = .semibold }
        else if size < 17, light.contains(weight) { weight = .medium }
        let style: UIFont.TextStyle
        let cap: CGFloat
        switch size {
        case 40...:  style = .largeTitle;  cap = 1.12
        case 28...:  style = .title1;      cap = 1.2
        case 20...:  style = .title3;      cap = 1.3
        case 17...:  style = .body;        cap = 1.5
        case 15...:  style = .subheadline; cap = 1.5
        default:     style = .footnote;    cap = 1.5
        }
        let scaled = size * PulseFontScale.factor(style)
        return .system(size: min(scaled, size * cap), weight: weight, design: design)
    }

    static func pulse(_ t: PulseType) -> Font {
        switch t {
        case .timer:    return pulse(size: 56, weight: .heavy, design: .rounded).monospacedDigit()
        case .display:  return pulse(size: 48, weight: .bold,  design: .rounded)
        case .value:    return pulse(size: 40, weight: .bold,  design: .rounded).monospacedDigit()
        case .title:    return pulse(size: 28, weight: .bold,  design: .rounded)
        case .numeral:  return pulse(size: 22, weight: .bold,  design: .rounded).monospacedDigit()
        case .headline: return pulse(size: 20, weight: .semibold)
        case .body:     return pulse(size: 17, weight: .regular)
        case .bodySm:   return pulse(size: 15, weight: .medium)
        case .caption, .label, .micro: return pulse(size: 13, weight: .semibold)
        }
    }
}
```
Label extras (caps + tracking) live in `PulseCapsLabel` (PulseKit, P1): `.textCase(.uppercase).tracking(0.5)`.

### A.6 Size sweep map (all packets; `.pulse(size:)` and system fonts)

| Old | New |
|---|---|
| `.pulse(size: 8...12, ...)` any weight | `.pulse(.caption)` (or `.label` if uppercase eyebrow, `.micro` if chip/badge/tick) |
| `.pulse(size: 13, weight: .regular/.medium)` | `.pulse(.caption)` |
| `.pulse(size: 14)` | `.pulse(.bodySm)` |
| `.pulse(size: 15)` | `.pulse(.bodySm)` (keep semibold if it was a title) |
| `.pulse(size: 16...18)` | `.pulse(.body)` (semibold if value/row/button) |
| `.pulse(size: 19...24)` | `.pulse(.headline)` for words, `.pulse(.numeral)` for digits |
| `.pulse(size: 25...36)` | `.pulse(.title)` (40 stays `.value`, 56 stays `.timer`) |
| `.pulse(size: 37...)` | `.pulse(.display)` or `.value`/`.timer` per table |
| `.font(.caption2)`, `.font(.caption)`, `.font(.footnote)` | `.font(.pulse(.caption))` |
| `.font(.subheadline)` | `.font(.pulse(.bodySm))` |
| `.font(.body)` / `.headline` | `.font(.pulse(.body))` / `.font(.pulse(.headline))` |
| computed `size * 0.14`, `size * 0.28` | `max(13, size * k)` |
| `.foregroundColor(Pulse.ai)` on Text/Label title | `Pulse.aiText` (same for energy, vitals, hydration, critical) |
| `.foregroundColor(Pulse.ai)` on Image/Circle/ring/stroke | unchanged |

Interactive sizes (UX rulings): tap targets 44pt min; in-set actions 48-56pt; rest -15/+15 = 72x52 at 17pt bold; Skip 52pt tall 17pt bold; gaps between -15/+15 and Skip 12pt; completed-row check 44x44 with 24pt icon; quick step strip minHeight 48; upcoming set rows minHeight 44.

---------------------------------------------------------------------------
## B. METRIC DEFINITIONS, BANDS, LABELS, COLOURS

Global rules: no red on any wellness metric. Every state = colour + icon + word. Never lead with a negative number. Footnote under every score card: **"Estimate, not medical."** at 13pt textSecondary. Ring fill = metric identity colour except Recovery (state colour). Chips/words carry the state colour.

Banned words in UI (section 4 has the list). Allowed: estimate, compared with your normal, may, consider, linked to.

### B.1 Sleep score (one function, replaces the two copies in SleepScoreCard and TodayRingsHero)

```
durPct  = h in 7...9 -> 100;  h < 7 -> max(0, 100 - 25 * (7 - h));  h > 9 -> max(0, 100 - 10 * (h - 9))
durPts  = 0.8 * durPct                                  // max 80
if deep% and REM% both present AND total sleep >= 4 h:
    deepPts = 10 * clamp((deepPct - 5) / (13 - 5), 0, 1)   // deepPct = deep / total * 100
    remPts  = 10 * clamp((remPct  - 8) / (18 - 8), 0, 1)
    score   = round(durPts + deepPts + remPts)
else:
    score   = round(min(90, durPct * 0.9))              // duration only: cap 90, caption "Based on sleep time only"
```
Show whole number, no "%" sign. Caption under it: "7h 20m". Name: "Sleep score".

| Score | Word | Colour | Icon |
|---|---|---|---|
| 85-100 | Great | positive 4AE68A | checkmark.circle.fill |
| 70-84 | Good | recovery 3DD6C8 | checkmark.circle |
| 50-69 | Fair | warning FFB547 | minus.circle |
| 0-49 | Short | hydration 4A9BFF | moon.zzz |

Ring fill = violet `Pulse.ai`. Tip lines (exact English): >=85 "Slept well. Train as planned."; 70-84 "A decent night."; 50-69 "A bit short. A steady day works."; <50 "Short night. Consider a lighter session and an earlier night."
Footnote: "Estimate from Apple Watch sleep stages. Stages are approximate. Estimate, not medical."

### B.2 Recovery (engine value unchanged; display bands changed)
Own-baseline z-score method stays. If baseline < 7 days: ring dashed + chip "Early estimate".

| Score | Word | Colour | Icon | Sentence |
|---|---|---|---|---|
| 80-100 | Ready | positive | checkmark.circle.fill | "Ready to train. Go with your plan." |
| 60-79 | Good | recovery | checkmark.circle | "Good to go. Train as planned." |
| 40-59 | Take it easier | warning | arrow.down.right.circle | "Take it a bit easier today." |
| 0-39 | Low | hydration | moon.zzz | "Easy day suggested. Rest is part of training." |

Short label: "Recovery 72 - Good". Footnote: "Estimate from your heart rate variability, resting heart rate, sleep and how you feel, compared with your own normal. Estimate, not medical."
Engine `Band` raw values are NOT edited (they are stored/localised keys). UI shows `Pulse.state(.recovery, score).label` instead of `band.rawValue`.

### B.3 Effort (was Strain)
Value formula: unchanged points (sets x3 capped 60, plus active energy / baseline x25 capped 40), except: baseline = mean of active energy over the last 28 days that have data, floored at 300 kcal; fewer than 7 days of data -> state "Building your baseline", no range, no chip.
Ring: always energy orange `Pulse.energy` (high effort is not bad, low is not good). Number is white. Title "Effort"; detail card title "Effort (estimate)". Footnote: "Paya's own estimate from sets and activity. Estimate, not medical."

Today's plan (words first), keyed to Recovery score; if ACWR > 1.3 drop one band (Steady -> Easy -> Light):

| Recovery | Plan word | Range | Shown as |
|---|---|---|---|
| 60-100 | Steady | 40-70 | "Aim for steady" + small "40-70" |
| 40-59 | Easy | 25-55 | "Aim for easy" + "25-55" |
| 0-39 | Light | 0-30 | "Aim for light" + "0-30" |

Top of any range is 70, never higher. Chip: inside range = "On plan" positive + checkmark; above range = "Above today's plan" warning + arrow.up; below range = "Room for more" textSecondary + no colour judgement. Never red.
Decision titles (enum hard/light/rest): "Steady day" / "Easy day" / "Rest day". Never an order; the sentence says "suggested".

### B.4 Body stress (was Stress)
Name: "Body stress (estimate)" on the card title; "Body stress" in tiles.
Gate: need >= 7 valid HRV days in the last 14. Below: locked state, one line, no number: "Needs 7 days of watch data (%lld so far)". The card stays in the same place on Home/Health (CLAUDE.md rule 1).
Formula: `score = 40 - 18*zHRV + 12*zRHR` clamped 0-100. Baseline = mean and SD over the last 7 valid days (rolling, within last 14); SD floors: HRV SD >= 5% of mean, RHR SD >= 2 bpm; clamp each z to +-2.5; displayed value = mean of today and the 2 previous scores (3-day smoothing; fewer available -> mean of what exists).
`BiometricStore.baseline` minimum samples 3 -> 7 (P3 owns the engine, if located outside P3 files the P3 dev edits only the constant).

| Score | Word | Colour | Icon |
|---|---|---|---|
| 0-34 | Calm | recovery 3DD6C8 | leaf |
| 35-64 | Normal | textSecondary (no colour judgement) | circle |
| 65-100 | Elevated | warning FFB547 | arrow.up.circle |

Footnote (exact): "Compares today's heart rate variability and resting heart rate with your own recent normal. Sleep, illness, alcohol and hard training also change it. An estimate, not a medical measure."
Advice on Elevated: only "Take it easy, breathe, sleep well." No anxiety/burnout/overtraining words. Never show an HRV number with a colour (it is SDNN, not comparable to Whoop/Oura).

### B.5 Training load (ACWR)
Definition unchanged (Windt and Gabbett uncoupled variant, needs 3 weeks). Display only:

| ACWR | Word | Colour | Icon |
|---|---|---|---|
| < 0.8 | Light | hydration 4A9BFF | arrow.down.circle |
| 0.8-1.3 | Steady | positive | checkmark.circle |
| 1.3-1.5 | Building fast | warning | arrow.up.circle |
| > 1.5 | Big jump | warning (same amber; icon exclamationmark.triangle) | exclamationmark.triangle |

Enum case names in ACWRCard stay (`optimal`, `danger`); only labels/colours/texts change. The red under 0.5 is removed. Explanatory text (exact): "Your last 7 days compared with your 4-week average. About 0.8 to 1.3 is a steady build for most people. Big jumps are linked to more injuries in studies of team sports. It is not a prediction for you." Per-band advice: Light "Room to do a bit more if you feel good."; Steady "Your load is building steadily. Keep going."; Building fast "Load is building fast. Consider an easier day."; Big jump "That is a big jump this week. Consider a lighter week."

### B.6 Other
- Workout intensity (WorkoutIntensityScoreCard): >=75 "Big effort" in warning amber (was red "Overreaching"); 55-74 "Steady"; <55 "Light". No red.
- Energy level 1 "Low" (AppState): `Pulse.hydration` (blue), not red.
- Notification badge and `.flareRisk` (NotificationCenterView 119, 195): `Pulse.hydration` badge; copy "A flare may be more likely today".
- Muscle balance, macros: add letters P / C / F beside colour (colour-blind rule).

---------------------------------------------------------------------------
## C. ONE SHARED STATE FUNCTION (new file `Paya/PulseSemantics.swift`, created by P1 only)

Every card calls this. No card keeps its own colour thresholds. Copy exactly.

```swift
import SwiftUI

enum PulseMetric { case sleep, recovery, effort, bodyStress, load }

struct PulseState {
    let label: String      // already passed through Tr.t
    let color: Color       // fills, dots, rings (recovery ring), icons
    let textColor: Color   // for the label TEXT on tint (text-on-tint variant)
    let icon: String       // SF Symbol, always shown with the word
    let sentence: String?  // one plain sentence, nil if none
}

extension Pulse {
    /// THE only place that turns a number into a word, colour and icon.
    /// value: sleep 0-100, recovery 0-100, effort 0-100 (use effortState for range), bodyStress 0-100, load = ACWR ratio.
    static func state(_ metric: PulseMetric, _ value: Double) -> PulseState {
        switch metric {
        case .sleep:
            switch value {
            case 85...: return PulseState(label: Tr.t("Great"), color: positive, textColor: positive, icon: "checkmark.circle.fill", sentence: Tr.t("Slept well. Train as planned."))
            case 70..<85: return PulseState(label: Tr.t("Good"), color: recovery, textColor: recovery, icon: "checkmark.circle", sentence: Tr.t("A decent night."))
            case 50..<70: return PulseState(label: Tr.t("Fair"), color: warning, textColor: warning, icon: "minus.circle", sentence: Tr.t("A bit short. A steady day works."))
            default: return PulseState(label: Tr.t("Short"), color: hydration, textColor: hydrationText, icon: "moon.zzz", sentence: Tr.t("Short night. Consider a lighter session and an earlier night."))
            }
        case .recovery:
            switch value {
            case 80...: return PulseState(label: Tr.t("Ready"), color: positive, textColor: positive, icon: "checkmark.circle.fill", sentence: Tr.t("Ready to train. Go with your plan."))
            case 60..<80: return PulseState(label: Tr.t("Good"), color: recovery, textColor: recovery, icon: "checkmark.circle", sentence: Tr.t("Good to go. Train as planned."))
            case 40..<60: return PulseState(label: Tr.t("Take it easier"), color: warning, textColor: warning, icon: "arrow.down.right.circle", sentence: Tr.t("Take it a bit easier today."))
            default: return PulseState(label: Tr.t("Low"), color: hydration, textColor: hydrationText, icon: "moon.zzz", sentence: Tr.t("Easy day suggested. Rest is part of training."))
            }
        case .effort:
            return PulseState(label: Tr.t("Effort"), color: energy, textColor: energyText, icon: "bolt.fill", sentence: nil)
        case .bodyStress:
            switch value {
            case ..<35: return PulseState(label: Tr.t("Calm"), color: recovery, textColor: recovery, icon: "leaf", sentence: nil)
            case 35..<65: return PulseState(label: Tr.t("Normal"), color: textSecondary, textColor: textSecondary, icon: "circle", sentence: nil)
            default: return PulseState(label: Tr.t("Elevated"), color: warning, textColor: warning, icon: "arrow.up.circle", sentence: Tr.t("Take it easy, breathe, sleep well."))
            }
        case .load:
            switch value {
            case ..<0.8: return PulseState(label: Tr.t("Light"), color: hydration, textColor: hydrationText, icon: "arrow.down.circle", sentence: Tr.t("Room to do a bit more if you feel good."))
            case 0.8..<1.3: return PulseState(label: Tr.t("Steady"), color: positive, textColor: positive, icon: "checkmark.circle", sentence: Tr.t("Your load is building steadily. Keep going."))
            case 1.3..<1.5: return PulseState(label: Tr.t("Building fast"), color: warning, textColor: warning, icon: "arrow.up.circle", sentence: Tr.t("Load is building fast. Consider an easier day."))
            default: return PulseState(label: Tr.t("Big jump"), color: warning, textColor: warning, icon: "exclamationmark.triangle", sentence: Tr.t("That is a big jump this week. Consider a lighter week."))
            }
        }
    }

    /// Convenience: colour only.
    static func scoreTint(_ metric: PulseMetric, _ value: Double) -> Color { state(metric, value).color }

    /// Effort vs today's plan. plan = Pulse.effortPlan(recovery:acwr:)
    static func effortChip(effort: Double, plan: (word: String, low: Int, high: Int)) -> PulseState {
        if effort > Double(plan.high) { return PulseState(label: Tr.t("Above today's plan"), color: warning, textColor: warning, icon: "arrow.up.circle", sentence: nil) }
        if effort >= Double(plan.low) { return PulseState(label: Tr.t("On plan"), color: positive, textColor: positive, icon: "checkmark.circle.fill", sentence: nil) }
        return PulseState(label: Tr.t("Room for more"), color: textSecondary, textColor: textSecondary, icon: "circle", sentence: nil)
    }

    /// Today's plan words + range. Drops one band when ACWR > 1.3. Top is always 70.
    static func effortPlan(recovery: Double, acwr: Double?) -> (word: String, low: Int, high: Int) {
        var band = recovery >= 60 ? 0 : (recovery >= 40 ? 1 : 2)
        if let a = acwr, a > 1.3 { band = min(2, band + 1) }
        switch band {
        case 0:  return (Tr.t("steady"), 40, 70)
        case 1:  return (Tr.t("easy"), 25, 55)
        default: return (Tr.t("light"), 0, 30)
        }
    }

    /// Helper for text on tint.
    static func text(on c: Color) -> Color {
        if c == ai { return aiText }; if c == energy { return energyText }; if c == vitals { return vitalsText }
        if c == hydration { return hydrationText }; if c == critical { return criticalText }
        return c
    }
}
```
Rules for callers: (1) UI shows `state.icon` + `state.label` together; colour alone is never the signal. (2) At most one amber element per screen; if two would show, the second renders textSecondary. (3) Missing data: never call `state`; show "No data yet" + one button. (4) Replace any local `var tint: Color { score < 40 ? Pulse.critical ... }` with `Pulse.scoreTint(...)`. (5) The watch and widgets cannot import this file: P5 copies the same switch (bands, words, hex) into WatchPulseTokens.swift and the widget file with a comment "mirror of Paya/PulseSemantics.swift".

---------------------------------------------------------------------------
## D. COPY RULES AND STRINGS TO REWRITE

### D.1 Rules
1. Grade 6-8. Under 15 words per sentence. Max 2 sentences per caption, max 3 lines per card; the rest behind "Learn more".
2. Say what to do, not what is wrong. Offer, do not order ("Consider", "suggested").
3. Banned words: lapse, missed, failed, broke, bad, poor, skipped, shame, overreaching, deficit, risk (as a claim), danger, safe/safe zone, optimal, sweet spot, injury risk, high stress, diagnose, overtraining, burnout, immediately, genuine, suppressed, heuristic, signature, baseline (say "your normal"), clinician (say "doctor").
4. Jargon (HRV, RPE, REM, ACWR, periodization) is explained in plain words or lives only in GlossarySheet / "Learn more". Say "heart rate variability" once, never "HRV" in a headline.
5. "You", contractions, active verbs. One name per thing: Recovery (not Readiness), Effort (not Strain), Body stress (not Stress).
6. Safety lines ("see a doctor", "do not change a dose") stay but are short and ONE per screen at the bottom, not in every card.
7. Never lead with a negative number or arrow. Missing data is "No data yet", never 0 or red.
8. Forgiving streaks: weeks, rest days allowed. Broken: "Welcome back. Start a new week." Never show the lost number.

### D.2 Exact rewrites (old -> new). New English text is final.

| Where (file:line) | Old | New |
|---|---|---|
| ReadinessEngine.swift:236 | Your HRV is below your norm and you're reporting real soreness — both signals agree, this is a genuine recovery day. | You feel sore and your body agrees. Today is a good rest day. |
| ReadinessEngine.swift:240 | Your HRV is suppressed even though you feel fine — worth going easier today; subjective feel can lag objective recovery. | You feel fine, but your body is still catching up. Go a little easier. |
| ReadinessEngine.swift:319 | Slightly suppressed — keep the session, drop intensity a notch. | A little below your usual. Keep the session and go slightly easier. |
| ReadinessEngine band display (52-55, PulseDashboard:69, ReadyToTrainCard:18-21, PulseTrainView:1006, TrainView:611, RecoveryBanner:33, watch/widget) | Primed / Steady / Go easier (Caution) / Recovery day (Recover) | Ready / Good / Take it easier / Low (via `Pulse.state(.recovery,...)`) |
| ReadyToTrainCard.swift:21 | Take it easy | Take it easier (colour from scoreTint, not red) |
| RecoveryAdjuster.swift:197 | High flare risk detected | A flare may be more likely today |
| RecoveryAdjuster.swift:235 | Primed (%lld/100) — small progression nudge | Ready (%lld/100). A small step up is fine. |
| RecoveryAdjuster.swift:318 | HRV trend below baseline (%@) | Your body needs a bit more rest (%@) |
| RecoveryAdjuster.swift:287 comment | "danger zone" | (comment only: replace with "big jump") |
| TrainView.swift:751 | Suppressed | Below your usual |
| StrainAndHabits.swift:63 / HomeComponents.swift:107-108 | Train hard / Train light / Rest day | Steady day / Easy day / Rest day |
| StrainAndHabits.swift:74,117; PulseKit.swift:120; WeeklyEffortCard; ReadyToTrainCard | Strain | Effort |
| StrainAndHabits.swift:102; HomeComponents.swift:144 | Aim for %lld–%lld today / Aim for %lld–%lld effort today | Aim for %@ (word steady/easy/light) with a second small text "%lld–%lld" |
| StrainAndHabits.swift:352 | Low stress / Medium stress / High stress | Calm / Normal / Elevated |
| Stress card titles | Stress | Body stress (estimate) (tile: Body stress) |
| Stress locked state (new) | n/a | Needs 7 days of watch data (%lld so far) |
| Stress footnote (new) | n/a | Compares today's heart rate variability and resting heart rate with your own recent normal. Sleep, illness, alcohol and hard training also change it. An estimate, not a medical measure. |
| WorkoutIntensityScoreCard.swift:67 | Overreaching | Big effort |
| ACWRCard.swift:389 | Sweet spot | Steady |
| ACWRCard.swift:391 | Danger zone | Big jump |
| ACWRCard.swift:184/189 | 0.8–1.3 sweet spot | 0.8–1.3 steady |
| ACWRCard.swift:186/191 | >1.5 danger | >1.5 big jump |
| ACWRCard.swift:223 | Gabbett (2016) ACWR framework. ... minimizes injury risk ... | Your last 7 days compared with your 4-week average. About 0.8 to 1.3 is a steady build for most people. Big jumps are linked to more injuries in studies of team sports. It is not a prediction for you. |
| ACWRCard.swift:416 | Training load is in the sweet spot. Your body is adapting well ... | Your load is building steadily. Keep going. |
| ACWRCard.swift:420 | Load spike detected — ACWR %@ is well above the safe zone. Reduce this week's volume by 30-40%% immediately. The injury risk ... 2-4× baseline (Gabbett 2016). | That is a big jump this week (ratio %@). Consider a lighter week. |
| LifestyleInsightEngines.swift:350 | Run 30 alcohol-free days, then compare your HRV, resting heart rate and REM with this month's pattern. | Try 30 days without alcohol. Then see if your sleep and heart rate change. |
| LifestyleInsightEngines.swift:509 | Needs effort (RPE) logged on your sets and a session length. Sleep delay is estimated from in-bed time and is rough. | Log how hard each set felt. We use it to guess how workouts change your sleep. |
| LifestyleInsightEngines.swift:795 | A lapse means 2 or more days with no meal, drink or check-in logged. Days you simply forgot to log count the same as days you skipped. | A pause is 2 or more days with nothing logged. |
| LifestylePlanView.swift:494 | High stress impacts cortisol and recovery. Reduce training volume on high-stress weeks. Walking and breathing exercises are your best tools. | A stressful week can slow recovery. Consider a lighter week. Walking and slow breathing can help. |
| ConditionEnginesA (clinician blocks) | Consider a rest day, fluids ... Ask your clinician ... Contact a clinician if... (one block) | Split into two strings: action line (max 15 words, starts with a verb) + ONE safety line "If this worries you, talk to your doctor." shown once per screen. |
| NotificationCenterView.swift:195 flare copy | (flare risk wording) | A flare may be more likely today. |
| Sleep (SleepScoreCard, TodayRingsHero) | "Ready for a hard session" style tip; "%" after score; "-1h 20m debt" | Tips per B.1; no "%"; show "Sleep 5h 40m" with neutral caption |
| Every score card footnote | various / missing | Estimate, not medical. (13pt, textSecondary) |
| GlossarySheet.swift:34 | Primed | Ready (glossary id may stay "primed") |
| Muscle/hydration notes saying "Aim for X" (Aim for 7 hours, 2L, 0.8-1.2) | unchanged | Leave: "Aim for" is allowed in non-metric tips |
| Copy to KEEP | HomeComponents.swift:302 "Hit your weekly goal to start a streak. Rest days are fine." | unchanged, it is the model sentence |

Localisation: `Tr.t` keys are the English text. Each packet appends every changed pair as `{"old": "...", "new": "..."}` to its own new file `docs/design/strings_P<n>.json` (n = packet number) so Turkish and other translations can be redone. Missing translation falls back to English. Do not edit Localizable.xcstrings by hand.

Motion (global, assigned below): every `repeatForever` must stop when `accessibilityReduceMotion` is on; LiveHRPill pulse period 0.6 s -> 1.0 s; celebration once, < 2 s, skippable.

---------------------------------------------------------------------------
## E. WORK PACKETS (5, disjoint file ownership)

Order of merge: P1 first (API exists), then P2-P5 in any order. P2-P5 may be written in parallel against the API in sections A and C (names are fixed here: `PulseType`, `Font.pulse(_:)`, `Pulse.aiText/energyText/vitalsText/hydrationText/criticalText/onFill/textDisabled`, `Pulse.state(_:_:)`, `Pulse.scoreTint`, `Pulse.effortPlan`, `Pulse.effortChip`, `Pulse.text(on:)`).
Nobody edits a file outside their packet. If a needed change sits in another packet's file, write it in your packet's notes line "NEEDS: <file>: <change>"; do not touch it.
Every packet: record done work in a new line under its own heading in `docs/BACKLOG.md` ONLY in the final merge step by the moderator (avoids edit conflicts). Say honestly "not compiled" in the hand-off.

**FILE OWNERSHIP IS DEFINED BY `docs/design/10_FILE_MAP.md` (authoritative, generated from a whole-app grep; every file with sub-13pt text or old colour rules is in exactly ONE packet, no leftovers: P1 3, P2 91, P3 110, P4 56, P5 10 files). The "Owns ONLY" lists below name the key files; the file map adds the rest of the app by area (P2 = workout, session, exercise, training, program, muscle, strength, PR; P3 = home, health, nutrition, food, water, sleep, progress, body, metrics, insights, lifestyle/condition cards, trends; P4 = onboarding, settings, paywall, auth, logs, legal, glossary, share/celebration, AI/coach, everything else; P5 = watch, widgets, complications, snapshot writer). A file in the map but not named below follows the same sweep rules (A.6, colour rules, D strings). Files that match no grep are not touched.**

Common acceptance greps (run on the packet's own files; `FILES` = the packet list):
- **G1** `grep -nE "pulse\(size: *([0-9]|1[0-2])[,)]" FILES` = 0
- **G2** `grep -nE "\.font\(\.(caption2|caption|footnote|subheadline)\)|\.caption2|\.footnote" FILES` = 0
- **G3** `grep -nE "foregroundColor\(Pulse\.(ai|energy|vitals|hydration|critical)\)" FILES | grep -E "Text\(|Label\("` = 0 (remaining hits must be Image/Circle/Capsule/stroke only)
- **G4** `grep -nE "foregroundColor\(.*opacity\(0\.[0-5]" FILES | grep -E "Text\("` = 0
- **G5** `grep -n "Pulse.critical" FILES`: only delete / sign-out / hard-error / user-entered symptom lines remain (list them in the hand-off)
- **G6** `grep -nE "Strain|Overreaching|Sweet spot|sweet spot|Danger|danger zone|High stress|Primed|Go easier|Recovery day|Train hard|Train light|lapse|immediately|safe zone|genuine|suppressed" FILES` = 0 in user-visible strings (code comments and enum case names are exempt)
- **G7** `grep -nE "minHeight: *(2[0-9]|3[0-9]|40)\b|height: *(2[0-9]|3[0-9]|4[0-3])\)" FILES` reviewed: every tappable element is >= 44pt
- **G8** `grep -n "repeatForever" FILES` each hit is inside an `accessibilityReduceMotion` guard

### P1 Design tokens + Font.pulse + PulseKit + shared state
Owns ONLY: `Paya/PulseDesignSystem.swift`, `Paya/PulseKit.swift`, NEW `Paya/PulseSemantics.swift`. No other packet edits these three.
Tasks and sweep rules:
1. A.1 text values (0.78 / 0.62), add `textDisabled`; A.2 colour tokens + `onFill`.
2. Replace `PulseFontScale` and `Font.pulse` with A.5 code; add `PulseType`.
3. Create `Paya/PulseSemantics.swift` from section C verbatim (add the file to the Xcode target: the owner's build script picks up files in `Paya/`; if the project lists files explicitly, add it to `Paya.xcodeproj/project.pbxproj` target membership, and say so).
4. PulseKit.swift: every `.pulse(size: 8...12)` -> per A.6; ring text `size * 0.14/0.28` -> `max(13, ...)`; 8pt label at `.opacity(0.6)` -> `textTertiary` + 13pt; `PulseCapsLabel` -> `.label` style (caps, tracking 0.5); `PulseScoreRing(label: Tr.t("Strain"))` line ~120 -> `Tr.t("Effort")`; Text in PulseVitalTile/ScoreRing uses `xText` colours; add icon+word chip view `PulseStateChip(state: PulseState)` (icon + label, 13pt semibold, `state.textColor`, 44pt min height only if tappable).
5. PulseDesignSystem.swift: line ~449 `isFresh` stale text keeps `textTertiary` and adds word "Not updated" or clock icon; track opacities per A.3; `repeatForever` loops (lines ~111-206) gated by `accessibilityReduceMotion`; pulse buttons min height 44, primary button label 17pt semibold with `onFill` on bright fills.
6. Old `Pulse.critical` stays defined (errors only).
7. From F.1: add `Pulse.positiveDelta(_ v: Double) -> String?` (nil when negative) and `enum PulseHaptics { tap, select, success, warning }` in PulseSemantics.swift (P1 only); other packets may call them.
Acceptance: G1, G2, G3, G4, G8 on the 3 files; `grep -n "func state\|func scoreTint\|func effortPlan\|func effortChip\|static func text(on" Paya/PulseSemantics.swift` returns 5 hits; `grep -n "0.78\|0.62" Paya/PulseDesignSystem.swift` shows both values; `grep -n "case .timer" Paya/PulseDesignSystem.swift` = 1.

### P2 Train and in-workout
Owns the 91 files under P2 in 10_FILE_MAP.md, key files: `Paya/ExerciseCardView.swift`, `Paya/LiveDock.swift`, `Paya/PulseTrainView.swift`, `Paya/TrainView.swift`, `Paya/TidyDaysView.swift`, `Paya/TrainTodayParts.swift`, `Paya/LiveHRPill.swift`, `Paya/RecoveryBanner.swift`.
Sweep: A.6 map for ALL `.pulse(size:)` and system captions (ExerciseCardView 51, TrainView 46, TidyDays 18 plus `.caption/.caption2` lines 232, 243, 260, 482, 653, 655, 880, 888). Plus these exact in-workout rulings:
- Rest countdown (LiveDock ~261) 36 -> `.pulse(.timer)` 56, white, green only when "Ready"; state word 17pt bold + icon (clock / checkmark / exclamationmark); progress bar 4 -> 8pt, track white 16%; next-set preview `.pulse(.headline)` ("Bench 80 kg x 8"); -15/+15 72x52 at 17pt bold; Skip 52pt tall 17pt bold, fill must keep 4.5:1 with its text (grey 14% fill -> `Pulse.surface` with white 17pt bold plus 1pt white 30% border); gap 12pt.
- Set row: value stays 40pt (`.value`); unit under it 15pt semibold textSecondary; quick step strip minHeight 40 -> 48, 17pt semibold; "Same" repeat = 17pt bold, 48pt tall, full row width; completed row value 17pt semibold white; set tag W/D 13pt bold; PR badge 13pt black + `arrow.up` icon; previous-set column 9pt -> 13pt semibold textSecondary, arrow replaced by "+2.5" text; upcoming sets 15pt semibold minHeight 44; row height 28 (line ~2410) -> 44; visible 44pt check always (swipe is a bonus).
- 1RM text blue -> `textSecondary` (hydration blue means water only). HR in dock 17pt bold white, zone shown as dot + word, number never zone-coloured (LiveDock ~471). 1RM/HR/RPE labels 13pt semibold textSecondary.
- "Overdue" amber text gets a clock icon. "Logged" confirmation 15pt semibold + green checkmark. Exercise counter 17pt.
- Recovery wording: `"Primed"` (PulseTrainView:1006, TrainView:611, RecoveryBanner:33) -> `Pulse.state(.recovery, score).label`; TrainView 735-751 `.suppressed` -> label "Below your usual", colour `Pulse.warning` kept (one amber max).
- Tint dock/rest label text: `aiText` etc. per A.6.
- LiveHRPill: pulse period 0.6 -> 1.0 s, reduce-motion guard.
Acceptance: G1, G2, G3, G4, G5, G6, G7, G8 on the 8 files; plus `grep -n "size: 36" Paya/LiveDock.swift` = 0; `grep -nE "\.timer\)|size: 56" Paya/LiveDock.swift` >= 1; `grep -n "minHeight: 40" Paya/ExerciseCardView.swift` = 0.

### P3 Home, Nutrition, Health, Progress and the metric formula changes
Owns the 110 files under P3 in 10_FILE_MAP.md, key files: `Paya/StrainAndHabits.swift`, `Paya/ReadinessEngine.swift` (strings, and `BiometricStore.baseline` min samples 3 -> 7 if it lives in a P3 file; otherwise note NEEDS), `Paya/ACWRCard.swift`, `Paya/ReadyToTrainCard.swift`, `Paya/ReadinessTrendCard.swift`, `Paya/WeeklyEffortCard.swift`, `Paya/WorkoutIntensityScoreCard.swift`, `Paya/PulseDashboard.swift`, `Paya/HomeComponents.swift`, `Paya/PulseHealthView.swift`, `Paya/PulseNutritionView.swift`, `Paya/PulseProgressView.swift`, `Paya/NutritionView.swift`, `Paya/GymBrainCard.swift`, `Paya/GlucoseInsightsCard.swift`, `Paya/SleepScoreCard.swift`, `Paya/TodayRingsHero.swift` (if these two names differ, the files holding the sleep score formula; they belong to P3).
Sweep: A.6 map in all files plus these metric rules:
- Sleep: delete both formula copies; one `func sleepScore(hours:deepPct:remPct:)` in SleepScoreCard.swift per B.1, used by both cards; whole number, no "%".
- Recovery: `ReadyToTrainCard:9`, `ReadinessTrendCard:84` red -> `Pulse.scoreTint(.recovery, score)`; PulseDashboard:69 label expression -> `Pulse.state(.recovery, readinessScore).label`.
- Effort: `WeeklyEffortCard:115` red under 55 -> energy orange ring, no colour judgement; `WorkoutIntensityScoreCard:59,67` per B.6; StrainAndHabits: rename strings, baseline fix and "Building your baseline" state per B.3, plan via `Pulse.effortPlan`, chip via `Pulse.effortChip`, titles Steady/Easy/Rest day; remove the 600 kcal default.
- Body stress: StrainAndHabits:352 labels, rename, gate at 7 valid days with locked line, smoothing and SD floors per B.4; card never removed.
- ACWR: replace local thresholds, labels, legends, texts, red removal per B.5; keep enum case names.
- Health: sentences first, then number; plain collapsible titles; footnote "Estimate, not medical." on every score card at 13pt textSecondary.
- Progress/Nutrition: macro P/C/F letters; protein remaining "42 g to go" 34pt+ never "-42".
Acceptance: G1-G8 on all P3 files in the map; `grep -rn "Pulse.critical" Paya/ReadyToTrainCard.swift Paya/ReadinessTrendCard.swift Paya/WeeklyEffortCard.swift Paya/WorkoutIntensityScoreCard.swift Paya/ACWRCard.swift` = 0; `grep -n "600" Paya/StrainAndHabits.swift` shows no kcal default; `grep -n "Pulse.state(\|Pulse.scoreTint(" Paya/ACWRCard.swift Paya/ReadyToTrainCard.swift Paya/StrainAndHabits.swift` >= 3; `grep -rn "sleepScore(" Paya/*.swift` shows ONE definition.

### P4 Everything else under Paya/ (other screens and string engines)
Owns the 56 files under P4 in 10_FILE_MAP.md (everything not in P1/P2/P3/P5), key files: `Paya/DashboardView.swift`, `Paya/ActivityDetailView.swift`, `Paya/SymptomDietPlanView.swift`, `Paya/CorrelationInsightsCard.swift`, `Paya/LifestylePlanView.swift`, `Paya/GLP1CompanionCard.swift`, `Paya/SettingsView.swift`, `Paya/SessionCelebrationView.swift`, `Paya/NotificationCenterView.swift`, `Paya/LifestyleInsightEngines.swift`, `Paya/ConditionEnginesA.swift`; PLUS every remaining `Paya/*.swift` not owned by P1, P2, P3, P5: explicitly OnboardingView, PersonalHealthView, LifestyleInsightsCard, ConditionInsightsCard, SessionEditView, GlossarySheet, DesignSystem.swift, AppState.swift, RecoveryAdjuster.swift, MuscleBalanceCard, NutrientTimingCard, OfflineCoachEngine, CorrelationAdvice, FlareDetectionEngine, HealthNudgeEngine, ExternalWorkoutReviewCard (root).
Sweep: A.6 map (DashboardView 30, ActivityDetailView 33, SymptomDietPlanView 20, CorrelationInsightsCard 20, LifestylePlanView 18, GLP1CompanionCard 18, SettingsView 42 captions, OnboardingView 32, PersonalHealthView 28, LifestyleInsightsCard 34, ConditionInsightsCard 24, SessionEditView 22) plus:
- Strings: apply every D.2 row located in these files (LifestyleInsightEngines 350/509/795, ConditionEnginesA, LifestylePlanView 494, RecoveryAdjuster 197/235/318, GlossarySheet 34, NotificationCenterView).
- AppState.swift:414 energy level 1 `.red` -> `Pulse.hydration`. NotificationCenterView:119,195 red badge/flare -> `Pulse.hydration`.
- DesignSystem.swift (legacy, `critical` DC2626): leave the constant, but no wellness view may use it.
- SessionCelebrationView: Done = hero 52pt, Share secondary 52pt; never negative delta first; confetti once < 2 s, skippable, reduce-motion guard.
- Loops: add reduce-motion guard to any `repeatForever`.
Acceptance: G1-G8 on every P4 file; `grep -rnE "pulse\(size: *([0-9]|1[0-2])[,)]" Paya | grep -vE "PulseDesignSystem|PulseKit"` after P2+P3+P4 merged = 0 (project-wide); `grep -rn "\.caption2" Paya` = 0; `grep -n "red" Paya/AppState.swift` energy level lines = 0.

### P5 Watch and widgets
Owns the 10 files under P5 in 10_FILE_MAP.md (plus any other file in these folders that later gains small text), key files: `PayaWatch Watch App/*` (ContentView 52 small sites, ReadinessGlanceView, TodayRingsGlanceView, QuickCheckInView, BreathworkView, WatchPulseTokens, LiveSetCoach, etc.), `PayaWidgets/*` (RecoveryWidget, LogNextSetIntent, bundle), `PayaWatchComplications/*`, and `Paya/WidgetSnapshotWriter.swift`.
Sweep: Watch floor is 13pt too: `.pulse(size: 8...12)`, `.caption2`, `.footnote`-as-regular -> 13pt semibold (`.system(size: 13, weight: .semibold)` if watch has no `Font.pulse(_)`; define watch tokens in `WatchPulseTokens.swift` with the same names `caption/bodySm/body/numeral` at the A.4 sizes). If a label does not fit, shorten the text or drop it; never shrink.
- Mirror section C (bands, words, hex, icon) into `WatchPulseTokens.swift` as `WatchState.recovery(_:)` and use it in ReadinessGlanceView:255-257 (Primed/Go easier -> Ready/Take it easier etc.). Widget: same mirror in RecoveryWidget.swift; replace the localisation dict key "Primed" with "Ready" (keep Turkish "Hazır").
- Text colours: add `textSecondary 0.78`, `textTertiary 0.62` to the watch token file; no text below 0.62; widgets use the A.2 hex values copied as literals.
- WidgetSnapshotWriter: write the band WORD from the new mapping (so widgets show the same word as the app); keep numeric value unchanged.
- Red: remove any use for low recovery/effort.
Acceptance: G1, G2, G3 (use the Watch/Widget Color names), G4, G5, G6 on `PayaWatch*`, `PayaWidgets`, `PayaWatchComplications`, WidgetSnapshotWriter; `grep -rn "Primed\|Go easier" "PayaWatch Watch App" PayaWidgets PayaWatchComplications Paya/WidgetSnapshotWriter.swift` = 0; `grep -rnE "size: *([0-9]|1[0-2])[,)]" "PayaWatch Watch App" PayaWidgets PayaWatchComplications` = 0.

---------------------------------------------------------------------------
## G. Final project-wide checks (moderator, after all 5 merge)
1. `grep -rnE "pulse\(size: *([0-9]|1[0-2])[,)]" Paya "PayaWatch Watch App" PayaWidgets PayaWatchComplications` = 0.
2. `grep -rn "Strain" Paya --include=*.swift | grep -v "//"` shows no user-visible hit.
3. `grep -rn "func scoreTint" Paya` = 1 (PulseSemantics.swift).
4. Owner pastes the Xcode build errors; fix the moment they appear (CLAUDE.md rule 4). First risks: `Font.Weight` array `contains` (Weight is Hashable, fine), `.monospacedDigit()` on Font (iOS 15+, fine), new file target membership.
5. Owner screenshots at default and AX2 override anything here about real size and colour.

---------------------------------------------------------------------------
## F. MARKET BENCHMARK (docs/design/11_market_benchmark.md): adopt now vs backlog

Owner scope: text, colour and copy fixes cover the WHOLE app (file map above). Benchmark items that are pure design-system or copy changes ride along in the packets. New features go to docs/BACKLOG.md (CLAUDE.md rule 1: they must not silently disappear; each gets one BACKLOG line with its rank).

### F.1 ADOPT NOW (inside the packets, no new feature code)
| Benchmark item | Packet | Why now |
|---|---|---|
| #1 type scale 6 steps, no 8-12pt, hierarchy by size | P1 (A.4/A.5), all | Same as our ruling. Conflict: benchmark says Hero 56-72; we use display 48 and timer 56 so rings do not overflow at 1.12x. Ours wins (layout safety, nothing compiled). |
| #2 tabular numerals everywhere + `contentTransition(.numericText)` | P1 helper; P2/P3 apply on live numbers (timer, set values, ring numbers) | One line per number; monospacedDigit already in `.timer/.value/.numeral`. Skip when Reduce Motion is on. |
| #3 rings: max 3 per screen, one colour per metric, never red | P3 (Home/Health), P1 ring | Matches decision B. Rule added: Home hero shows at most 3 rings. |
| #7 empty states: one sentence + one button, never blank ring/0% | P3, P4 | Matches CX rule. Ghost chart is optional; sentence + button is mandatory. |
| #8 colour as meaning, lighten violet text | P1 (aiText) | Already ruled (conflict 4). |
| #9 positive framing in a shared string helper | P1 adds `Pulse.positiveDelta(_:)` returning nil for negatives; callers P2-P4 use it | Enforces CLAUDE.md "never lead negative" in one place. |
| #10 Dynamic Type + Reduce Motion by default; ScaledMetric for icon boxes | P1 (Font), all packets (G8) | Ruled. `ScaledMetric` for icon boxes only where an icon box is touched. |
| #6 haptic map in one helper | P1 adds `PulseHaptics.tap/select/success/warning`; packets switch only call sites in files they already touch | 51 call sites exist; helper is tiny. Warning haptic only for errors. |
| #4 card anatomy and merge of 5+ overlapping load cards; radius | Spec merge stays in the screen packets (P3 Progress). Radius stays 24 (spec), not 16 | Spec (00_SPEC) already fixed 24; changing it now touches every card. |
| Accessibility row (VoiceOver labels, 6 reduce-motion) | all (G8) | Cheap while files are open. |
| History row: "Repeat this workout" | P2 if the button already exists, else backlog | Rank A but needs verification; do not invent UI blind. |
| Workout summary: PRs first, never a negative delta | P4 (SessionCelebrationView) | Already in packet. |
| Notifications cap (2 a day, 1 in CX) | P4 | We keep CX: max ONE a day, as an invite. Stricter and simpler for ADHD. |

### F.2 BACKLOG (new features; add to docs/BACKLOG.md with rank, not this round)
| Item | Rank | Reason to wait |
|---|---|---|
| Real monthly recap story + share (#1) | A | Big new screen; spec already plans "Month Wrapped"; build after tokens land so it is built right once. |
| Sleep: bedtime prompt + notification | A | Needs notification permission flow; depends on new sleep score (B.1) being merged. |
| Watch: show rep-counter confidence, one-tap fix | A | Needs real session logs; owner testing first. |
| Nutrition: "Repeat yesterday" + recents first row | A | Spec NUTRITION already lists it; P3 implements only if the button exists in PulseNutritionView, otherwise backlog. |
| Streak "life status" (illness, injury, holiday) (#5) | A (S effort) | Highest ADHD value of the new features; fits "forgiving streaks". First in line after this round. |
| Period logging and prediction (#2) | B (L) | Large, health-data, privacy review needed. |
| Recipe builder (#3) | B | Medium feature. |
| Per-exercise PR list and notes (#9) | B | Small; after Train packet (P2) is merged to avoid conflicts. |
| Smoothed weight trend default (#14) | B | Small; after P3 merge. |
| Warm-up flag in logging UI (#11) | B | Touches ExerciseCardView (P2 busy); next round. |
| Control Center control, StandBy, Lock Screen widget (#10) | B | New targets, not compiled here, risky. |
| Plan generation with visible "why" (#12) | B | Engine work; science review first. |
| Workout Buddy spoken/haptic (#6) | B | Must cite real data; Apple already ships it. |
| Share cards: PR card, streak sticker, 9:16 and 1:1 | B | After P4 restyles share/celebration. |
| Onboarding preview "your first day", HealthKit-after-why | B | Text/size sweep happens now; flow change later. |
| Settings regroup into 6 sections | B | Sweep now (P4); regrouping is a layout change, next round. |
| Coach on Home with real AI line (#7) | B | Spec has Coach card; AI wiring is separate. |
| Photo pose guides, slider compare (#13) | C | Low impact. |
| Social layer (follow, feed, challenges) (#4) | C | Biggest gap but largest effort; start share-only. Not for an owner who needs one clear thing. |
| TipKit tips (#15), paywall profile hero, water lock-screen/watch quick-add | C | Nice to have. |

Benchmark caveat respected: competitor claims are rival-sourced and many rows are (E) established practice; nothing from the benchmark overrides a safety, science or CLAUDE.md ruling.

---------------------------------------------------------------------------
## P1 API as built (Paya/PulseDesignSystem.swift, Paya/PulseKit.swift, Paya/PulseSemantics.swift)

Not compiled with SwiftUI. The pure logic (state, scoreTint, effortPlan, effortChip, text(on:), sleepScore, positiveDelta) was compiled and run on Linux with stubs; band edges, plan drops and score examples checked.

Tokens (enum `Pulse`, PulseDesignSystem.swift)
- `Pulse.textSecondary: Color` (white 78%), `Pulse.textTertiary: Color` (white 62%), `Pulse.textDisabled: Color` (white 40%, decoration only). Use: `.foregroundColor(Pulse.textSecondary)`
- `Pulse.aiText`, `Pulse.energyText`, `Pulse.vitalsText`, `Pulse.hydrationText`, `Pulse.criticalText: Color`. Use: `Text("Water").foregroundColor(Pulse.hydrationText)`
- `Pulse.onFill: Color` (0A0E1A). Use: `Text("Start").foregroundColor(Pulse.onFill)` on a bright fill

Type
- `enum PulseType { case timer, display, value, title, numeral, headline, body, bodySm, caption, label, micro }`
- `static func Font.pulse(_ t: PulseType) -> Font`. Use: `Text("Rest").font(.pulse(.caption))`
- `static func Font.pulse(size: CGFloat, weight: Font.Weight = .regular, design: Font.Design = .default) -> Font` (unchanged signature; now floors size at 13, weight at semibold under 15 and medium at 15-16, new Dynamic Type buckets and caps). Use: `.font(.pulse(size: 17, weight: .semibold))`
- `.label` is the same font as `.caption`/`.micro` (13 semibold); caps and tracking are NOT in the font: add `.textCase(.uppercase).tracking(0.5)` or use `PulseCapsLabel`.

Shared state (PulseSemantics.swift), signatures exactly as section C
- `enum PulseMetric { case sleep, recovery, effort, bodyStress, load }`
- `struct PulseState { let label: String; let color: Color; let textColor: Color; let icon: String; let sentence: String? }`
- `static func Pulse.state(_ metric: PulseMetric, _ value: Double) -> PulseState`. Use: `Pulse.state(.recovery, Double(score)).label`
- `static func Pulse.scoreTint(_ metric: PulseMetric, _ value: Double) -> Color`. Use: `.stroke(Pulse.scoreTint(.recovery, s), ...)`
- `static func Pulse.effortPlan(recovery: Double, acwr: Double?) -> (word: String, low: Int, high: Int)`. Use: `let plan = Pulse.effortPlan(recovery: r, acwr: acwr)`
- `static func Pulse.effortChip(effort: Double, plan: (word: String, low: Int, high: Int)) -> PulseState`. Use: `PulseStateChip(state: Pulse.effortChip(effort: e, plan: plan))`
- `static func Pulse.text(on c: Color) -> Color`. Use: `.foregroundColor(Pulse.text(on: Pulse.ai))`
- `static func Pulse.sleepScore(hours h: Double, deepPct: Double? = nil, remPct: Double? = nil) -> Int` (B.1; deepPct and remPct are 0-100 shares of total sleep). Use: `Pulse.sleepScore(hours: 7.3, deepPct: 14, remPct: 20)` returns 100 style whole numbers, no "%".
- `static func Pulse.sleepScoreIsDurationOnly(hours h: Double, deepPct: Double?, remPct: Double?) -> Bool`. Use: show "Based on sleep time only" when true.
- `static func Pulse.positiveDelta(_ v: Double) -> String?` ("+12%", nil for zero or negative). Use: `if let t = Pulse.positiveDelta(pct) { Text(t) }`
- `enum PulseHaptics { static func tap(); static func select(); static func success(); static func warning() }` (wraps `Haptics`; warning for errors only). Use: `PulseHaptics.success()`
- `View.pulseNumericTransition() -> some View` (rolling digits, off with Reduce Motion). Use: `Text("\(n)").pulseNumericTransition()`

PulseKit.swift
- `struct PulseStateChip: View { let state: PulseState }`. Use: `PulseStateChip(state: Pulse.state(.sleep, 72))`
- `PulseCapsLabel` now 13 semibold, caps, tracking 0.5, text uses `Pulse.text(on: tint)`. Signature unchanged.
- `TodayRingsHero` now uses `Pulse.sleepScore`, shows `Pulse.state(.recovery, ...).label` and `Pulse.scoreTint` for the Recovery ring, and says "Effort". The `band: String` parameter is kept (unused) so callers still compile.

NOTES FOR P2-P5
- P3: do NOT declare a second global `func sleepScore`. Call `Pulse.sleepScore(...)`, delete the old copies in SleepScoreCard. The acceptance grep `sleepScore(` will then show one definition (PulseSemantics.swift) plus call sites. Decision B.1 named SleepScoreCard.swift; it moved here because PulseKit (P1) needs it and cannot depend on a P3 file.
- `PulseVolumeDelta` no longer uses red for negative numbers (neutral textSecondary). `WaveProgressBar` default height 6 -> 8, track white 16%. `PulseChip` min height 44. `PulseEmptyState` button 17pt semibold, onFill text, 48pt tall.
- `Pulse.Motion.breathing` / `.glow` still loop forever: callers must skip them when Reduce Motion is on (all uses inside the 3 P1 files are guarded).
- New file is auto-included: the Xcode project uses synchronized folders (objectVersion 77), no pbxproj edit needed.
- New string keys for Tr (English text is the key): Great, Good, Fair, Short, Ready, Take it easier, Low, Calm, Normal, Elevated, Light, Steady, Building fast, Big jump, Effort, On plan, Above today's plan, Room for more, steady, easy, light, "Not updated, %@" and the sentences in section C.
