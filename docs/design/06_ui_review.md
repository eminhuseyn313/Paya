# 06 UI review: text size, weight, colour, contrast

Source: code only (no rendered screens). Numbers from 05_measurements.md plus my own greps and WCAG maths. Contrast values marked "~" are estimates from hex; verify with screenshots.

## 1. Diagnosis (what the owner is seeing)

1. About 1,270 uses of `.pulse(size: 8..12)` plus about 1,070 uses of `.caption/.caption2/.footnote`. Many sit on tinted cards, in light-on-dark, at weight regular/medium. That is the "text too small and too faint" feeling.
2. `Font.pulse(size:)` maps every size under 17 to `.footnote` scaling and caps growth at 1.35x. So a 9pt label never reaches a readable size at large Dynamic Type, and 10-12 all scale the same way (no hierarchy kept).
3. `textTertiary` is white 50% (5.3:1 on canvas, 4.6-4.9 on 12% tint). It passes AA by a hair, then fails the moment a card tint, glow or blur sits behind it. `isFresh ? ... : textTertiary` and `color.opacity(0.5/0.6)` text (e.g. PulseKit 8pt label at 0.6 opacity) are below 4.5:1.
4. `Pulse.ai` (#8B7BF7) as text is about 4.5:1 on a tint: borderline, and it is used as foreground about 155 times.
5. State is often shown by colour only (positive/critical/warning, ring colours).

## 2. Evidence base

- Apple HIG (iOS): default body 17pt; smallest system style (caption2) is 11pt; Apple says do not go below 11pt. The spec's 13pt floor (footnote) is a sensible house rule for a gym app used at arm's length while sweating.
- WCAG 2.2 SC 1.4.3: 4.5:1 for text under 18pt (or 14pt bold); 3:1 for large text and SC 1.4.11 non-text (rings, icons). SC 1.4.1: colour must not be the only cue. SC 1.4.4: text scales to 200%.
- Dark mode: light text on dark glows and spreads (halation/irradiation), especially for people with astigmatism (about half the population). Mitigations: do not use pure max-contrast for long text, but do raise weight, size and letter-spacing for small text. Thin strokes erode first. Use weight 500+ (medium) for anything under 15pt on dark. Never regular under 13pt.
- Small caps labels: tracking +0.4 to +0.8pt and uppercase need MORE size, not less (all-caps reduces word-shape recognition). Minimum 12pt semibold with 0.5pt tracking; this app's rule says 13.
- x-height: SF at 13pt has x-height about 6.9pt; at 11pt about 5.8pt (about 16% smaller). Rounded design (`.rounded`) has lower contrast of letter shapes; keep rounded for numerals/headings only, use default design for sentences.
- Line height: body 1.35-1.45x; captions 1.3x; large numerals 1.0-1.1x. SwiftUI default is tight for multi-line: add `.lineSpacing(2)` on 13-15pt paragraphs.
- Health apps benchmarks: Apple Fitness (min 13pt, labels semibold), Whoop (secondary 14pt medium, strong tint contrast), Oura (11pt only for axis ticks), Strava (12pt min, 600 weight on dark).

## 3. Proposed type scale (9 tokens, replaces ad-hoc 8-12)

Floor is 13pt. Nothing below. Each token maps to a real text style so Dynamic Type works properly (use `Font.system(.style)` or `relativeTo`, not the footnote bucket).

| Token | Size | Weight | Text style (Dynamic Type) | Line height | Where |
|---|---|---|---|---|---|
| `display` | 56 | bold rounded | largeTitle (cap 1.12) | 1.0 | Hero score, ring centre, big timer |
| `title` | 28 | bold rounded | title1 (cap 1.2) | 1.1 | Screen/hero titles, big stats |
| `headline` | 20 | semibold | title3 | 1.2 | Card titles, sheet titles |
| `body` | 17 | regular/medium | body | 1.4 | Sentences, coach text, form rows |
| `bodySm` | 15 | medium | subheadline | 1.35 | Row titles, button labels, values |
| `caption` | 13 | medium | footnote | 1.3 | Secondary lines, units, hints |
| `label` | 13 | semibold, tracking +0.5, caps | footnote | 1.2 | PulseCapsLabel, section tags |
| `micro` | 13 | semibold | footnote | 1.2 | Tab bar, chart axis ticks, chips, badges |
| `numeral` | 22-36 | bold rounded, monospacedDigit | title2 | 1.0 | Metrics, set weights/reps |

Notes:
- `caption`, `label`, `micro` are all 13pt on purpose: differences come from weight, caps and colour, not from going smaller. That keeps the "13pt+" rule and gives hierarchy.
- Dense tables (set logger, chart axes): 13pt medium is the minimum; if space is short, drop columns or abbreviate, do not shrink.
- Weight rules: regular only at 15pt and above and only in primary/secondary colour; 13-14pt must be medium or heavier; 8-12pt on tint is banned.
- Dynamic Type: let `body`, `bodySm`, `caption` scale to accessibility sizes (cap 1.6x, up from 1.35). Keep `display`/`numeral` capped at 1.12-1.2 so rings do not overflow. Add `.minimumScaleFactor(0.85)` plus `lineLimit` only on numerals, never on sentences.
- Implementation: change `Font.pulse(size:)` buckets to: >=40 largeTitle, >=28 title1, >=20 title3, >=17 body, >=15 subheadline, else footnote; or better, add `Font.pulse(_ token: PulseType)`.

## 4. Colour token fixes (exact values)

Canvas #0A0E1A, surface #141824. Luminance maths per WCAG.

### 4.1 Neutral text

| Token | Now | New | Contrast (canvas / 12% tint card) |
|---|---|---|---|
| textPrimary | white | white (keep; use for numbers/titles) | 19 / 16 |
| textSecondary | white 70% | white 78% | ~11 / ~9.5 |
| textTertiary | white 50% | white 62% (#9EA1AA-ish blend) | ~7 / ~6 (was 5.3 / 4.6) |
| textDisabled (new) | n/a | white 40% | ~3.5: ONLY for disabled/decoration, never information |

Rule: tertiary is the lowest allowed for any readable text. Remove all `Color.white.opacity(<0.6)` used as foreground (about 15 hits) and `color.opacity(0.5-0.7)` used as text. For stale/"not fresh" states use tertiary plus a "Not updated" word or clock icon, not dimming to 0.5.

### 4.2 Metric colours as text (on 12% tint cards)

Colour is for fills, rings and icons. For TEXT use a lightened "text-on-tint" variant, 7:1 target on a 12% tint card (AA enhanced; helps halation).

| Metric | Fill colour (keep) | New `xxxText` token | Contrast on tint |
|---|---|---|---|
| ai/violet | #8B7BF7 (4.5) | #B8AEFF | ~7.5 |
| energy | #FF6B3D (5.4) | #FF8A63 | ~7 |
| vitals | #FF5A8A (5.2) | #FF7FA5 | ~7 |
| hydration | #4A9BFF (5.2) | #78B4FF | ~7.5 |
| critical | #FF5A5A (5.0) | #FF8080 | ~7 |
| recovery | #3DD6C8 (7.7) | keep | 7.7 |
| nutrition/warning | #FFB547 (8.0) | keep | 8 |
| positive | #4AE68A (8.5) | keep | 8.5 |

Implementation: add `Pulse.aiText`, `energyText`, `vitalsText`, `hydrationText`, `criticalText` and a helper `Pulse.text(on: Color)` returning the right variant. Rule: `.foregroundColor(Pulse.ai)` on text becomes `Pulse.aiText` (155 sites for ai alone). Icons and rings keep the saturated fill (needs only 3:1).

### 4.3 On-fill text
- Text on a solid metric fill (buttons, chips): use #0A0E1A (canvas) on bright fills (recovery, nutrition, positive, energy: 8-11:1). On ai/violet fill use white only at 17pt+ bold, else the lightened fill with canvas text. Check: white on #8B7BF7 is ~3.4, fails for small text.
- Primary buttons: label 17pt semibold, 44pt+ high.

### 4.4 Surfaces
- Tint opacity max 12% for text cards; if a glow/radial gradient sits behind text, cap at 8% there or place text on a plain `surface` layer.
- Borders/dividers: white 10-14% (decorative, exempt). Chart tracks white 8% are fine (non-text).

## 5. Colour as meaning (colour-blind safe)

About 8% of men have red-green deficiency; critical #FF5A5A vs positive #4AE68A can look alike in luminance. Rules:
1. Every state has colour AND icon AND word: positive = checkmark.circle + "Good"; warning = exclamationmark.triangle + "Watch"; critical = exclamationmark.octagon + "Low/High". Never a bare coloured dot or number.
2. Trend: arrow glyph (up/down) plus sign, not green/red only. Never lead with a negative number (CLAUDE.md); show the plain-word state first.
3. Rings and bars: add the number or label next to them; add a distinct end-cap/marker for the target.
4. Charts with 2+ series: differ by lightness AND shape/dash/marker; do not pair critical with positive adjacent.
5. Positive (#4AE68A) vs recovery (#3DD6C8) are close; never show both side by side without labels.
6. Check with Xcode "Color Filters" simulator (Accessibility Inspector) for deuteranopia.

## 6. Mapping table for the sweep (old -> new)

Only the size and weight change; keep the colour change in 4.1/4.2 as a second pass.

| Old call | New token | Note |
|---|---|---|
| `.pulse(size: 8)` | `caption` or `micro` (13 semibold) | Ring status labels, orbs. Shorten text or drop the label if it does not fit. |
| `.pulse(size: 9)` | `micro` (13 semibold) | Chevrons/badges: use SF Symbol 13pt, not text. |
| `.pulse(size: 10)` | `micro` or `label` if caps | Chart ticks, tab/chip text. |
| `.pulse(size: 11)` | `caption` (13 medium) | Units, hints. |
| `.pulse(size: 12)` regular/medium | `caption` (13 medium) | Secondary lines. |
| `.pulse(size: 12)` bold/semibold caps | `label` | PulseCapsLabel, card eyebrows. |
| `.pulse(size: 13)` regular | `caption` (medium) | Add weight. |
| `.pulse(size: 14)` | `bodySm` (15 medium) | Row titles. |
| `.pulse(size: 15)` | `bodySm` (15 semibold if title) | Keep. |
| `.pulse(size: 16-18)` | `body` (17) | Sentences. |
| `.pulse(size: 19-24)` | `headline` (20) / `numeral` | |
| `.pulse(size: 28-34)` | `title` | |
| `.pulse(size: 40+)` | `display` | |
| `.caption2` (11) | `caption` (13 medium) | |
| `.caption` (12) | `caption` | |
| `.footnote` (13 regular) | `caption` (add `.fontWeight(.medium)`) | |
| `.subheadline` (15) | `bodySm` | |
| `size * 0.14` / `0.28` computed | `max(13, size*k)` | PulseKit ring text: clamp at 13. |
| `foregroundColor(Pulse.ai)` on Text | `Pulse.aiText` | Repeat for energy/vitals/hydration/critical. |
| `textTertiary` on tint | keep name, value changes to 62% | Automatic. |
| `.foregroundColor(color.opacity(<0.8))` on Text | `Pulse.<metric>Text` | |

Watch app: floor 13pt too (watchOS HIG min about 12; use `.caption2` = 12 at most for tertiary, otherwise `.footnote` 13 and up); 52 small sites in ContentView.

Grep to verify after sweep: `grep -rnE "pulse\(size: *([0-9]|1[0-2])[,)]" Paya` returns 0; `grep -rnE "\.caption2" Paya` returns 0.

## 7. Files with most sub-13pt text

`.pulse(size: 8..12)` counts (grep):

| # | File | Count |
|---|---|---|
| 1 | PayaWatch Watch App/ContentView.swift | 52 |
| 2 | Paya/ExerciseCardView.swift | 51 |
| 3 | Paya/TrainView.swift | 46 |
| 4 | Paya/ActivityDetailView.swift | 33 |
| 5 | Paya/DashboardView.swift | 30 |
| 6 | Paya/GlucoseInsightsCard.swift | 27 |
| 7 | Paya/SymptomDietPlanView.swift | 20 |
| 8 | Paya/CorrelationInsightsCard.swift | 20 |
| 9 | Paya/TidyDaysView.swift | 18 |
| 10 | Paya/LifestylePlanView.swift | 18 (tie: GLP1CompanionCard 18) |

System small styles (`.caption/.caption2/.footnote`) top files: NutritionView 48, SettingsView 42, GymBrainCard 37, LifestyleInsightsCard 34, OnboardingView 32, PersonalHealthView 28, ConditionInsightsCard 24, SessionEditView 22. Combine both lists when planning the sweep order; ExerciseCardView and TrainView matter most because they are used mid-workout.

## 8. Order of work

1. Tokens first: new `PulseType` scale, `textSecondary/Tertiary` values, `xxxText` colours (one file, fixes many screens automatically via tertiary).
2. Change `Font.pulse` buckets so sizes 15-17 keep hierarchy and caps are 1.6 for text.
3. Mechanical sweep with the table, in-workout screens first.
4. Add icon+word to state indicators.
5. Screenshot check at default and at "Larger Text" AX2 (the owner's screenshots will tell us which items remain).

Not compiled here; all contrast values are computed from hex, not measured on device.
