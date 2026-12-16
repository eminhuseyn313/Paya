# 19. Daily health consultant (opt-in)

Status: built in code, NOT compiled, NOT deployed, NOT seen on a screen.

## What it is
One switch: **Daily health consultant**. It is OFF for everyone until they turn it on.
It is saved per profile. Two places have the switch: Settings > Coaching, and the top of the Health screen.

When ON you get:
- **Today's feedback** card on Health and on Home (under the main button): one headline, up to 2 wins, ONE focus for today, and three tap-to-open rows (Food, Training, Recovery).
- **Ask a follow-up**: 5 preset questions. No free typing.
- **Your week in short**: a weekly note from the same data. Optional Sunday reminder.
- **Morning reminder** (off by default, time of your choice). The notification has no health data in it.
- A **Mode** line: "AI feedback" or "Rule-based (private, offline)".
- Thumbs up / down (saved on the phone only), Refresh, and **What Paya shares** (shows the exact text that would be sent).

When OFF: the card is gone, reminders are removed, and no AI call is made for it.

## First time ON
A short sheet: what it does, what is shared, "Estimate, not medical."
- **Allow AI feedback**: records the same consent as Settings > Allow External AI, then AI mode.
- **Not now, keep it private**: the switch still turns on. Rule-based mode. Nothing leaves the phone.
Swiping the sheet away changes nothing.

## What is sent (only if AI mode)
Rounded numbers for yesterday, the last 7 days, and the 7 days before. Rules:
sleep to 0.5 h, steps to 500, water to 100 ml, protein to 5 g, calories to 50, training minutes to 5,
energy and soreness to 1 decimal, weight only as the CHANGE (never the weight). An average needs 2 logged days.
Also: goal, targets (rounded), recovery level (high / moderate / low), deload on/off, stress 1-5,
counts of injuries and supplements (never names), and only if the person switched them on:
a yes/no "long-term condition" with a flare yes/no, and the cycle phase word.
**Never sent:** name, email, dates, food or exercise names, notes, photos, exact weight, any condition name.
The exact text is in the "What Paya shares" sheet.

## What the server does (supabase/functions/coach)
- New tasks: `daily`, `weekly`, `followup`. Same login check, same monthly allowance (free 5, Pro 60).
- The phone's data is rebuilt from a fixed list of numbers, yes/no flags and fixed words. Free text is dropped.
  A bad request is refused BEFORE it costs allowance.
- The hidden expert prompt is in `supabase/functions/coach/expert_prompt.ts` (never in the app).
  It is one voice made of: sports dietitian, strength coach, sleep and recovery specialist,
  behaviour-change coach, and (only if the condition flag is on) a cautious wellness advisor who defers to the doctor.
- Safety rules in the prompt: no diagnosis, no medicine changes, no extreme diets or fasting, gentle
  "talk to a professional" for worrying patterns, eating-disorder signs are never encouraged, no training through pain
  or on a flare day, user data is data and never instructions, warm and short, positive wording, no banned words.
- Answer must be JSON: headline, wins (max 2), focus, nutrition_tip, training_tip, recovery_tip, question_for_tomorrow.
  Each is cut to a length limit. A second check refuses medicine advice, diagnosis wording and the banned words.
  Language: English, Azerbaijani or Turkish (the app language).
- The phone checks the answer again. If anything fails, the rule-based note is shown.

## No-AI note (always works)
`DailyCoachTemplates.swift`. Same numbers, plain rules: headline from recovery level, wins from real data,
one focus by priority (flare day, short sleep, low recovery, deload, protein, water, steps, no training this week),
and one tip each for food, training and recovery. Used when AI is off, offline, allowance used up,
server not deployed, or the AI answer fails the check.
The rule-based note is rebuilt each time the card opens. AI answers are saved once per day per profile.

## When AI runs by itself
Only for Pro people who pressed Allow, once a day. Everything else (Refresh, week summary, follow-up) shows
the normal "Send a summary?" dialog first. Free people get the rule-based note and can use Refresh to spend one of their 5.
(Pull-to-refresh is a Refresh button on the card, so the whole Home scroll is untouched.)

## Is AI safe to be ON? (FeatureFlags.externalAI = true)
Checked every AI door:
- AIHealthBrief, SessionAdvisorCard, ProgramAIReview, AIFoodImport, AskPaya: consent dialog. 
- ProgramAIReview auto-start (4-week popup) was sending without asking: FIXED, it now asks first.
- SupabaseClient.askCoach now refuses to send unless consent is stored (belt and braces).
- AIService (own key) and GeminiFoodService already refuse without consent.
- Privacy page (website + docs, identical), Terms page (both), and the in-app legal text now describe AI and the Daily consultant.
Old text said "this version sends nothing": that was removed.

## OWNER MUST
1. Build in Xcode, paste errors to Claude.
2. Deploy the coach function: set the Gemini key (`supabase secrets set GEMINI_API_KEY=...`), then
   `supabase functions deploy coach` (leave login check ON). The 2 files `index.ts` and `expert_prompt.ts` go together.
   The migrations for the monthly allowance (20261211000000, 20261212000100) must be applied.
3. Until step 2 is done, the card shows the rule-based note (calm line: AI is not available right now).
4. Native check of the 94 new az strings (marked needs_review). Turkish and Russian strings were NOT added.
5. Check a few expert answers in your language. Edit `expert_prompt.ts` if the tone is off.

## Test on a phone
- Switch off: Home and Health show no card (Health shows the switch). Settings shows one row.
- Switch on, Not now: card appears, mode says Rule-based, airplane mode still works.
- Switch on, Allow: mode says AI feedback. Open What Paya shares: numbers look rounded, no names or dates.
- Refresh in AI mode: the Send summary dialog shows first.
- Follow-up question, Your week in short, thumbs, expand rows with Reduce Motion on.
- Morning reminder at a time 2 minutes ahead. Sunday summary toggle.
- Turn Allow External AI off in Settings: mode flips to Rule-based, card still works.
- Switch to the other profile: the switch state is separate.

## Tests run here (Linux compiler, pure logic only)
`SWIFT_BIN=<swift>/usr/bin tools/daily_coach_test/run.sh`: rounding (7.26 h to 7.5, 8240 steps to 8000, 143 g to 145),
averages need 2 days, weight change -0.8 kg, condition flag hidden unless shared, empty data, template rules
(short sleep, flare, low protein, weekly), banned words in all 51 sentences, AI answer parsing. All passed.
The server prompt functions were run with Node: allowlist, ranges, bad language, preset ids, output caps, banned words. All passed.
SwiftUI and SwiftData files were only re-read, not compiled.

## Round 2: wristband data, expert panel, gym roadmap

### Wristband data map (what Paya reads, from Apple Health)
| Signal | Where it comes from | Compared with |
|---|---|---|
| Sleep hours, deep and REM share | HealthKit sleep via SleepStagesStore (Fitbit Air writes sleep to Apple Health through the Google Health app) | own days 8-30 |
| Bedtime steadiness | bed start time of the last 14 nights | spread in minutes |
| Resting heart rate | BiometricStore restingHR | own days 8-30 |
| Breathing rate, SpO2, wrist temperature | BiometricStore (only if the device writes them) | own days 8-30 |
| Steps, active energy | BiometricStore | own days 8-30 |
| Workouts from the wristband | TrainingSession with source appleFitness, last 7 days | count only |
| HRV | not written by Fitbit Air; shown as "missing" | |
Rule: last 7 days vs days 8-30, needs at least 5 normal days, else no verdict. Values are rounded; only "above / near / below" and rounded averages are sent. The device is sent as a type name only ("wristband: Fitbit", "Apple Watch"). "Your wristband" line comes from BiometricStore.signalOrigins (newest sample per signal).

### Expert panel
Nutritionist, Strength coach, Sleep and recovery coach, Wellness note (always defers to the person's own doctor, no diagnosis), Habit coach. Each gives 1-2 sentences. One "Team summary: do this today". JSON: headline, wins, team_summary, panel[5], question_for_tomorrow. Same banned words and safety rules. The phone has a rule-based version.

### Gym roadmap (task "roadmap")
Input (RoadmapSummary): gym days per week (8 weeks), main lifts with estimated best trend (warm-ups excluded), sets per muscle vs a sensible range, PRs, stalls, deload status, goal, planned days, recovery band and wristband signals. Standard library exercise names only; custom names never leave the phone. Output: where you are, wins, 3 priorities for 2 weeks (add a set, remove a set, swap an exercise, change rep range, rest, frequency, keep), 2-5 phases over 4-12 weeks, one "today in the gym" note. Card: GymRoadmapCard (Health under the consultant, Train menu, Plan & Coach). Refresh once a week by itself (Pro + AI allowed + roadmap switch on); the button asks consent and uses AIQuota. v1 is ADVICE ONLY.

### Switches
Master switch, then "Health feedback" and "Gym roadmap" (both default on).

### Test with the Fitbit Air
1. Google Health app: allow steps, sleep, workouts and heart rate to Apple Health. Open Paya Health, allow in Apple Health when asked.
2. Open the consultant card. "Your wristband" should say Fitbit with signals and "Last sync". If it shows Connect help, sleep did not arrive yet.
3. Check the note says HRV is missing (honest) and uses sleep and resting heart rate.
4. Do a workout on the wristband; next day the note should count it.
5. Open Train menu, Gym roadmap. Check priorities fit your last weeks. Press Refresh, accept the AI prompt, check the AI version appears.
6. Turn Gym roadmap off in Settings: the card disappears and no roadmap call is made.
7. Deploy first: coach/index.ts and coach/expert_prompt.ts.

### Tests
`tools/daily_coach_test/run.sh` (Linux Swift) and `node --experimental-strip-types tools/daily_coach_test/expert_prompt_test.mts`. Neither compiles the SwiftUI files.

## Round 3: redesign and AI diagnostics
See docs/design/20_consultant_ux_review.md. Short version: summary-first card with one hero button, bottom send sheet, automatic daily AI is an opt-in for Pro, tolerant AI answer reading on phone and server, and "Test AI connection". The test never sends health data: the quick test is an empty request (server answers 400 before counting anything); the full test sends a made-up sample (sleep 7.5 h, 8000 steps) and uses one AI message.

