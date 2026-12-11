# CX review: feelings, colour, words (build 48, from code and strings; no screens seen)

Scope: how the app feels to someone with ADHD who is tired, sore or low. Method: read code and grep `Tr.t` strings. Screenshots from the owner will override anything here about real size and colour.

## 1. Evidence, and how strong it is

- **Cognitive load theory (Sweller)**: extra items, small print and repeated blocks cost attention. Strong. Fits "one hero action per screen".
- **Self-determination theory (Deci and Ryan)**: habits last when people feel in control and capable. Shaming words hurt. Strong in general, moderate inside fitness apps.
- **WCAG 2.2 and COGA guidance**: plain language, consistent placement, clear next step, no more than 3 flashes a second, contrast 4.5:1. Contrast is firm. COGA is guidance, not proof.
- **Colour**: red = bad is a learned Western habit, quick to read, but fails for colour-blind users (about 8% of men), so add words. Alarm fatigue (too many red alerts get ignored) is solid in clinical research. Transfer to consumer apps is plausible, not proven. Red lowering motivation is weakly supported.
- **Streaks**: loss aversion is strong in labs. Long-term health benefit of streaks is thin. Broken-streak guilt ("what-the-hell effect", diet studies) is plausible. Forgiving streaks are a reasoned choice.
- **Reading level**: grade 6 to 8 is the NIH and CDC plain-language target.
- **ADHD design**: little app-specific research. "One thing at a time" is clinical practice plus cognitive theory. Test with the owner.

## 2. Colour rules

Palette today (`PulseDesignSystem.swift`): positive green 4AE68A, warning/nutrition amber FFB547, critical red FF5A5A, recovery teal 3DD6C8, hydration blue 4A9BFF.

1. **Never show a low score in red.** Low recovery is not a fault or an emergency. It is information for today. A low score uses a calm cool colour (teal or blue, the recovery family) or soft amber, never red. Reserve red for real stop actions (delete, sign out, a hard error). Suggested bands for recovery and readiness:
   - 70 and up: green. "Ready".
   - 40 to 69: teal. "Steady".
   - Under 40: soft amber or blue-grey. "Rest day". Not red.
2. **Colour is never alone.** Pair every colour with a word ("Rest day") or an icon. The measurements doc says metric colours on tinted cards are 4.5:1 or just above for violet. Keep that as the floor.
3. **Colour = metric identity, not judgement.** The spec says "colour = metric". Keep it. Judgement (good, careful) comes from a word and one calm accent, not from a traffic light on every card.
4. **At most one amber or red element on screen.** More than one makes the screen feel like an alarm panel.
5. **Text colours.** Tertiary text (white 50%, 5.3:1) passes, but it makes small grey walls. Use tertiary only for decoration (dividers, timestamps), never for a sentence the user must read. Body text is secondary (70%) or primary.

## 3. Where the code breaks the colour rules

Low scores are red in several places:
- `ReadyToTrainCard.swift` line 9: under 40 returns `Pulse.critical`. Label "Take it easy" is kind, but the colour is not.
- `ReadinessTrendCard.swift` line 84: score under 40 is red.
- `WeeklyEffortCard.swift` line 115: score under 55 is red. This is a weekly effort number, so "low" there just means a light week.
- `AppState.swift` line 414: energy level 1 ("Low") is `.red`.
- `WorkoutIntensityScoreCard.swift` line 59: a high intensity score (75+) is red and labelled "Overreaching". This shames hard work. Use amber and "Big effort".

Fix: one shared function, `Pulse.scoreTint(_:)`, so every card uses the same bands and the red is gone.

## 4. Number first or sentence first

- **Home and rings**: number plus a plain word ("62 Steady"). Glanceable. Evidence: moderate.
- **Under the ring**: one sentence with the next step.
- **Detail screens**: sentence first, number second. "HRV 38" means nothing to most people.
- **Never lead with a negative number.** Show a change only when it is neutral or good. "Steady this week", not "Down 3".
- Missing data is never 0 or red. Show "No data yet" and one button.

## 5. Copy rules (grade 6 to 8)

1. Sentences under 15 words. One idea each. At most 2 sentences per caption.
2. Say what to do, not what is wrong: "Take it easy today", not "Recovery is poor".
3. No shame words: lapse, missed, failed, broke, bad, poor, overreaching, deficit, risk (see list below). Say "paused", "rest day", "light week".
4. Jargon gets a plain word or goes behind "Learn more": HRV, RPE, REM, ACWR, periodization, baseline, heuristic, suppressed, signature, clinician.
5. Say "you". Use contractions. Use active verbs.
6. Safety lines (see a doctor, do not change a dose) stay, but short and in one place at the end, not in every card.

## 6. Strings that break the rules

Taken from `Tr.t` (long, jargon, or heavy):

- "Run 30 alcohol-free days, then compare your HRV, resting heart rate and REM with this month's pattern." (`LifestyleInsightEngines.swift` 350). Three jargon terms, 19 words. Try: "Try 30 days without alcohol. Then see if your sleep and heart rate change."
- "Needs effort (RPE) logged on your sets and a session length. Sleep delay is estimated from in-bed time and is rough." (509). Try: "Log how hard each set felt. We use it to guess how workouts change your sleep."
- "A lapse means 2 or more days with no meal, drink or check-in logged. Days you simply forgot to log count the same as days you skipped." (795). Wording "lapse" and "skipped" is shaming, and the sentence is 28 words. Try: "A pause is 2 or more days with nothing logged."
- "Your HRV is below your norm and you're reporting real soreness — both signals agree, this is a genuine recovery day." (`ReadinessEngine.swift` 236). Jargon and a defensive tone ("genuine"). Try: "You feel sore and your body agrees. Today is a good rest day."
- "Your HRV is suppressed even though you feel fine — worth going easier today; subjective feel can lag objective recovery." (240). Try: "You feel fine, but your body is still catching up. Go a little easier."
- "HRV trend below baseline (%@)" and "High flare risk detected" (`RecoveryAdjuster.swift` 318, 197). Alarm wording. Try: "Your body needs a bit more rest" and "A flare may be more likely today".
- "Consider a rest day, fluids ... Ask your clinician ... Contact a clinician if..." (`ConditionEnginesA`): three messages in one block. Split action from safety line.
- Labels "Overreaching", "Moderate", "Strain" (`WorkoutIntensityScoreCard`, `ReadyToTrainCard`, `PulseKit.swift` 120, `StrainAndHabits`). The spec says rename Strain to "Effort", but the code still has "Strain" in 3 places. Fix the label and the rest of the app together.
- Many Lifestyle-engine captions run 25 to 45 words in small grey text.

Good examples to copy: "Hit your weekly goal to start a streak. Rest days are fine." (`HomeComponents.swift` 302). Short, kind, forgiving.

## 7. Text density and size

- About 1,290 uses of `.pulse(size:)` under 13pt remain, plus about 1,070 system caption fonts and 1,260 uses of faint tertiary grey (measurements doc). They sit in Health/Progress folds, detail sheets, Settings, widgets. Likely cause of the owner's complaint.
- Rule: 13pt minimum, 15 to 17pt for sentences the user must read, at most 3 lines per card, the rest behind "Learn more". Test the largest Dynamic Type (`PulseFontScale` scales only partly).
- Progress has 40+ cards: the biggest load in the app. Follow the spec cut.

## 8. Motion and flash

- Only 3 files check `accessibilityReduceMotion`, yet `repeatForever` loops exist (`PulseDesignSystem.swift` 111 to 206, `LiveHRPill.swift` 17 and 70). Every loop must stop under Reduce Motion.
- `LiveHRPill` pulses every 0.6 s (under the 3 per second limit, but busy next to numbers). Slow to 1 s.
- Celebrations: once, under 2 seconds, skippable, no sound by default. No auto-advancing carousels.

## 9. ADHD-friendly checklist

1. One hero action, same place every time.
2. Next step is a verb button ("Start Push day", "Log food").
3. Empty state = one sentence and one button.
4. One name per thing (Readiness vs Recovery, Strain vs Effort).
5. Forgiving streaks: count weeks, allow rest days, one freeze a month. If broken: "Welcome back. Start a new week." Never show the lost number.
6. Prefill defaults ("Repeat yesterday", last weight). Gentle haptic timers, no alarms.
7. Detail one tap down. Collapsed rows show a one-line summary.
8. Max one notification a day, framed as an invite. `NotificationCenterView.swift` 119 and 195 use red for badge and `.flareRisk`. Use a calm accent.
9. Lead with wins on payoff screens (already in spec).

## 10. Priority list

1. One shared `scoreTint`, no low-score red (section 3).
2. Lift text under 13pt and drop tertiary grey for sentences.
3. Rewrite the strings in section 6, ban shame words.
4. Finish Strain to Effort and Readiness to Recovery in code.
5. Reduce Motion on every loop.
6. Check against the owner's screenshots.

Honest limits: nothing was compiled or rendered. Research cited is general, not ADHD-specific.
