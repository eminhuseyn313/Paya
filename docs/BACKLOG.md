# Paya backlog — every request, with status

> **Single source of truth from Dec 24: the master list https://claude.ai/artifact/GHgYDkL3kHAAu1C7vnavsj (copy: /mnt/project-files/paya-backlog/MASTER-BACKLOG.html). This file keeps the history.**


Rule: nothing leaves this list unless it is built. Status: DONE (built, needs your device test) / IN PROGRESS.

## Watch
- Sensor cues, rep suggestions, rest tips, set timing, per-exercise trust cutoff — DONE
- Gyro/gravity orientation logging — DONE (logging only; exercise recognition needs your real logs)
- Exercise recognition — DONE: learns each exercise's motion fingerprint from your own confirmed sets (needs 3 per exercise), then asks "Looked like X. Switch?" when a set looks clearly like another exercise. Never switches by itself. Gets better the more you train; Diagnostics logs help me tune it.

## Training
- Per-set weight suggestions + reason — DONE
- AI program review + 4-week popup + session-length limit — DONE
- Check-up fix (23 Dec, owner report: opened by itself every launch, 0 / 0 / 0 "on track" with 59 workouts, endless spinner) — DONE, needs your device test:
  - Counts fixed: "Ready" looked only at the 2 newest sessions of any kind (Apple Health walks/runs filled them); "Gaps" hid every gap whose day already had 7+ exercises; top-6 cut and walk-inflated session count removed for the Check-up.
  - Too little data (under 3 logged workouts in 4 weeks) now says "Not enough data yet", never "on track".
  - No auto-open on launch. Made in the background (launch, back to app, after a workout), cached per profile + language; Home shows a small "Yoxlama hazırdır" pill at most once a day when there is something new; ✕ hides it for the day. Train tab menu still opens it.
  - Coach text: Apple on-device model with a strength-coach prompt and the real 4-week facts; Paya's own rules in az/tr/ru/en when the model is off or does not write the language (Azerbaijani).
  - 4-week popup (FourWeekReviewPrompt) kept in code, no longer triggered.
- Monthly muscle progress, anatomy picker, What's New — DONE
- Exercise library +190 exercises, ~440 search aliases — DONE

## Training UX (UX + UI expert reviewed)
- Program Check-up redesign: one headline, 3 summary tiles, grouped cards, quiet AI row, info sheet for sources — DONE
- Anatomy figure lights up hip abductors, forearms, lower back, traps, adductors — DONE
- Tap-a-muscle exercise picker (List/Body toggle when adding exercises to a program day) — DONE

## Insights
- AI health brief (training, sleep, protein, weight, HR recovery, BP) — DONE
- Mood/energy vs food and sleep correlations — DONE (this round)

## Share
- 20 designs, rotation, tone — DONE
- PR + streak triggers — DONE (this round)
- Azerbaijani for share text — DONE (this round, needs native review)

## Food
- Recents + water on top, post-workout fuel, close-the-gap — DONE
- Weekly strip, copy yesterday, protein hint, micronutrients, weight trend, Siri log protein — DONE
- Search as you type — DONE
- Favorites — DONE (this round)
- Budget-aware protein — DONE (this round)
- AI estimate ranges + quick-fix chips — DONE (this round)
- Recipe importer + restaurant dish estimate (AI) — DONE (this round)
- Meal timeline by time of day + one saved-meal system — DONE (this round)

## Session days + naming (build 33)
- Duplicate days: dedupe on open, restore no longer duplicates, delete keeps shared exercise list — DONE
- "Fix my days" button (removes doubles, restores exercises from your cloud backup) — DONE
- Friendly day names instead of Session A/B/C (auto from muscles; you can rename) — DONE
- Day picker shows name + weekday; manager card icon instead of letter — DONE

## Progress tab (build 33)
- Never leads with a drop; shows consistency instead — DONE
- "This week" ring + next-up day at top — DONE
- 6 tabs -> 3 + More menu — DONE

## Train + Progress finish (build 35)
- Start button reads "Start <day name>"; "..." menu already holds plan, days, library, past workout — DONE
- Day letters (A/B/C) replaced by names/icons on Dashboard, Today card, Train picker, templates, Tidy — DONE
- Progress: latest personal record hero card — DONE
- Progress: week review share (existing "This week" share card, on Overview) — DONE
- New-record notification (once per record) — DONE

## Open ideas
- None queued. Add new asks here.

## Train tab + watch coaching (build 37)
- Train: bigger day picker (Today / Done this week), 3 large stat tiles, "Last: 60 kg x 8" on every exercise row — DONE
- Watch live coaching: live rep counter + soft tap per rep, range-of-motion shrinking cue, uneven tempo cue, steady-tempo praise, lower trust gate (0.6) — DONE
- Phone shows the same new cues — DONE
- CLAUDE.md: rules for Claude (never ignore the owner) — DONE

## Train tab — big pass 2 (build 38)
- "This week" strip: 7 day dots, done / planned / today, "2 of 4 done" — DONE
- Today muscle map: front + back figure with today's muscles lit, muscle names listed — DONE
- "Done by about 19:40" finish estimate — DONE
- Workout first: Plan & Coach + Tidy days moved under the exercise list — DONE

## Design pass from reference screens (build 39)
- Month Wrapped: workout-frequency bubble calendar with month arrows, colours per workout type, tap-to-filter — DONE (Progress > Overview)
- Energy balance + macro donut + fibre card — DONE (Nutrition > Insights)
- Already in app (kept): readiness ring hero, training-load zones (ACWR), cycle card, watch live coach
- Strain score + daily call (Train hard / light / Rest) with range — DONE (Home > More for today)
- Habit grid, 6 months, Workouts + Protein goal, streak + best — DONE (Progress > Overview)
- Sleep score ring + coach tip — DONE (Health tab)
- Widgets: Recovery, Nutrition, Hydration, Training already exist — kept
- Widgets upgraded: Nutrition = protein + calorie rings, Hydration = water ring, Training = exercise count + workouts this week (N of M), dark look. Details in docs/design/04_widgets.md — DONE (not compiled)
- Open: widget does not refresh right after logging water/food (only on dashboard load)
- Stress card (HRV + resting HR vs your own baseline, 7-day bars, honest 'estimate' note) — DONE (Health tab)
- Watch rest screen: +30s and Skip buttons side by side — DONE (build 42)

## Visible redesign pass (build 43)
- Home: Virtual Coach card + Strain, Sleep and Stress cards always visible under today's workout — DONE
- Health: Sleep + Stress cards right under the hero — DONE
- Nutrition: Energy balance + macro donut under the rings on every section — DONE
- Progress: Month Wrapped + Habit grid right under the hero — DONE
- release.sh: reuses a finished build only if it is from the same code commit (stale builds were reaching TestFlight) — DONE

## Build 45: real redesign (design kit)
- PulseKit.swift: one card style (tinted gradient, light edge, shadow), caps labels, big score rings, vital tiles, per-tab coloured glow.
- Home: Recovery / Sleep / Strain rings hero + decision line; vitals as 2-column tinted tiles; workout card tinted.
- Every card using pulseSurface / pulseSurfaceGlow now uses the new style (Train hero, Progress, Health lists, week strip).
- Strain, Sleep, Stress, Wrapped, Macro, Habit cards use the same style.
- Each tab has its own colour glow (Home state, Train orange, Nutrition amber, Health pink, Progress green).

## Build 46: team redesign (benchmark + UX audit + product review, 4 developers, 1 reviewer)
- Docs: docs/design/00_SPEC.md, 01_benchmark.md, 02_ux_audit.md, 03_product.md.
- Home: Today hero (Recovery/Sleep/Effort rings + decision), one big action button, Coach card with Ask Paya, weekly streak card (rest days allowed), vital tiles, Stress. Removed: vitals orbs, driver strip, Why sheet, watch pill, journey banner, quick chips, duplicate focus/insight cards, DailyWhyCard from More.
- Train: week strip is the day picker (duplicate removed), 44pt targets, 13pt text, volume-vs-last only when positive.
- Nutrition: protein hero, one Log food button, Repeat yesterday, Log again chips, first-meal empty state.
- Health: hero action (sleep + Log how you feel), plain-word section titles, Connect Apple Health card, duplicate sleep tile removed.
- Progress: 3 panes + More (Records, Training load, History, Patterns), merged PR cards, plain load card, Month recap story header with Share, rest-days note.
- Fixed: literal \n in four background properties (compile errors from build 45).
- NOT done: PR-first finish summary (SessionCelebrationView untouched), watch 3-ring glance, story-style monthly push, ACWRCard small text, Home removed DailyWhyCard.

## Watch 3-ring glance
- Watch: Recovery / Sleep / Effort rings page after Today (TodayRingsGlanceView). Phone sends sleepScore + effortScore with readiness. "–" when no data. Azerbaijani pairs in docs/design/strings_watch.json — DONE (not compiled)

## Build 47
- Finish-workout screen: records first, neutral volume vs last time (never negative), muscles hit, Share, one Done button; extra stats behind "More details".
- Watch: 3-ring glance page (Recovery / Sleep / Effort), phone now sends sleepScore and effortScore.
- Still open: monthly recap push notification, widgets unverified, watch rep counter accuracy unproven.

- Monthly recap notification: 1st of month ~9:00 "Your <month> recap is ready" with workout count, opens Progress tab. Scheduled at launch and when app becomes active. Uses the Milestones toggle.

## Build 48
- Monthly recap notification (1st of month, 9:00, uses Milestones toggle, opens Progress).
- Widgets verified: all 4 existed; Nutrition/Hydration/Training upgraded to rings + week progress. docs/design/04_widgets.md.
- Rep counter: tested with tools/rep_sim (compiled with real Swift). Fixed under-counting on light motion and sets never ending on noisy wrists. 160/160 simulated sets exact, 0/30 false detections. Simulated only; real wrist unproven.
- Not possible here: simulator screenshots (no Mac connected to this session).

## Build 49
- Sweep done: P2-2, P3-1, P3-2, P4-1, P5 (text floor 13pt, no red on wellness, text-on-tint, copy). 60 new az strings merged.
- Watch complication + widget band label now say Ready/Good/Take it easier/Low.
- New: LoadVarietyCard (Foster monotony) in Progress > Training load.
- Screenshot lists: docs/design/12_screenshot_issues.md (batch 1 + 2).
- NOOP research: docs/design/15_noop_research.md.
- UNFINISHED (agents hit usage limit): P2-1 (Train batch 1), P3-3 (Home/Health batch 3), P4-2 (other screens batch 2), screenshot-fix map, localisation audit. Screenshot fixes S1-S11, H1-H5, D1-D3, HE1-HE6, N1-N10, T1-T7 NOT yet done.

## Build 50
- All 8 sweeps done. Screenshot fixes: Progress S1-S11, Health H/HE, Nutrition+Diet D/N, Train T1-T7 (see docs/design/12 and 16).
- New: Workout cost card, Variety card, watch Intervals timer, Breathwork calmer result.
- Reviewed by 4 read-through reviewers: no definite compile errors. NOT built. NOT seen on a screen.
- Still open: exercise names az, Intervals needs extended runtime, localisation audit (docs/design/14 not written), engine text built from English pieces, unused code removal.

- [B4] Progress screen: "Share report" (More menu) makes an A4 PDF (ProgressReportPDF.swift, ProgressReportView.swift). Watch Intervals now records as a HIIT workout so haptics keep going with the wrist down (toggle "Record as workout"). Not compiled.

- [B2] Health > Sleep: new "Sleep stages" card (hypnogram + past 30 nights, SleepStagesStore.swift, SleepHypnogramCard.swift) and Smart alarm card (SmartAlarmSettings.swift phone, watch SmartAlarmSession.swift + watch page "Smart alarm"). Not compiled, not tested on a watch.

## B3 (added)
- Inactivity nudge: InactivityNudge.swift, InactivityNudgePlanner.swift, InactivityNudgeCard.swift (Settings > Notifications). Off by default.
- Nutrition CSV import: NutritionCSVImporter.swift, NutritionImportView.swift (Settings > Data > "Import food log from CSV").

## Build 51
- Done: pro muscle map, sleep stages + past nights, smart alarm (watch arms before bed), inactivity nudge, nutrition CSV import, progress PDF report, intervals record as workout, ~660 new az strings (exercise names, citations, AI prompts stay English by owner choice).
- Review: 4 read-through reviewers, no definite compile errors. NOT built. NOT seen on a screen.
- Open: smart alarm ignores "use watch" toggle on watch; watch complication target may lack catalog; Siri phrases follow system language; MacroFactor .xlsx not supported; Charts may render blank in PDF (check on device).

## Release prep
- Minimum iPhone version lowered 26.5 -> 18.0 (owner agreed). tabBarMinimizeBehavior guarded; AI uses #available. Build and paste any errors.
- Release reports: release_prep/ (App Store, security, business, store visuals).

## App Store readiness fixes (release_prep/01)
- Privacy manifest rewritten (valid, all collected types, file timestamp C617.1) — DONE. Match App Store Connect privacy answers to it.
- Usage strings: one copy in Paya/Info.plist; duplicates removed from project file (iPhone app) — DONE.
- Privacy page rewritten (AI via Google Gemini, voice, Supabase, Open-Meteo, deletion, age 16+); website/ and docs/ identical — DONE.
- One shared AI consent dialog (Paya/AIConsent.swift: names Google Gemini, Allow / Not now) on AI brief, session advisor, program review, AI food import, Ask Paya — DONE. Ask Paya only asks while FeatureFlags.externalAI is on.
- Legal links use the .html form in AuthGateView and LegalDocuments — DONE. PaywallView still uses the old form (other dev owns it): change lines 257 and 264 to privacy.html / terms.html.
- Clear All Data now also wipes Medication, dose logs, BathroomLog, UserSupplement, custom sessions, day configs, meal templates, insights, experiments, narrative history (this device only; cloud = Delete Account) — DONE.
- Sign in with Apple token revocation on Delete Account — CODE DONE, NOT BUILT, NOT DEPLOYED. App sends Apple's code to new function `apple-link`; delete-account revokes the token (failure is logged, never blocks deletion).
  OWNER MUST (Supabase dashboard > Edge Functions > Secrets) set these 4 secrets:
  1. APPLE_TEAM_ID = your 10-character Apple Team ID (developer.apple.com > Membership)
  2. APPLE_KEY_ID = Key ID of a "Sign in with Apple" key (Certificates, Identifiers & Profiles > Keys)
  3. APPLE_PRIVATE_KEY = full text of that .p8 file (BEGIN/END lines included)
  4. APPLE_CLIENT_ID = Paya.Paya (the iPhone app bundle id)
  Then: run migration supabase/migrations/20261212000000_apple_tokens.sql, deploy `apple-link` and `delete-account`. Users who signed in before this update have no stored token (nothing to revoke until they sign in again).
- OPEN: coach Edge Function is NOT DEPLOYED (header of supabase/functions/coach/index.ts). AI cards fail until it is. The AI consent text says Gemini; Ask Paya text still goes through AIService (Claude/on-device) — check before turning externalAI on.

## Business model / StoreKit (release_prep/03, items 1-8, 12, 13, 15)
- Products: Yearly (7-day trial), Monthly, Lifetime; Family Sharing off; group "Paya Pro"; EN/AZ/TR names; scheme uses Products.storekit — DONE (needs your build + StoreKit test).
- PurchaseManager: Transaction.updates listener starts first; subscribed / grace / billing retry = Pro; revoked/expired = free; intro offer only if eligible; Restore says "Nothing to restore"; cached Pro flag expires (3 days after renewal date) and is rechecked on foreground — DONE.
- New PaywallView: store prices only, disclosure lines, Restore, Redeem code, Terms, Privacy, 44pt targets, 13pt+ text, one big button. AZ/TR copy marked needs_review in Localizable.xcstrings — DONE; ask a native speaker.
- Settings > Paya Pro: plan, renewal date, payment-problem banner, Manage subscription, AI usage meter, Restore, Redeem code — DONE.
- Paywall shows by itself only after a value moment (finished workout, AI limit hit), at most once every 7 days — DONE.
- AI quota 5 free / 60 Pro per month shown on the device (Paya/AIQuota.swift); all 4 AI cards use it — DONE. OPEN: SupabaseClient.askCoach throws a generic error on HTTP 429, so the app cannot tell "limit reached" from "offline" until that function throws a quota error (see report).
- OPEN: item 9 (server knows Pro), item 11 (remove .requiresPro from safety cards, free CSV, replace blur with sample), item 14 (win-back), item 16 (StoreKit tests), App Store Connect setup, Ask Paya quota.
- App Store text, terms.html (auto-renew terms) updated — DONE.

- [done in code, not deployed] Server-side Pro: verify-purchase edge function + pro_entitlements migration; coach uses Pro cap 60 / free cap 5 (COACH_MONTHLY_CAP = ceiling); app sends signed purchase after entitlement refresh (ProServerSync.swift). Still to do by owner: run migration, deploy verify-purchase + coach, check the Apple root fingerprint.
- Open: Apple Root CA G3 fingerprint in verify-purchase/apple_jws.ts matches published value (63343abf...9179) but test with one real TestFlight purchase. Refunded lifetime stays Pro on server until App Store Server Notifications are built.
- Removed invalid WKBackgroundModes 'smart-alarm' (App Store rejected it). Watch smart alarm only runs while the watch app is open until a valid mode is confirmed; phone alarm unaffected.
- Fitbit Air: works through Apple Health (Google Health app 5.05+ writes steps, sleep, workouts, vitals; HRV not shared). Paya already reads it; source now detects Google Health app; card text updated. Direct Google Health API NOT built (needs Google OAuth verification of restricted health scopes + server token storage).

## Food logging rebuild: Quick Add (docs/design/18_food_logging_research.md)
- Why: old flow needed internet and a USDA key, dropped fat/carbs/fibre on products, and the AI (your free Gemini allowance) ran out.
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN:
  - New home "Add food" (QuickAddView): one hero box (type or say "2 eggs and toast", read on the phone for free), Again (one tap, remembers last portion), Copy yesterday, My meals, picture grid of ~270 common foods + the AZ/TR/RU local foods, barcode, label, "Just calories", Undo after every add, stays open for the next food.
  - Portion sheet: big minus/plus, 1 slice / 1 cup / 100 g chips, live kcal.
  - Offline search with az/tr/ru words; Open Food Facts online search + photos (generic User-Agent, cache, 8 searches per minute); USDA through a Supabase function (key never in the app).
  - Apple Intelligence (iOS 26) optional helper for sentences the rule parser cannot read.
  - Gemini: 10 calls/day cap, answer cache, flash-lite fallback on 429, calm message + "Use free Quick Add instead".
  - Fat, carbs and fibre are now saved when logging from Quick Add.
  - Privacy page (website + docs identical) and in-app legal text updated. 68 az strings added as needs_review.
- OWNER MUST: (1) build and paste errors; (2) get a free USDA key at https://fdc.nal.usda.gov/api-key-signup, then `supabase secrets set USDA_API_KEY=...` and `supabase functions deploy food-search` (leave JWT check ON); without it, USDA results just stay empty and the rest works; (3) have a native speaker check the az strings; (4) spot-check the 28 popular foods' numbers (QuickFoodCatalog.popularIDs) against a label or USDA; (5) test on a real phone: type, mic, barcode, label, Undo, Copy yesterday.
- OPEN: translate food names (EN only today); localise portion unit words; free-number box on portion sheet; save sugar and sodium from products; remove the USDA key field from Settings once the function is deployed (field still works as the old way); old FoodSearchSheet/ServingSizeSheet can be deleted after a build check; watch complication / widgets still use old paths.
- Test: `SWIFT_BIN=<swift>/usr/bin tools/food_logic_test/run.sh` (Linux compiler, pure logic only).

## Exercise logging audit (docs/design/17_exercise_logic_audit.md)
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN:
  - One weight rule per equipment (barbell total, dumbbell per hand x2, single implement, stack, cable 1:1 / 2:1, bodyweight, weighted, assisted, bands). Same volume number on phone, watch, charts, PDF, share cards, Live Activity.
  - One-sided sets: L/R chips, left + right reps, no rest between sides, rest after both, "next side" in the rest card, watch two-tap flow, weaker side drives progression and PR.
  - Warm-ups flagged and excluded from volume, PR, progression. Assisted lifts fixed (less help = better). One 1RM formula. lb display fixed, 5 lb jumps. Plate calculator in lb with "plates per side" entry. Exercise menu: one side, start side, pulley, extra weight.
  - Backup and CSV carry the new fields. Old data migrates by defaults only.
- LIMITS: cloud sync does not carry the new fields (server columns not added); watch offline sessions use plain weight x reps; retro and edit screens do not save sides or body weight.
- OWNER MUST: build and paste errors; run the 13-point phone test in the doc; answer the 3 open questions (dumbbell step, lunges per side, push-up share); native check of 38 az/tr strings.

## Today's call (planned, not built)
- Decision (owner): the 0-100 recovery number is hidden on the Today's call card and kept on other screens.
- Open: how the two profiles' devices are set up; screenshot of steps/sleep missing in Health; build behind a switch (off by default).

## Daily health consultant (docs/design/19_daily_coach.md)
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN:
  - Opt-in master switch, off by default, per profile (Settings > Coaching and top of Health). First-time explainer with Allow / Not now (Not now = rule-based, nothing leaves the phone). Mode line.
  - Today's feedback card on Health and Home: headline, wins, one focus, Food / Training / Recovery rows, 5 preset follow-up questions, week in short, thumbs, Refresh, "What Paya shares" preview, "Estimate, not medical."
  - Morning reminder (time of your choice) and Sunday summary notification, both off by default, no health data inside.
  - No-AI rule-based note (DailyCoachTemplates.swift) so the card works offline, with AI off, quota used or server not deployed.
  - Server: coach tasks daily / weekly / followup, hidden expert prompt in supabase/functions/coach/expert_prompt.ts, strict input and output checks.
  - FeatureFlags.externalAI = true after checking every AI door. Fixed: ProgramAIReview auto-start sent without asking; SupabaseClient.askCoach now needs stored consent. Privacy (website + docs identical), Terms, in-app legal text updated.
  - 94 az strings as needs_review. Turkish and Russian strings NOT added.
- OWNER MUST: build and paste errors; deploy the coach function (both files); native check of az; phone test list in the design doc.
- OPEN: pull-to-refresh is a Refresh button (not a scroll gesture); weekly and follow-up AI answers are not saved across days; free people only get AI by pressing Refresh; condition NAME is never sent (only a yes); tr/ru strings.
- Test: `SWIFT_BIN=<swift>/usr/bin tools/daily_coach_test/run.sh` (Linux compiler, pure logic only).

## Daily consultant round 2: wristband, expert panel, gym roadmap (docs/design/19_daily_coach.md)
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN:
  - Real wristband / watch signals (sleep, stage shares, bedtime steadiness, resting HR, breathing, SpO2, wrist temp, steps, active energy, workouts from the wristband) compared with your own 7-day vs 30-day normal. Missing signals are said out loud, never invented. Only device type names are sent, no raw readings.
  - "Your wristband" line on the card: device, signals, last sync. No wristband: friendly "Connect your wristband" help with the Fitbit Air steps and a button to the connect screen.
  - Expert panel: Nutritionist, Strength coach, Sleep and recovery coach, Wellness note (always defers to your own doctor), Habit coach, plus one "Team summary: do this today". Server schema, prompt, validators and phone fallback all updated.
  - Gym roadmap: server task "roadmap", RoadmapSummary.swift (e1RM trend, sets per muscle vs target, PRs, stalls, deload, frequency, recovery), rule-based fallback, GymRoadmapCard (Health under the consultant, Train menu "Gym roadmap", Plan & Coach sheet). Auto-refresh once a week for Pro with AI allowed; Refresh button asks consent and uses the AI allowance.
  - Separate switches: "Health feedback" and "Gym roadmap" under the same consultant section. Both default on once the consultant is on.
  - v1 roadmap is ADVICE ONLY. It does not change your program. Tap-and-undo adjustments are not built.
  - Privacy (website + docs identical) and in-app legal text updated. 96 more az strings (needs_review).
- OWNER MUST: build and paste errors; deploy the coach function (index.ts + expert_prompt.ts); native check of az; test with the Fitbit Air (see design doc).
- OPEN: roadmap apply-and-undo; weekly report does not yet contain roadmap text (it points to the roadmap card); tr/ru strings; weekly Sunday notification text unchanged.

## Consultant redesign + "AI not available" fix (docs/design/20_consultant_ux_review.md)
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN:
  - Expert review written (UX, UI, CX vs Apple Fitness, Whoop, Oura, Strava, Hevy).
  - Card is summary-first: headline, team summary, ONE hero button "Get AI feedback now", one status line (mode + AI messages left). Experts are a closed accordion (one open at a time). Follow-up questions are chips, answer right under them. Weekly review opens its own sheet. Wristband is one small status row. Thumbs, "What Paya shares", "Test AI connection" are in the "..." menu.
  - "Send summary?" is now a bottom sheet (detents) with Share / Not now and an "Ask me before each send" switch. Same for the Gym roadmap card.
  - New settings: "Get AI feedback automatically each day" (off by default, Pro only; also drives the weekly roadmap refresh), "Ask me before each send", "Test AI connection".
  - Real reasons for failure (AIDiagnostics.swift): guest gets "AI needs a free Paya account" + Sign in button; expired sign-in, not deployed, no key, Google did not answer, unreadable answer, nothing logged.
  - "Test AI connection" (card menu, Settings, failure box): step list with pass/fail, copyable Details line. Quick test costs no AI message and sends no health data. Full test uses 1 message and a made-up sample.
  - Tolerant decoding on the phone (fences, text around JSON, other key names, missing experts filled from the rule-based note, banned sentence dropped not the whole answer) and on the server (coach/expert_prompt.ts; coach/index.ts allows 2000 output tokens).
  - 58 more az strings, needs_review.
- OWNER MUST: redeploy the coach function (index.ts + expert_prompt.ts) so the server stops answering 502 for real model output. Build and paste errors. Open Settings > Daily health consultant > Test AI connection and send me the Details line if anything fails.
- OPEN: other AI cards still use the old dialog; tr/ru strings; remove unused old az strings.


## Morning Brief + My journey (docs/design/21_morning_brief_research.md, 22_morning_brief_spec.md)
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN (no Swift compiler for iPhone code here):
  - Morning Brief (opt-in, OFF by default, needs the Daily health consultant ON): when your band's sleep lands in Apple Health, Paya finds the main sleep and the wake time (WakeDetector.swift, no fixed clock: night owls and shift workers work). One quiet local notification "Your morning brief is ready." (no health numbers, no sound, not Time Sensitive). Frequency rules: one per wake, 18 h apart, earliest time (default 06:30, or "Any time I wake up"), optional quiet hours, never if you already looked, never for naps.
  - Home: a hero card "Open your brief" replaces the consultant card until you open the brief. Then the normal card returns (its "..." menu has "Open Morning Brief").
  - Morning Brief screen: how you slept (vs your own usual, stages bar), how today is likely to feel (words + icon, never a number), do this today, coming up today (+ "Open today's plan"), food focus, your experts (existing consultant card, AI only through the existing consent / allowance / send sheet), one-tap check-in. Rule-based without AI. Works offline.
  - Settings > Daily health consultant > Morning brief rows (switch, earliest time, any time, quiet hours, notification-blocked help).
  - Train: "My journey" row on the Train tab and in the "..." menu. Screen: coach line, next milestone, strength per main lift (words + tiny chart), muscles vs target range, PR timeline, consistency in weeks (a missed week pauses the run, never "lost"), body weight (only if logged), milestones. MyJourneyData.swift reads SwiftData; JourneyEngine.swift is the pure maths.
  - Home Today card: the 0-100 Recovery number is hidden (ring + word + icon instead).
  - Privacy text (website + docs identical) updated. 92 az strings, needs_review. Logic tests: `SWIFT_BIN=<swift>/usr/bin tools/morning_brief_test/run.sh` (all pass on Linux).
- OWNER MUST (Xcode, once): select the Paya target > Signing & Capabilities > HealthKit > tick "Background Delivery". The entitlement line is already in Paya.entitlements, but the capability must also be ticked so the App ID has it. Then build, paste errors, native check of az, phone test with the Fitbit Air (sync the band app, then see the hero + notification).
- HONEST LIMITS: iOS cannot tell when the phone is unlocked or the alarm stopped. The brief is ready only after sleep data reaches Apple Health (the band's own app must sync first). iOS decides when to wake Paya in the background: it can be late, and never happens after a force-quit. Opening Paya always checks, so the Home hero still appears.
- OPEN: Apply / Keep-my-plan buttons (advice only for now); tr/ru strings; milestone "first time you lifted X kg"; two people on one phone share one Apple Health.


## Share cards (43 ideas x 2 styles, from the owner's design review)
- DONE IN CODE, NOT BUILT, NOT SEEN ON A SCREEN: shared system (ShareCardKit.swift: 360x640 canvas, footer, grain, photo slot, "Hide numbers", Story and Feed 4:5, Instagram Stories handoff, Copy), data builder (ShareCardDataBuilder.swift), gallery on the workout share screen ("More cards", ShareCardGallery.swift), cards in ShareCardsWave1/2/3/3b/4.swift.
- BUILT (each with style A and B): 1, 2, 3, 4 (PR days only), 5, 7, 9, 10 (storyboard B; A is the finished frame, NO video file), 11 (Dec/Jan only), 12, 13, 14, 15, 16 (milestone days only), 18, 19, 20, 21, 22, 23, 24, 25, 26, 27, 28, 30, 32, 33, 34, 35, 36, 37, 38, 39, 41, 42, 8 (bars per muscle, NO body drawing).
- A card shows only when Paya has its real data. Missing data = card hidden, nothing invented.
- NOT BUILT: 6, 17, 29 (two-profile duels: each profile's data lives on its own phone), 31 (supplement passport: Paya has no supplement log or streak), 40 (needs star sign: ask owner), 43 (needs Apple Health "flights climbed", which Paya does not read yet: adding it shows a new permission prompt, owner must say yes).
- LIMITS: 13/34 show sleep stage totals and wake-ups, not clock times or a minute-by-minute graph (Apple Health gives Paya totals). 12 uses steps x 0.75 m (approximate, last 7 days). 18/26/38 use the same readiness score as Home. 36B has no poll bars (Instagram does not share results). Fonts are system fonts (Space Grotesk, Instrument Serif etc. not bundled). Reduce Motion: nothing animates yet. Texts are English; AZ/TR strings not added.
- OWNER MUST: put your Facebook App ID in Info.plist key PayaFacebookAppID (empty now, so the "Instagram Stories" button is hidden; Share and Copy work). Build, paste errors, look at each card on the phone.


## Round 18 Dec (owner screenshots: Today's review, meal list, food list, last weight)
- Exercise memory: an exercise with no history of its own (e.g. Cable Rope Overhead Triceps Extension after Triceps Pushdown) now borrows the closest exercise you have really done (same muscle, same equipment, last 180 days). It starts at 100% when the move name matches, 70% when it differs, and the card says "New move. Based on X: Y kg. Start here, adjust after set 1." NOT built, not seen. Open: carry the same idea to the watch.
- Meal list (Nutrition tab): rows redesigned. Title, then "slot . time" in grey (no green pill), then one macro line (kcal, protein, carbs, fat). Not built, not seen.
- Food list: +104 foods (ExtraFoodsData.swift, 373 total): chicken parts (thigh, drumstick, wing, heart, gizzard, mince), more meats and organs, fish, black/basmati/wild rice, herbs, spices, oils, Azerbaijani dishes (plov, dolma, qutab, dushbara, piti, kuku, dovga, lula, tabaka, lavangi, shakarbura, lavash, qatiq, suzme, brynza...). Linux test passes (Atwater check). Home dishes are TYPICAL recipes, not lab values. OPEN: spot-check 20 values, TR/RU names only partly added.
- Today's review card: collapsed by default (headline, one line, one button, one status line, one "Experts, questions and your week" row). Follow-up questions are a vertical list (no cut-off chips). Not built, not seen.
- Share cards no longer need a workout: "Share cards" row at the bottom of Home, Health, Nutrition and Progress opens sleep, steps, food, week and health cards (ShareCardsRow / ShareCardsSheet). Workout-only cards still need a workout. Readiness is wired.
- Added card 44 Protein today (ring and bar, needs food logged).

- Dec 18: Daily consultant can run on Apple Intelligence on the iPhone (OnDeviceCoach.swift). iOS 26 + supported iPhone only. Google stays as backup. Not compiled.

- Dec 18 (round 2): Ask Paya now replies in the app language, knows sets per muscle + program gaps, and answers "what am I missing" instantly from the program check. Program gap card falls back to the worst gaps of the week. Share cards: "Surprise me" button + data check (ShareCardQA drops impossible numbers). Mic audio session switched off the main thread. Watch motion/rep detection already exists (MotionSetDetector, RepDetector); needs a real-workout debug log to tune. Not compiled.

- Dec 18 (round 3): WATCH: new BreathingEstimator (resting breaths per minute from wrist gravity wobble; tested on synthetic data on Linux: 12/15/22 per min found, nothing shown when the arm moves or the window is short). MotionSetDetector feeds it during rest; RestingView shows "Breathing ~N/min" only when the reading is clean; debug log category "breath". Estimate only. NOT built into a lifting-time reading: arm motion hides breathing during a set. Needs a real workout to tune.
- Dec 18 (round 3): SHARE CARDS: product-designer review is in docs/SHARE_CARD_REVIEW.md. Fixes: animals, bus, tea pot, weather and clock now use full-colour emoji on a glowing disc (SCHero) instead of flat symbols; every card gets top light + soft edge falloff; grain is gentler; smallest text raised to 11; footer/tile labels never overflow; Share sheet now sends a full 1080x1920 PNG file (ShareCardPNG) so iOS cannot shrink it. Not compiled, not seen.

- Dec 18 (round 4) WATCH ROOT CAUSE FOUND (by simulation, tools/rep_sim/physical): the old rep detector only started a set when smoothed wrist acceleration passed 0.07 g. Slow lifts move the wrist ~0.04 g, so bench, squat, slow tempo, heavy triples and fast reps (<1.5 s) were missed 100% of the time; curls/raises/rows worked. FIX (RepDetector.swift, MotionSetDetector.swift): sets now also start on wrist rotation, lower start/end lines (0.02 g / 0.012 g), reps from 1.0 s to 7 s, signal = best of "acceleration along main direction" or "wrist tilt (gravity)", unbiased autocorrelation, shortest-period rule. Result on the physical model: within 1 rep on 220/220 sets (old 125/220), 0 false sets from fidgeting. Still a MODEL, not a real wrist: do one real set and send the debug log.
- Dec 18 (round 4) SHARE CARDS: 11 custom vector illustrations drawn for the app (5 sleep animals, tea pot, bus, 4 weather) in Assets.xcassets (SVG, crisp at any size). Bundled free fonts Anton (big numbers) and DM Serif Display (serif) in Paya/Fonts (SIL OFL), registered at runtime (SCFonts). Card 38 warning lights replaced by positive check lights (was amber warnings, broke the no-negative rule); "BUMPY" -> "LIVELY". Added missing colours pulseCanvas / pulseSurface / pulseSurfaceElevated (the "No color named pulseCanvas" log). Not compiled, not seen on a phone.
- Dec 18 (round 4b): log 'CUICatalog: Invalid asset name supplied' fixed (share-card art lookup with an empty name on nights without sleep data).
- Dec 18 (round 5): Today's feedback card redesigned (22pt headline, tinted 'do this' box, quiet source line + compact Refresh; big button only when AI is off). Apple's on-device AI is now used only when it supports the app language (Azerbaijani is not supported, so the card shows the built-in Azerbaijani notes instead of English). Fixed: absurd training minutes (open session = 1425 min), headline with numbers rejected, English 'steady/easy/light' (Hədəf: steady 40-70), duplicate 'həftədə həftədə', 237 AZ strings added for share cards and card text. Ask Paya free questions in AZ: honest message (no cloud route for free questions yet). TR/RU for new share-card text NOT added. Not compiled.
- Dec 18 (round 5b): Check-up AI spinner stuck = coach request timing out (-1001, QUIC lines in log). AI calls now fail within ~35 s (20 s + 15 s retry on plain TCP, no HTTP/3) and show 'AI review unavailable / Retry'. Root cause is still the phone's route to supabase.co (also weather timed out). Second screenshot was the OLD build (not updated yet).
- Dec 18 (round 5c): saved daily note cache key bumped to v2 so the old English on-device note is dropped.
- Dec 18 (round 6): AI calls now try plain TCP (no HTTP/3, fresh connection) first, then the normal session. New card + AZ text confirmed on phone by screenshot; AI still times out on the owner's network (server unreachable from phone). Owner asked 'why Google AI': cloud coach (Supabase function) uses Google Gemini; Apple on-device cannot write Azerbaijani. Open decision: keep Gemini or switch server to Claude (needs Anthropic key + redeploy).
- Dec 18 (round 7) OWNER DECISION: Apple Intelligence ONLY (no Google/cloud) for the coach. One switch: DailyConsultant.aiActive = Apple Intelligence available. AIQuota.askCoach now routes every coach task (daily, weekly, followup, program review, session, health, roadmap) to OnDeviceCoach; only food import (recipe/menu) still uses the server (needs web pages). No sign-in, consent or monthly limit for the coach. Language check (looksRight): if the small model answers in English instead of Azerbaijani/Turkish, the text is thrown away and Paya's own Azerbaijani notes stay, with a calm message. Honest limit: Apple's model does not officially support Azerbaijani, so it may often fail the check; Turkish/English fine. Needs iOS 26 + Apple Intelligence. Not compiled.

## Round 8 — Old weights lost (Butterfly 20 kg bug)
- Cause: history lookup stopped when no earlier session of the same day existed; only 60 days back; same-day lookup did not store the "normalized" name (Butterfly = Pec Deck), id not used in the fallback; early-stop counted wrongly.
- Fix (TrainViewModel.loadPreviousSession / fillFromRecentSessions): always run the all-history fallback (up to 400 sessions), match by id + name + normalized name. No data was changed, so old history stays and is found again.

## Round 9 — Audit pass (logic + Home AI card)
- Home "Bugünkü rəy" card: new look = headline, ring row of yesterday (sleep/steps/water/protein), "Do this today" accent block, compact footer. Old card was only text boxes, so it looked the same.
- Exercise history views (PR, detail, history sheet, SmartProgramEngine) matched by exact name only; now use the same normalized-name match as the prefill (Butterfly = Pec Deck, DB = Dumbbell). `normalizeExerciseName` is now nonisolated.
- Known, NOT done: full screen-by-screen visual audit (needs a build/screenshots); profile filter missing in ExerciseCardView/ExerciseDetailView history queries; CoachFeedbackBridge history matches id/exact name only.

## Round 10 — Home fixes from screenshot (Dec 19)
- AI card: rings + "Do this today" now also in the embedded card (Morning Brief); AI quota line only shows when 10 or fewer messages are left.
- AI card never says "ready for a good day" while Home's flare card says go easy (Home passes holdBack).
- Duplicate resume: the top "In progress" bar is hidden on Home (Home has its own Resume button).
- Mocks for 3 AI card looks (A rings, B day plan, C big number) + muscle-picker exercise list (swipe chips + list/card toggle) published as a page for the owner to pick.
- NOT done yet: build the picked card look; build the muscle picker (waiting for pick); tab-bar overlap sweep (cannot see it here; needs screenshots); profile filter in two history queries; coach history exact-name match.

## Round 11 — Live workout counter bug
- "Hərəkət 13/13" showed the position of the opened exercise, not progress. Now `LiveProgress.position` = finished exercises (+1 while current is open). "Then: X" now names the next unfinished exercise AFTER the current one (before: always the first unfinished in the whole list, so EZ Bar Curl showed at 8/8 and 13/13).
- Home resume mismatch (banner "II" vs button "III gün"): both read the same label, so the difference is likely in the translated text; not confirmed, needs a screenshot with the English UI.
- Live rest screen: 3 mocks (X thin bar, Y compact summary, Z bottom sheet) waiting for the owner's pick.

## Round 12 — Open items closed
- Profile filter added to exercise PR + exercise detail history. Coach history now profile-scoped and matches id OR similar name.
- Mock page now labels every choice A/B/C (AI card, rest screen, muscle picker).
- Home resume mismatch ("II" vs "III gün"): both texts read `activeSessionLabel` in code and "III gün" is not in the string catalog, so cause is not found from code; needs a screenshot.

## Round 13 — Owner picks built (AI card B, rest screen B, big exercise cards)
- AI card B: headline + 3 rows (sleep/steps/water or protein) with Good/Add more + "Do this today" line.
- Live workout (B): rest card more compact (smaller buttons, thin bar); est. 1RM and heart rate only on the last done set; RPE only on the last set (already).
- Exercise library: swipe muscle bar + "Big cards / Compact list" toggle; big card = large picture per exercise.
- Home scroll has bottom margin for the tab bar.

## Round 14 — Exercise library, advanced
- Muscle picker is now colour cards with exercise counts (swipe, snap, auto-centre). Picking a muscle shows only that muscle's exercises as big cards.
- Big card plays the two database photos (start/end) as a looping fade with progress dots. Real GIFs do not exist in the exercise database; this is the closest. Real GIF/video needs a licensed media set (open item).

## Round 15 — Library: A default + B (body map) as the alternative to the filter
- Library top switch: "Muscle cards" (A, default) / "Body map" (B). Body map results are now the same big animated cards.

## Round 16 — RLS (item 13)
- Added a READ-ONLY check (`supabase/check_security.sql`, `check_policies.sql`) and launcher "5 Check Database Security". The baseline RLS script stays NOT applied until the owner sends the result and says go.

## Round 17 — "do all" pass
- Cloud sync (item 12): exercise/set uploads now include equipment, load entry, one-sided flag, cable factor, warm-up flag, set type, right-side reps, body weight, rest, completed time; cloud restore reads them back (before: restoring dropped warm-up flags and left reps). New columns need `supabase/migrations/20261219000000_sync_new_exercise_fields.sql` (adds nullable columns only). Until it is run the app falls back to the old upload (no failure).
- Resume mismatch (item 1): both Home button and top bar now format the day name the same way (`DayText.name`). Cause is not proven; if it still differs, send a screenshot.
- Not done (need outside input): real GIFs (source), real-wrist watch test, breathing during a set, Apple Intelligence Azerbaijani check on phone, server reachability test, Facebook App ID, RLS (waiting for the check result), full UI sweep (screenshots).
- TR/RU: 740 strings added since build 51 have Azerbaijani only; the app shows English for them in TR/RU. Not translated yet.

## Round 18 — Dec 19 brief (P0 → P1 → P2)
P0
- Duplicate sessions: re-entry guard in `completeSession`, single-flight + re-check in the Apple Fitness import, backup import skips near-duplicates, new `SessionDedup` clean-up at app start (keeps the session with most completed sets). Cloud copies are not removed (sync has no delete).
- Calories: target = burn + goal offset (cut −500, muscle +350, strength +150). Shows eaten / target / to go. Gain goals never told to eat lighter.
- Azerbaijani number order fixed (10 strings, positional). "Left side"/"Right side" separate from "Left" (Qalan).
- One shared `TodayState` (Home, Health, flare card, AI card agree; flare day = whole AI message is rules-based).
- Nutrients: "no data" instead of 0%; incomplete rows never shown as low.
- Live workout: readiness cut limited to one plate step, history refilled when adding/swapping, coach line weight × reps, 1RM for reps 1–15, compact rest pill.
P1
- Month calendar (Other chip, one PR per lift per day), library (muscle placeholders, Recommended badge, translated values), Workout tools sheet, Home AI card footer, compact meal macros "P · F · C", tab bar bottom margins, localisation gap fill (az/tr/ru) + DEBUG missing-string log.
P2
- Month story (`MonthStoryView`): 5 slides (cover, calendar by volume with streak, strongest moment with +kg, muscle ranking, next-month goal stepper), rarity badge from the user's own months, honest weight comparison, per-slide PNG share, optional Instagram Stories, text share kept.
Open / not verified
- Nothing compiled here. Needs phone check: tab bar margins, rest pill, TodayState, dedup on real data, auto-collapse of finished exercise, month story look.
- Not done: flare card merged into AI card, meal slot enum, template micros from food DB, TR/RU for the 740 older strings, real GIFs, watch/sensor tests, sticker (transparent) export, RLS (needs "go"), TestFlight (needs "go"), Facebook App ID.

## Round 19 — Dec 20 Health tab review
Built
- P0 One verdict: `TodayState.call` (Go for it / Train as planned / Easy day / Rest) with fixed priority flare > recover > high stress/low readiness/lighter week > no plan > go; `TodayVerdictCard` at top of Health (tap = "Why this call"). Readiness hero, body stress card and roadmap "Today in the gym" no longer give their own advice; roadmap hides "lighter week" priority when verdict is upbeat and no deload is due.
- P1 data: one stress card (second 30-day card removed from Health); watch chip says "Checking…" / "Last reading HH:mm"; Burned shows labelled estimate from steps when Active Energy has no reading; one sleep stage card; sleep stepper hidden when Health has sleep ("Apple Watch · edit"); daylight minutes read from the Watch automatically, quick-add only without Watch data; roadmap AI cache stamp includes build number.
- P1 translation: muscle names under `muscle.*` keys (Back = Bel, not Geri); roadmap uses the user's own lift name on-device (`localName`, never sent to AI); glued titles replaced by one format string each; "main lifts went up" sentence rewritten (no "-i" suffix); experiment names/icons/"Since"/"MEDICATION" translated; flare icon neutral.
- P2: one shared tab-bar clearance (`Pulse.tabBarClearance` = 124); experiment sheet has quick-start templates and one start-date row; bathroom card uses SF symbols and translated text.
Not done
- Unit test table for verdict (no test target run here), Home verdict card (Home keeps its plan line, now driven by the same verdict), "Early estimate" stress under 7 days, second "Alovlanma yoxdur" source (not found in code, needs screenshot), collapsible headers as plain rows, full lint for English literals (~121), P3: day-7 result card, weekly recap share, watch morning check-in, source sheet, Apply on roadmap priorities.
- Nothing compiled. Needs phone check: verdict card, tab bar clearance on every tab, daylight/burned tiles.

## Round 20 — Understandability pass (Dec 20 addendum)
Built
- Jargon sweep in az strings: HRV, RPE, TRIMP, 1RM/e1RM, deload replaced by plain words (194 strings); "estimated max" strings renamed; duplicate "təxmini" cleaned.
- `Paya/Glossary.md` and DEBUG check (`Tr.checkJargon`, prints "JARGON on screen").
- Today verdict card: one word, one reason, "Why?" link; sentence and inputs live in the sheet.
- Calorie card: headline "650 kcal left" / "120 kcal over target" (never negative), small "Eaten · Target" line.
- Durations as "7 h 48 min" (sleep, daylight, stages, debt).
- Set rows: the 1RM "needs a set of 15 reps" filler line removed.
Not done
- Citations still inside some on-screen text (117); RPE input Easy/Medium/Hard; stress word-first card; vitals "N off" card; sleep card sentence; daylight "38 / 60 min" copy; nutrients "% of daily need" wording; month legend/rarity text; library level words; Tools sheet subtitles; Home AI card ring labels; meals legend row; readiness detail wording; tr/ru versions of the sweep (only az changed).

## Round 21 — "finish it all" (Dec 20)
Built
- Citations: `Tr.t` strips author-year citations from every runtime string (121 keys); info popovers using plain strings keep theirs; `Tr.source` returns unstripped text for why-sheets.
- Jargon in en/tr/ru: `Tr.t` swaps HRV/RPE/TRIMP/1RM/deload for plain words in the active language (also for strings that fall back to English).
- RPE input: "How hard was it?" with Easy / Medium / Hard (stored 6 / 8 / 9); exact 1-10 on long press.
- Stress card: word first ("A bit high"), "63 / 100" small, one plain line; early estimate from 3-6 days ("Early estimate · 5 of 7 days").
- Daylight: "of 60 min · 22 min left", no UV number on the face.
- Nutrients: "40% of daily need", "not logged in most meals", at most 3 low rows.
- Month story rarity says how it was earned ("Rare: your #2 of 9 months").
- Workout tools sheet: 4-6 word subtitle under every row.
- Library level word: Expert = Peşəkar, Advanced = Təcrübəli.
- Day-7 experiment result with Keep going / Stop.
- DEBUG verdict self-check at launch (`TodayState.debugVerify`; there is no test target in the project).
Still open
- Vitals "N readings are off" card, sleep sentence, Home ring labels and AI source icon, meal legend row, readiness sheet driver wording, Home verdict card, plain section rows, ~121 English literals lint, weekly health recap share card, Watch morning check-in, source sheet, roadmap "Apply", real TR/RU translations of the 194 jargon-swept strings (only the jargon words are swapped at runtime).

## Round 22 — second "finish it all" (Dec 20)
Built
- Vitals: one line ("Heart, breathing and blood oxygen are all usual" / "2 readings are not usual: ..."); tiles shown only when something is off, live HR is on, or Health is not connected.
- Sleep card: durations "7 h 48 min", "Deep sleep" / "Dream sleep" (no REM).
- Home AI card: shows the Today call + first reason; AI source label is a small icon, text on tap.
- Meal legend row "P = Protein · F = Fat · C = Carbs" until dismissed once.
- Readiness driver: "Yesterday's workout was heavier than usual" instead of "TRIMP 210"; the three expert "lnRMSSD" sentences rewritten in az/tr/ru without numbers.
- Plain section rows on the Health tab (thin line, no card).
- Weekly health recap share card ("My week": average sleep, heart recovery in words, workouts, best night), opened from the Health tab list.
- Source row in every vital's info sheet.
- English literals: ~100 display strings in 15 files now go through `Tr.t` (+ az/tr/ru for the new keys); `scripts/lint_display_literals.sh` lists the rest (data-key files were left alone on purpose).
Still open
- Watch morning check-in (watchOS target, cannot be compiled here), roadmap "Apply" (needs plan-editing API), remaining English literals in data-key enums (Models, ProgramData, ProgramTemplates, CableVariantTracker...), full TR/RU translation of the ~190 long sentences swept for jargon, separate Home verdict card (the verdict now lives inside the Home AI card), tap-any-number source sheet for non-vital cards.

## Round 23 — "make done for all not done" (Dec 20)
Built
- Watch morning check-in: before noon, if not done today, the Watch opens the check-in page first (energy, pain or soreness 1–5, flare/unwell); it sends the answer to the phone as before. NOT compiled or tested here.
- Roadmap "Apply to my plan" + "Undo": add set / remove set / rep range on the matching exercises (2–6 sets), one-step undo. AI-written priorities have no Apply.
- Separate Home "Today" verdict card (one verdict shared with the Health tab); duplicate line removed from the AI card.
- Tap-a-number source sheet (`NumberSource.swift`): stress, sleep ring, calorie headline, outdoor minutes (vitals already had it).
- Real TR and RU for all long jargon-swept sentences (118 added; plain words, no HRV/RPE/TRIMP/1RM). Two citation-only strings are stripped at runtime on purpose.
Still open
- Source sheet is not on every number yet (nutrient rows, steps, month story).
- Watch: check on a real Watch (page opens before noon, labels, answer reaches phone, resets next day).

## Round 24 — layout pass (Dec 20)
- One card gap (`Pulse.homeGap` = 16) on Home, Health, Nutrition.
- Home: first screen = greeting, rings, today's call, main action, week, vitals. Coach line, stress, daily actions and share cards moved into "More for today".
- Health: call, sleep, recovery, vitals first; stress and daily consultant moved below vitals.
- Nutrition: macro balance card moved into the Today section; same tab-bar clearance as other tabs.
- Still open: Library body-map layout, live workout re-layout, Progress and Profile screens, full screen list audit.

## Round 25 — layout pass 2 (Dec 20)
- Library: the two full-width rows (recommended toggle, big/compact picker) became two 44 pt icon buttons on the count line; body map figure smaller and exercises in compact rows.
- Progress overview: month card, habit grid and weekly card folded into one "Month, habits and week" row.
- Audited: font floor (only share/PDF canvases use <13 pt on purpose), tab bar clearance on all 5 tabs, card gap.
- Not re-laid out (cannot be judged without seeing it on a phone): live workout, Settings list (already grouped in 12 sections).

## Round 26 — live workout and Settings check (Dec 20)
- Live workout re-checked in code: already one active exercise card + one bottom dock + one top bar. No duplicate cards found; nothing to cut.
- Exercise detail sheet: shorter demo (200 pt), same card gap, "Target RPE" replaced by "Target effort — Hard (about 2 reps left)".
- Settings: already a hub with 12 grouped sections; left as is.
- Dec 23 (§6 rebuild, branch claude/project-thread-hf6m74): Ayarlar + inner pages and Bildirişlər rebuilt to "Mən B · Bento" (2-column tiles). SettingsKit.swift = tile pieces, SettingsPages.swift = pages. Every old control kept (moved: weight unit → Dil; live cues, set effort, smart rest, quiet hours → Xatırlatmalar; coaching + daily advisor → Məlumat › Gündəlik sağlamlıq məsləhətçisi; account → Giriş və hesab and Məlumat). New on Profil: age, sex, height, weight, chronic condition (mock profiles list left out: one account per person). Training days row kept with its letters. Not compiled here; needs device test.

## Round 27 — redesign build, phases 0-2 partly (Dec 20)
Built
- Phase 0: workout dedupe window 10 min; weight outlier guard (asks at logging + fix/delete card at top of Progress > Strength); meal "saved twice?" card in Nutrition; one calorie target (profile) in Calorie balance; 24-hour time everywhere (`Date.clock24`).
- Phase 2: Home = greeting + Ask pill + bell dot (no count), today's call, main action, week, sleep/protein/steps rows, quick log (Meal, Water +250, Weight, Feeling); rings, coach, stress, AI card, share row moved under "More for today". Call card "Why" now lists the 4 signals (flare, recovery, stress, training week). Check-in title by clock. Week dots no longer show dates.
- Health: removed third recovery hero and the story card (second verdict). Sleep source label no longer says Apple Watch.
- Progress: 4 tabs (Overview, Strength, Load, Discoveries), rest under More. Load summary no longer contradicts the load card.
Not built yet (needs a design pass on a real device)
- Single DailySummary store feeding every screen; Light/Full workout switch and 8-exercise cap; Program tab merge; Nutrition timeline by hour and supplements row; Devices and reminders sheet; Discoveries filter (|r| >= 0.5); Week sheet merge of 4 summaries; String catalog sweep of bug-33 English; deletion of old screens.

## Round 28 — redesign build, phases 3-7 (Dec 20)
Built
- Week sheet (`WeekSheet`) from the Home week card replaces the weekly review card; `DayTotals` computes week workouts, tonnage, protein days, sleep in one place.
- Train: Light/Full switch (follows today's call), 5/8 exercise cap (fixed at session start); new Program tab (plan, coach, warm-up check, roadmap, tidy days, journey, library); Workout tab no longer carries the tool rows.
- Nutrition: meals as an hour timeline ("15:00 · 775 kcal · P 41 g"), supplements in their own row and never counted as meals; glucose, meal-timing and digestion cards moved here from Health.
- Health: food-plan section removed, "Condition log" (was Health notes), "Devices and reminders" (Apple Health, heart-rate strap, focus mode).
- Discoveries: only |r| >= 0.5 and 14+ days; statistics stripped from sentences.
- Check-in: text buttons (no emoji), stress ordered worst to best.
- English sweep: check-in labels, fatigue factor, discovery counts, volume average, felt, total.
- Old screens deleted: TodayView.swift, TrainView, HealthView, NutritionView structs (helper cards kept).
Still open
- Whey logged as food does not tick the supplement checklist (bug 39) and other supplement double-count edge cases.
- Stale device message (bug 14), infinite spinners (bug 17), chart label overlap (26, 27), popover to sheet (28), Close button placement (29), notification clean-up (34).
- Home: sleep/steps "usual" comparison not wired (shows no comparison yet).
- Plan generator cap is a display cap, not a generator fix (bug 9 root cause not found).

## Round 29 — finish list (code only, not compiled here)
- 39 Whey/protein shake logged as food ticks the supplement checklist; meal named "Supplement".
- 14 Illness card says "device sent only some readings" instead of "no data".
- 17 Spinners stop after 2 s and show a text.
- 26/27 Chart labels: fewer axis labels, more room above bars.
- 28 "Why" popovers are now sheets.
- 29 Close top right on sheets.
- 34 Notifications: dot only for alerts under 3 days; opening marks read; over 14 days deleted; "Clear all".
- Home sleep + steps compared to the 14-day usual.
- Plan capped at 8 exercises and de-duplicated in TrainViewModel.

## Round 30 — adaptive layer (addendum 10)
Built (code only, not compiled in Xcode; AdaptiveCore.swift IS compiled and self-checked on Linux: `scripts/adaptive_selfcheck_main.swift`, ALL PASS for Nigar 08:10 / Murad 13:30 / Emin 21:02 / invite dismissed twice / undo rule / reset):
- AdaptiveProfile (goal, experience, days, minutes, where, flare tracking, data sources, food logging) in UserDefaults — no SwiftData change, no stored data wiped.
- BehaviourLog (90 days), LearnedRule + learner (late workouts 6 of 8 → reminder 19:00; quick-log order), max one new visible rule a week, undo, reset all.
- AdaptiveComposer: pure function, ordered Bu gün slots each with a "why" line. Home now renders from it.
- Setup: 6 screens, Skip top right, pre-filled from the current plan, writes back goal/experience/equipment/days. Opens once; "Redo setup" in Settings.
- "How Paya knows you" sheet (rules, undo, goal/experience/flare/food rows, reset). Settings > Personalization.
- Settings > Developer: Test as Emin / Nigar / Murad (layout only).
- Copy by experience: call line. Beginner: 5-exercise cap, "how to choose weight" note, lesson card. Cutting: note.
Not done: set-target and progress/missed-day copy variants (strings exist in AdaptiveCopy, not placed on screens); beginner 2 sets and video tags; flare tracking off does not hide flare/pain (kept on for safety); experience level-up suggestion after 8 weeks; Fitbit toggle is stored only; rule/why strings with numbers are English only; unit-test target does not exist, self-check script used instead.

## Round 31 — adaptive layer, the rest
- Set-target copy by level on the exercise info sheet and as a note on the workout tab; progress line (month workouts / best lift / estimated max) and missed-day line under the week strip (grey, no guilt).
- Beginner: 2 working sets per exercise (TrainViewModel), "How" tag on each live row (opens how-to sheet; there are NO demo videos in the app yet), "How to choose your weight" note.
- 8-week level-up: card asks (Yes / Not now), never assumes; re-asks no sooner than 8 weeks.
- Fitbit switch is real: Fitbit-tagged samples are left out of every card and the daily call when it is off (SourcePrefs). Not switched off before setup, and prefilled ON when Fitbit data already exists. Apple Health toggle is stored only (all data comes through it).
- Flare tracking off: pain input, flare toggle, flare risk card and flare reason in today's call are hidden, unless a flare day was flagged by the person (AdaptiveStore.flareAllowed). "Real flare data" is approximated by that flag.
- All why / rule / copy strings now in the String Catalog (az, tr, ru).
- Unit-test target NOT added: hand-editing the Xcode project file could break the build. Logic is checked by scripts/adaptive_selfcheck_main.swift (compile with swiftc together with AdaptiveCore.swift).

## Round 32 — remote config (no backend deploy)
- Judgement: health data stays on the phone. The only "backend" that clearly helps is a public config file, so cards, tips, lessons and copy can change without an app update. It is `docs/adaptive-config.json` on the Paya site (GitHub Pages), downloaded at most every 12 h, plain GET, nothing sent. Guide: `docs/ADAPTIVE_CONFIG.md`.
- Supports: switch a Today card off for everyone (never the call/wind-down), targeted tip card (goal/level/date, dismissable), replace lessons, replace built-in copy, learner threshold.
- NOT built: server-side sync of profile/rules between devices (would send personal data), accounts-based rules. No Supabase change was made; live projects untouched.
- Becomes live only after the branch is merged (Pages serves the default branch).

## Round 33 — Apple Health switch, tests
- Apple Health switch is real: off = no HealthKit reads (all 28 HealthKitManager fetchers, BiometricStore history, sleep stages, glucose, cycle, step milestones, inactivity nudge, morning brief, allostasis, HRV periodiser). Cards show less. On before setup. Writing weight/workouts back is unchanged.
- Unit tests: `Packages/AdaptiveCoreTests` (Swift package, symlinked to the app's AdaptiveCore.swift). `swift test` = 8 tests, all pass on Linux. Not an Xcode target on purpose: hand-editing the Xcode project file could break the owner's build.

## Round 34 — "Build the gaps now"
- Part 1 live workout: header "Exercise 3 / 6 · sets done"; last weight/reps safety net (fixes Butterfly 20 kg "first time" when 50–65 kg exists); PR counts skip outlier sets. Rest timer −15/+15/skip, steppers, per-set done and finish summary already existed. NOT added: next-exercise preview card; finish-screen share not re-checked.
- Part 2: exercise sheet has last-5-sessions chart and your note. Library/body map from earlier rounds not re-checked.
- Part 3: Settings in 7 groups (Profile, Devices, Reminders, Notifications, Language, Data, About), Close top right.
- Part 4: AZ day letters (B.e Ç.a Ç C.a C Ş B) on share cards and heatmap; Style A/B → Üslub A/B; Story/Card names; ~350 food names in Azerbaijani (original shown under the name in the portion sheet; tr/ru fall back to English); extra catalog strings. Exercise names stay English.
- Part 5: self-audit NOT possible line by line — no BUILD-BRIEF file exists in the repo. Send the file and it will be checked.
- Known open: HealthKitManager warnings (unused try?), FoodQuickLogic `stem` main-actor warning. Nothing here was compiled (no SwiftUI compiler); parse-checked only.

## Round 35 — brief copied and audited
- Brief + addendum saved in docs/. Audit table: docs/BRIEF_AUDIT.md (matches / fixed / gap).
- Built: next-exercise preview (live workout); post-workout PR guard; Home "More for today" removed and every card given a home; Progress cut to 4 tabs; Body measurements moved to Health; "Bağla" top right on 13 more sheets; check-in headline; greeting by clock; duration instead of end clock; no r= in delayed-effect text; food names in TR and RU.
- Share after workout and library (muscle cards + body map) were already wired.
- Gaps: see BRIEF_AUDIT.md (single DailySummary/TodayCall types, component renames, Cihazlar as sheet, items 11–16, 21–23, 31–32, 38).

## Round 36 — owner's phone test
- Week sheet rows now open something (workouts and volume → session history, protein → week of protein, sleep → sleep nights). PStatusRow shows a chevron only when it has an action; rows without one are plain.
- Chevron audit: 101 chevrons checked; all but 5 sit inside a button/link; the 5 are rows whose parent is a button (history row, library row, activity row, old dashboard) or a label with a flag.
- Home: removed dead code for "More for today", coach card, flare card, health entry, next-action card. Lift gain line ("+318 kg this month") and Month story now skip typo sets; weekly volume skips impossible sets. Typos still in the data are fixed once through the fix card on İrəliləyiş › Qüvvə.
- One weekly-streak rule (WeekStreak) for Home, finish screen and every share card.
- Sleep & lifestyle and Condition insights: only findings shown, "N studies in progress" row, no n= / rho / caveat on cards, sources behind "How it works".
- Check-in: "tagged" counter hidden at 0.

## Round 38 — visual-first (partial)
- Finished workout / session history: one card per exercise (best set big, "+5 kg" vs last time only when positive, PR badge, bar per set, RPE as coloured dots, sets on tap). Muscle map on the review screen 150 → 210.
- Body map in the library 230 → 520 high (uses the existing anatomy artwork). NOT done: new vector muscle artwork, 3D. 3D (SceneKit/RealityKit) needs a licensed rigged muscle model + per-muscle meshes: about 2–3 weeks incl. asset.
- Library: "Recommended" is now a blue seal chip (green = beginner); muscle icon sits under every image so a blank image is never an empty box.
- NOT done: visual-first pass over every Home/Health/AI card (paragraph cards), AI text cap.

## Round 39 (3D body, AI text cap, review header)
- DONE (not compiled): `Body3DView.swift` (SceneKit viewer, drag to turn, tap a muscle, heat colour, front/back turn, flat figure fallback) used in the library body map. Needs `BodyMuscles.usdz` — see `docs/3D_MODEL.md`.
- DONE: `ClippedAIText` — AI text shows 2 sentences, rest on "More". Used in AIHealthBrief, OfflineCoach, TrainingCoach, expert notes, monthly narrative.
- DONE: session review header strip: time, total lifted, records.
- NOT DONE: visual-first rewrite of every Home / Health / Progress card (ring + number + one line); Home card count not audited.

## Round 40 (visual-first pass, 9 screens)
- Bu gün: AI "Bugünkü rəy" hero card and the repeated verdict sentence removed from Home; reason line max 2 lines; why-line max 2 lines.
- Niyə belə?: 4 signal rows + max 3 "What changes today" lines + "Today's AI note" link (AI note lives here now).
- Sağlamlıq: second verdict card removed; AI-note entry moved into Devices and reminders.
- Qüvvə: muscle bars say Az / Yaxşı / Çox (no MEV, no "sets").
- Yük: TRIMP / A-B-C removed from visible text and info texts in StrainTrendsSection.
- Kəşflər: 3 cards + one collapsed "More discoveries" row.
- NOT CHECKED/NOT DONE: İcmal label word counts; Qüvvə stalled-lift lines; Yük sentence+chip+button and 8-week chart label overlap at 390 pt; Həftən sheet one-screen fit; Sağlamlıq vitals sub-lines/pain input order; "Hazırlanır" row; ~15 other TRIMP/ACWR strings in session verdicts, flare engine, goal text. No screenshots or previews (no Xcode here).

## Round 41 (final brief, parts 1+2, received 22 Dec) — first slice
BUILT, parse-checked only:
- "Mən" hub behind the Home avatar (MeHubView): coach, Mənim yolum, Profil, Paya səni necə tanıyır, nəbz kəməri, Ayarlar.
- Quick add: "kcal"/"g" now go through Tr (kkal / q); food names show in the phone language; templates saved with an empty calorie field now get kcal from macros (4·Z + 4·K + 9·Y), old 0-kcal templates show "≈ N kkal".
- Muscle naming: Back region reads "Kürək" everywhere (was "Geri").
- Live workout: the "Qalan" side label is now "Sol"/"Sağ"; the "remaining" filter is its own word "Qalan".
- One-time data fix (OneTimeDataFixes): Rope Straight-Arm Pulldown 353 kq × 12 -> 40 kq, note keeps the old value. Runs once on launch.
NOT BUILT yet (brief sections): TodayCall score formula + one source for Hazırlıq/Bərpa/stress; Home H3 one-body hero (needs front/back render files, not in repo); Məşq C; Qidalanma E2; Sağlamlıq E (hero by verdict colour, rings); İrəliləyiş C3 (record history, ranges, week dates on volume chart); Canlı məşq D+F (header N / total hazır, Dynamic Island, Watch); Hərəkət page A; Yemək qeydi/G1 smart order; kart pəncərələri A·Halqa; Fokus muscle glow on all body maps; MoveKit; S1 full-screen share sheet + 100 new cards; weight check "Bu çəki düzdür?" before saving; 44 pt tap areas (96 buttons); 6 missing share cards.

## Round 42 (final brief, second slice)
BUILT, parse-checked only:
- TodayState.score (Hazırlıq 0-100) + scoreWord (Hazırsan / Ehtiyatla / Bərpa günü). It is derived from the same inputs as the call, so number and verdict always agree. Shown on the verdict card (Home + Sağlamlıq) and in the "Niyə" sheet title.
- Sağlamlıq: verdict hero card is back at the top (brief E: hero tinted by the verdict).
- Home H3: HomeBodyHero (Həftə / Bərpa / Bu gün on one body, front/back flip, worst-muscle line, muscle sheet with sets vs range, rested %, last trained, one action). Uses the current body artwork; images listed in docs/H3_ASSETS.md.
- Canlı məşq header: "N / total hərəkət hazır".
- İrəliləyiş weekly volume chart: week-start date labels, every 3rd bar labelled.
- "Bu çəki düzdür?" prompt already existed (alert "Check this weight": Use fix / Keep).
NOT BUILT: number chips on muscles; five rings row; Home recovery from the real freshness map (uses a 72 h estimate); Məşq C; Qidalanma E2; İrəliləyiş C3 record history and ranges; Hərəkət A; G1 smart order; kart pəncərələri A·Halqa; Fokus glow; MoveKit; S1 share sheet + 100 cards; 44 pt tap areas on 96 buttons; ≥50% 1RM-jump rule in the weight check.

## Round 43 (final brief, third slice)
BUILT, parse-checked only:
- Home: muscle number chips (sets this week / % rested; tap opens the muscle sheet), five-ring row (Məşq, Bərpa, Zülal, Su = +250 ml then sheet, Addım), per-muscle recovery hours (72 h big / 48 h small, x1.2 after 6+ sets).
- Fokus look on every body map: body greyed and dimmed when muscles are lit, soft glow edges (BodyFigureView).
- Qida: ring uses the one calorie target (diet plan, appState.todayCalorieTarget).
STILL NOT BUILT (each is a multi-day screen or needs assets/data I do not have here): Məşq C list layout; Qidalanma E2 next-food card and meal clock line; İrəliləyiş C3 record history, ranges and records sheet; Hərəkət A page; kart pəncərələri A·Halqa (6 sheets); MoveKit (needs the dataset and licence decision); S1 full-screen share sheet; 100 new share cards; 44 pt tap areas on the 96 small buttons; real 3D/back render images (docs/H3_ASSETS.md).

## Round 44 (final brief, fourth slice)
BUILT, parse-checked only (never compiled, never seen on a phone):
- İrəliləyiş C3: RecordHistoryCard (lift chips, record + gain, line, last 4 records). Derived from sessions; typos skipped by SetOutlierGuard.
- Qida E2: NextFoodCard on top of Today (meal clock line, kcal left, the most likely food, one tap "Add again", "Add food").
- Qida G1 smart order: already existed (FoodMemoryRanker scores time of day); kept.
- Hərəkət A: "Your best" hero at the top of the exercise page (best set, gain, last time).
- Məşq C: muscle chips under the day's body map, built from the day's exercises.
- Kart pəncərələri A·Halqa: RingDetailSheet component; used for the Home Steps ring.
- S1: share sheet is large and drag-indicator, bigger preview, destinations row (Stories, Copy; Save Image is inside the system share sheet), gallery style labels Tünd/Açıq.
- 100 new share cards: ShareCardsWave6 = 10 numbers x 10 layouts (ids 200-299, hidden when the number is missing). "43 approved cards" were not touched.
- 44 pt: 35 small icon buttons now have a 44x44 tap area (scripted). NOT all: the rest of the ~128 small frames are decorative badges or non-Button taps and need a manual pass.
- MoveKit: stub only (MoveKitStub.swift, disabled), waiting for the owner's decision on the paid pack.
PLACEHOLDERS / NOT DONE: 4 body images (docs/H3_ASSETS.md); 6 missing cards from the old list; RingDetailSheet only wired to Steps (other cards keep their own sheets); Məşq C is the chips only, not a new list layout; weight check 1RM-jump>50% rule; ~15 TRIMP/ACWR strings.

## Round 45 (finishing the half-done items from Round 44)
BUILT, parse-checked only (never compiled, never seen on a phone):
- Məşq C: the pre-workout exercise list rows are new (number, name + plan line, "Last time" result on the right, 64 pt rows). Muscle chips stay.
- Rings: all five Home rings (Məşq, Bərpa, Zülal, Su, Addım) open RingDetailSheet first; the hero button then does the action (Water adds 250 ml only from the button now, no accidental tap).
- 44 pt: 61 more buttons (inside the label, so the hit area really grows). With the earlier 35 that is about 96. Buttons with a custom ButtonStyle or label-less forms may still be small.
- The 6 empty card ids (6, 17, 29, 31, 40, 43) did not exist in code; I rebuilt six single-number cards under those ids (rest between sets, longest streak, resting heart rate, water, steps this week, calories). If the old six were different cards, tell me which.
- TRIMP/ACWR: plain wording on screen (Effort, Heart-rate workload, "Training jumped well above your usual"). Glossary term is now "Effort score". Internal names stay.
STILL OPEN: 4 body images (docs/H3_ASSETS.md); MoveKit stays a disabled stub; weight check 1RM-jump>50% rule; Z-Anatomy/3D model decision.

## Owner decisions (Dec 22, relayed)
- No second profile: each person has their own Paya account. The profile switcher stays in code for now, nothing new is built for it.
- Paya publishes under Emin's own name, not REMITON LTD.
- No MoveKit for now (stub stays disabled).
- Everyone gets Pro for now. Done by another session: PurchaseManager.everyoneIsPro = true (commit e385d94).
## Round 46 (22 Dec): body images in the repo
BUILT, parse-checked only (never compiled, never seen on a phone):
- 4 image sets added: emin-front-cut, emin-back-cut, anat-front, anat-back (docs/H3_ASSETS.md).
- Home H3 body now shows Emin's own front/back render. Muscle glow, tap areas and number chips fitted to the photos. Falls back to the old artwork if the images are missing.
- Other body maps unchanged (still anatomy_front/back). anat-front/back added but not wired yet.
- Home H3 body restyled to match the approved prototype exactly (Fokus mask + colour multiply, prototype shapes, palette, chips, teal card). Muscles under range drawn softer like the prototype's "az".

## Round 47 (22 Dec): Home body A + forecast + muscle style 2
BUILT, parse-checked only (never compiled, never seen on a phone):
- Muscle style 2 · Lif və dərinlik on Emin's photo: anatomical shapes, fibre lines, depth shadow, separation grooves, thin coloured edge; glow strength follows load (Həftə) or tiredness (Bərpa).
- A · Canlı bədən: Ön/Arxa turns the body in 3D; recovering muscles pulse slowly (off with Reduce Motion); each number chip has a small progress ring; soft light behind the body, shadow under the feet.
- Bərpa proqnozu inside Bərpa: slider now to +48 h recolours the body and the % chips; muscle sheet has a new row "Tam bərpaya N s".
Nothing removed: Həftə/Bərpa/Bu gün, chips, signal line, five rings, muscle sheet, old artwork fallback all kept.

## Round 48 (22 Dec): water ring + everyone Pro
BUILT, parse-checked only (never compiled, never seen on a phone):
- Home Water ring: one tap adds 250 ml again (with the usual haptic). The water detail sheet is still there: long press the ring (or VoiceOver action "Details").
- Paya Pro: everyone is Pro for now (`PurchaseManager.everyoneIsPro = true`). Paywall, StoreKit and Settings code kept; set the flag to false to turn it back on.
- MoveKit: not bought, stub unchanged.

## Round 49 (22 Dec evening): fixes from Emin's 9 screenshots
BUILT, parse-checked only (never compiled, never seen on a phone):
- One week count everywhere (GymWeek): Home "N / 3", Home day strip, Məşq "Bu həftə" strip and İrəliləyiş week ring now use the same rule (finished gym sessions, Monday-start week). Before: 1/3, 2/3 and 3/3 for the same week.
- One streak everywhere: İrəliləyiş "10w Seriya" now uses the same week streak as Home ("N həftəlik seriya"), label "Həftəlik seriya".
- Home body numbers: week sets use the same week and gym sessions; finished sessions whose sets were never ticked still count their sets with reps (warm-ups never count). Before: every muscle showed 0.
- Home body chips moved apart (front delts, biceps, triceps) so they don't overlap.
- English left on screens: "Paya is learning", "160 g protein left today", "Tap to log your weight", "%lld steps", "sets · ~min", "· 8 min", "~5 min" now in Azerbaijani (and tr/ru).
NOT FIXED (needs Emin's OK, would remove or merge something): two protein cards on Home (both open food); three add-food buttons on Qidalanma; long "Niyə bunu görürəm?" lines.
CHECKED, not a code bug as far as the code shows: "Cəmi -2.0 kg" is first vs last weight log; "Son məşq: Bu gün" with a rest verdict can both be true.

## Round 50 (22 Dec evening): Home = H3 prototype, top to bottom
BUILT, parse-checked only (never compiled, never seen on a phone):
- Home order now as the H3 prototype: header · "Paya öyrənir" pill · hero card (Hazırlıq ring + word → Niyə sheet, week streak → Bu həftə, Mərhələ N → Mən; Həftə/Bərpa/Bu gün; body; legend; signal; five rings inside the card) · "Başla" button · Bu həftə card · tiles Çəki / Rekord / Alovlanma / Stress · Qeyd et (Yemək, Çəki, Su, Hiss) · list Virtual məşqçi / Günün sonu / Niyə bunlar / Daha çox (Gününə başla, Həftənin icmalı, Yuxu və həyat tərzi, Məşq təqvimi, Trendlər).
- Moved, not removed (as the approved H3 says): verdict text → Hazırlıq ring + Niyə sheet (and Sağlamlıq); protein rows → Zülal ring; weight row → Çəki tile; steps → Addım ring; sleep → Sağlamlıq (Emin, 21 Dec: sleep off Home); calories → Qidalanma; "Niyə bunu görürəm" lines → "Niyə bunlar" row; wind-down card → "Günün sonu" row.
- Still shown as their own cards when the app adds them: tips, lessons, Apple Health/Watch invite, weekly check-in, first weeks, morning check-in, level-up.
NOT BUILT on Home: "Öz bədənin" flow (prompt → upload → fit).

## Round 51 (22 Dec evening): Məşq = C prototype, the Workout tab
BUILT, never compiled (no Swift compiler here), never seen on a phone:
- Bu həftə strip: "Bu həftə 0/3 · 21–27 dek", day names B.e … B (same as Əsas), the date inside each circle, done days filled green, today with an orange ring. Tap a planned day still switches the workout.
- Workout card: small picture of Emin's render with today's muscles lit (tap → full front/back view with a turn button and set counts), day name + focus, Hazırlıq ring with the same score as Əsas (tap → Niyə sheet with the reasons and "Yüngül et").
- One meta line "5 hərəkət · 18 set · ~45 dəq · 4 gün öncə". "Son dəfə" now counts only finished gym workouts (same rule as Əsas).
- Version segment Yüngül · Tam · Bərpa. Default still follows today's call. Bərpa opens the mobility check-in.
- Chips: "Asan gün · N səbəb" (→ Niyə), "Qısa · 20 dəq" (tap again to go back to full), "~45 dəq" (tap shows the finish time).
- Under the list: muscle chips with set counts + turn button (→ full view), rows Plan və Məşqçi (dot when there is an adjustment; opens the Program tab), Mənim yolum, Hərəkət kitabxanası with its count.
- Moved, not removed: the earlier muscle map and name chips are inside the full muscle view; the "Shorter option" button under the card stays; Light/Full now in the 3-part segment; "Last done" now in the meta line.
NOT BUILT on Məşq yet: "Təkrarla" in Tarixçə rows; the Proqram tab "Növbəti 2 həftə · Tətbiq et" with undo.

## Round 52 (22 Dec evening): Qidalanma = E2 · Ağıllı prototype
BUILT, never compiled (no Swift compiler here), never seen on a phone:
- Header "Qidalanma · 22 dek · •••". ••• opens Əlavə qidalar, Pəhriz planı, Paylaşım kartları, İçkilər, Qida balansı (and Simptom pəhrizi).
- Sticky strip at the top: "N q zülal qalıb" + bar + "N kkal". Same protein target and the same calorie target (diet plan) as Əsas. Tap → Zülal sheet with the two old rings and the macro balance.
- Big "Şəkil çək" + ••• (every logging way, unchanged list) and 5 tiles: Yaz / de, Son, Barkod, Etiket, Kalori.
- Bu gün as a clock line: meals at their real log time with a coloured food tile and "Z 25 q · 120"; ••• → Bax / Yenidən qeyd et / Şablon kimi saxla / Sil; line filled up to now; orange "now" pill; next-food card (his frequent foods, best protein fit first) with ↻ and +; empty windows still ahead (Günorta / Axşam / Gecə) with "≈N q" = protein left ÷ open windows; ⓘ legend Z/Y/K.
- İçkilər: "x / 2,5 L", +250, +500, ten glasses (tap = +250 ml, fill animation). Same water store as Əsas. Title → drinks sheet.
- Yenidən qeyd et carousel (Dünənki kimi + recent foods), Sürətli (saved meals), CloseTheGap and post-workout fuel cards stay.
- Three tiles: Kalori balansı (kcal left), Qida balansı (N az / Yaxşı), Həftə zülal (7-day average) → each opens the existing card in a sheet.
- Rows: Əlavə qidalar taken/total, Pəhriz planı, Paylaşım kartları.
- Moved, not removed: protein + kcal rings → Zülal sheet; "Add food" button → Son tile and the ••• menu; first-meal hint → empty windows; Today's meals card → clock line (same detail, template and delete); Next food card → next-food card on the line; Drinks card → glasses card + drinks sheet; weekly protein card → Həftə zülal tile; supplements → Əlavə qidalar row; macro balance → Zülal and Qida balansı sheets.

## Round 53 (22 Dec evening): Sağlamlıq = E · Rəng prototype
BUILT, never compiled (no Swift compiler here), never seen on a phone:
- Header "Sağlamlıq · 22 dek · •••" (Apple Health, Trend jurnalı, Mənim həftəm, Bədən ölçüləri, Sağlamlıq fəaliyyətləri, Simptom pəhrizi).
- Hero card tinted by today's verdict (green ≥75, amber 50–74, red <50): big Hazırlıq ring with the same score and word as Əsas, "Asan gün · Niyə?" → the same Niyə sheet as the Today card (now one shared view, TodayWhySheet).
- Three rings: Yuxu (sleep score with "6 s 5 dəq" under it → Yuxu sheet with sleep score, sleep tracker / source, stages, smart alarm, sleep debt), Bərpa (→ readiness detail), Stress (one engine, → Stress sheet).
- Vitals row: Ürək · Tənəffüs · Oksigen · "Adi 3 / 3" (→ all vitals with every tile and its "why").
- Bu gün özünü yoxla: joint pain slider and flare toggle (unchanged), new row "Necə hiss edirsən?" → daily check-in.
- Bugünkü rəy: one line that follows today's call (so it can never contradict it), Yenilə, ••• (AI note, Niyə, Faydalı, Faydasız). Tap → Yuxu / Addımlar / Bərpa + the narrative points.
- Rows: Hərəkət (steps), Bədən, Vəziyyət jurnalı, Cihazlar və xatırlatmalar, Ekspertlər suallar və həftən. Each opens a sheet with all its existing cards.
- "Təxmindir, tibbi deyil." once at the bottom.
- Sleep is shown once (Emin, 22 Dec): the "You slept 6.1 h" line and the separate Yuxu row are gone; the Yuxu ring carries it.
- Moved, not removed: Today card, sleep score card, stress card, vitals grid, all collapsible sections → sheets above.
NOT BUILT: "Harada olduğunuz" row (unknown what it shows; needs Emin).
Also fixed: Məşq "N səbəb" chip used a second reasons list; it now uses TodayState's own reasons (the one Niyə uses).

## Round 54 (22 Dec night): İrəliləyiş = C3 · Tarixçə prototype (İcmal tab)
BUILT, never compiled (no Swift compiler here), never seen on a phone:
- Header "İrəliləyiş · 22 dek · •••" (Paylaşım kartları, Necə məşq edirsən, Davamlılıq və kuboklar, Ümumi, Hesabatı paylaş, Rekordlar, Tarixçə, Bədən). Tabs İcmal · Qüvvə · Yük · Kəşflər (the "Daha çox" chip moved into •••).
- İcmal order as C3: Yeni rekord → Rekord tarixçəsi (lift chips, line, last 4 with dates) → Güc card (range, ↑%, "Ən çox: lift", tap → Qüvvə) → 4H · 12H · 6A · Hamısı → 3 tiles (məşq · həftə seriya · kq həcm → Ümumi sheet) → Bu həftə ring with week streak and the longest streak (→ week sheet) → Vərdişlər heatmap → Həftəlik həcm bars (12 weeks, this week orange, headline is "keçən həftə", date labels every 3rd bar, typos left out) → Çəki ↓ / Ümumi tiles → Sənin ayın → Nə vaxt məşq edirsən → rows Davamlılıq və kuboklar · Necə məşq edirsən · Paylaşım kartları.
- "Cəmi" label → "Ümumi"; "kg" now "kq" in Azerbaijani.
- Moved, not removed: journey hero (sentence → Güc card; lifetime → Ümumi sheet), Month/habits/week fold → on the page, Consistency fold → row, explore list → •••, History pane → ••• Tarixçə.
- Yük: new top card with Emin's render, front and back, lit by this week's sets per muscle, plus set-count chips (→ weekly body map and muscle recovery).
NOT CHANGED on İrəliləyiş yet: Qüvvə and Kəşflər keep their current cards; the rest of Yük keeps its current cards.

## Round 55 (22 Dec night): Canlı məşq D+F, first part
BUILT, never compiled, never seen on a phone:
- Pinned row: "N / total hazır" (finished exercises) + one segment per exercise (done green, current orange) + "Sonra: next". Pulse and zone stay; the "Exercise n of N" button still opens the exercise list.
- Hero above the active exercise: his render with that exercise's muscles glowing, name, "Set n / N", muscle · rep range. Tap → full front/back view.
- Already done earlier (Rounds 8, 12, 41): Sol / Sağ naming, "Keçən dəfə" from full history (Butterfly), progress not position.
NOT BUILT from D+F yet: Live Activity / Dynamic Island states, Z1–Z5 zone bar with pulse line, coach row (Hədəf / Set növü / Eyni), swipe-to-log, rest ring to 110 bpm, Səy chips, Alətlər menu, exercise summary card, Watch tile, Bitir sheet redesign.

## Round 56 (22 Dec night): Hərəkət səhifəsi A, top part
BUILT, never compiled, never seen on a phone. Opens when you tap an exercise on Məşq (the set card stays under it):
- Name + "muscle (· tək əl)", his render front and back with the main muscle bright and helpers lighter, chips ● main ○ helpers; tap → full view.
- Bu gün: sets · range; Hədəf (+step when all sets hit the target, else +1 rep) and Keçən dəfə from full history; "Durğunlaşıb · N məşq" after 4+ sessions without a new best.
- 3 tiles: Əvəz et (alternatives, today only), Bu gün keç (refused if sets are logged), Kitabxana.
- Chart 1TM / Çəki / Həcm with the best point gold; records 1TM / Ən ağır / Ən çox həcm with dates; last 3 sessions + "Hamısı · N". History uses the same normalized name as the prefill, typos left out.
NOT BUILT on Hərəkət A: favourite star, Məlumat block with sources, Qeyd editor, sticky "Bu hərəkətlə başla", stall reasons sheet.

## Round 57 (22 Dec night): Yemək qeydi A (the "Add food" sheet)
BUILT, never compiled, never seen on a phone. Added to the existing one-field sheet (nothing removed):
- Top: "Zülal X / Y q" (whole numbers) + protein ring with %; tap shows the Z · Y · K legend.
- Camera inside the field next to the mic (only where the app's photo estimate is on, as today).
- Səhər / Günorta / Axşam / Gecə segment; every food logged from this sheet goes to the picked meal.
- Total card: Z · Y · K colour bar with grams.
- Tiles: Son (full recent list, one tap logs) · Barkod · Etiket · Kalori, moved above the food grid.
- Bu gün at the bottom: "N yemək · kkal", rows name · meal · time · Z, kkal, ••• Bax / Yenidən qeyd et / Sil.
NOT BUILT: per-item stepper with bin at the lowest amount; "+N q zülal" toast text (today's toast says kkal).

## Round 58 (22 Dec night): Mən hub = Bento B
BUILT, never compiled, never seen on a phone:
- Wide coach tile: Hazırlıq ring (same score as Əsas), today's line from the same call, "Məşq haqqında soruş" → Virtual məşqçi.
- Ring tiles: Proqram (this week N / plan → Zal yol xəritəsi) and Mənim yolum (finished workouts, ring to the next stage 10/25/50/75/100/150).
- Profil tile shows the kcal · protein targets (same as Qidalanma); Cihazlar (heart-rate strap); Paya səni necə tanıyır; Ayarlar (unit). Every tile opens the page it opened before.
NOT BUILT: the inner pages' Bento look (Profil, Cihazlar, Ayarlar keep their current layout).

## Round 59 (22 Dec night): Paylaşım pəncərəsi = S1 · Tam ekran
BUILT, never compiled, never seen on a phone (one gallery used by every share entry):
- Top: "n / total", Məni təəccübləndir (dice), grid button when there are more than 4 cards (3-column grid, tap returns to the big card).
- One big card you swipe sideways; side cards dimmed; cards render on demand and are cached.
- Under it: card name; one row Tünd / Açıq (was A / B, "Light" no longer shows "Yüngül"), Hekayə / Lent, Rəqəmləri gizlət (eye icon), Şəklini əlavə et (camera, photo cards only).
- Destinations: Instagram Hekayə · Kopyala · Paylaş (system sheet, which has WhatsApp and Save).
NOT BUILT from S1: group chips with counts, Məşq / Mövzu / Kartlar tabs, tone for Mövzu, "Kodda hələ yoxdur / Yeni ideya" tags, soft photo-like backgrounds, separate WhatsApp / Saxla buttons.

## Round 46 (docs/FIXES-23DEC.md, first pass)
WRITTEN, parse-checked only (not compiled, not seen on a phone):
- 1: Home body "Həftə" is now "Son 7 gün" (rolling 7 days, gym only). A gym workout with no sets (Apple Fitness strength) shows "Qüvvə · N dəq · setlər yazılmayıb" + "Hərəkətləri əlavə et" which opens that session's edit sheet.
- 2: Bərpa sheet now shows TodayState's score/word/advice and its reasons (flare cap line "... → ən çox N"); the old engine number is kept as "Bərpa girişi 78". Story notes hidden when the call is rest/easy. Home hero under a rest call is "15 dəq gəzinti" with "Yenə də məşq et: <gün>" as a link.
- 4: unit labels kq / q / kkal now go through the translation table in ~60 files (WeightUnit.label, Tr.t("g"), Tr.t("kcal")).
- 5: tab bar inset (28 pt bottom safe-area) on the five tab scroll views; "Paya səni tanıyır" tile can wrap to 2 lines; duplicate 20-20-20 reminders (same hour twice) fixed by spreading slots by minutes.
- TRIMP/ACWR plain words (Round 45) stay.
NOT DONE (needs your call or more time): 2 Məşq default Light chip / "2 səbəb" mismatch and Home Alovlanma/Stress tiles; 3 single sleep / steps / workout-count / streak / roadmap / record sources (Ekspertlər "24.5k" is the yesterday summary in DailyCoachCard.makeVitals, needs the label "Dünən"); records "Bu çəki düzdür?" for 32.5 kg DB Front Raise; 4 English left in Məşq məşqçisi, trend journal, food names, decimal comma / space thousands; 5 Ürək/Tənəffüs/Oksigen empty values (code passes values; cause not found without a device), D3 dose mismatch; 6 all 18 screens to rebuild (table in FIXES-23DEC.md): none rebuilt yet except the Bərpa sheet content fix.

## Round 47 (23 Dec) — FIXES-23DEC numbers + first 3 sheets
- Numbers: one sleep format (DurationText.hm) everywhere; Ekspertlər vitals labelled "Dünən"; workout counts, Davamlılıq, habit grid, headline texts = gym days only; Home Alovlanma/Stress tiles show a number; Məşq chip "Light" opens as Bərpa under a rest call, chip reads "<call> · why?"; weight check asks "Bu çəki düzdür?" for jumps >50% and 30 kg+ raises (DB Front Raise 32.5).
- Sheets rebuilt toward the A · Halqa mock (big ring, tiles, 7-day bars, Bu/Keçən həftə): Həftən, Niyə (Home + Məşq), Bərpa header. SheetKit.swift holds the shared pieces.
- Still open: two sleep sources (store vs HealthKit), Ürək/Tənəffüs/Oksigen empty values, D3 dose, Həftən "Zülal hədəfi 0/1", roadmap 3/8 vs 4/8, remaining 15 screens in §6, decimal comma/thousands format.
- Round 47b: Sağlamlıq vitals row always shows Ürək/Tənəffüs/Oksigen numbers; D3 text now notes plan vs program dose; Həftən protein "X of days-so-far"; Home Mərhələ uses same gym-day count and steps as Mənim yolum; Home Rekord tile says "est. max" for advanced level. Not found: roadmap 3/8 vs 4/8 source; two sleep sources unchanged. 15 §6 screens still old look.
- Round 47c: merged Noop D3/D4/D6/D7/D10 (claude/project-thread-08k0gl); placed IllnessWatchCard (Home under hero), SleepTargetCard + StressByHourCard (Sağlamlıq), FitnessAgeCard (İrəliləyiş), HRVCheckView tag 11 (Watch). Not compiled.

## Round 60 (23 Dec): "Share workout" pəncərəsi = S1 · Tam ekran
BUILT, never compiled, never seen on a phone (SessionShareSheet: celebration, History, Reflection, Progress):
- Top: "n / total" (21 designs: Klassik + 20 posters), Təsadüfi (dice; still never repeats a poster from the last 6 shares), grid of all designs.
- One big card you swipe sideways; the sheet still opens on the auto-picked poster.
- One options row: Hekayə / Kart (classic card format; picking one jumps to the classic card) · Quru / Coşqun / Yumşaq (tone, saved as before).
- Destinations: Instagram Hekayə · Kopyala · Paylaş (filled hero tile; system sheet has WhatsApp and Save Image).
- Kept below: the other share cards gallery and the muscle map. Nothing removed.

## Backlog wave 1 (Dec 23, Emin approved on the mock page; branch claude/project-thread-bfpb42)
Not compiled here (no Swift compiler). DONE means "code written, needs your build and screenshot".
- Body measurements on one screen (BodyMetricsView) — DONE: your front progress photo (or your render) with 7 tap points, weight + body fat estimate, change since start / since last time, colours follow your goal (smaller waist = green), update sheet with -/+, trend per measurement, estimated max and resting calories tools, Photos tile opens the old Body Tracking screen (nothing removed).
- Lock Screen + Dynamic Island set logging (PayaSessionLiveActivityV2) — DONE: -/+ weight and reps, +15 s and Skip while resting, rest ring, next set, all words in the app's language. Old PayaSessionLiveActivity file kept.
- Gym Duo (CrewHomeCard, CrewDetailView, CrewService) — DONE in the app: Home card shows 3A photo duel for 2 people and 3B weekly board for 3-6; compare by Race / Week / Month / 6 months / Year; stake; 12-week map; invite link + QR (7 days, up to 6 people); choose what friends see (training days always, volume, sets and records; set weights never); clap; block; report; leave.
  - NEEDS: run supabase/migrations/20261223000000_gym_duo_crews.sql on Supabase (not run yet, waits for your yes). Until then the card shows an error when you start a race.
  - Friends' photos: not shared yet (friend shows as a coloured letter). Proposal for later.
- Hooks in shared files (one line each): PayaWidgetsBundle (V2), PulseTrainView (.lockScreenSetControls), TrainViewModel (activeExerciseForDisplay internal), BodyMeasuresView (row opens BodyMetricsView), PulseDashboard (CrewHomeCard), PayaApp (invite links).
- Words: Paya/BacklogWave1.xcstrings (az, en, tr, ru).

## Backlog wave 2: supplements and medicines (Dec 23, Emin liked all 3 mocks; inside Sağlamlıq; 1.0 = supplements + medicines)
Not compiled here. DONE means "code written, needs your build and screenshot".
- Today (DosesTodayCard in Sağlamlıq → DosesTodayView) — DONE: ring "2/4", next dose card with Skip / I took it, Add · Refill · History tiles, today's list (supplements and medicines, "as needed" medicines with their own Take), "after workout" doses become due when you finish a workout, protein shakes add their grams to Food, all-done sheet with streak and week row.
- Item card (DoseItemCardView) — DONE: purpose tag, when (morning, lunch, evening, before/after workout, set times), stock + per dose + unit + refill, medicine course "Day 4 of 7" + finish course, prescriber (optional), protein per dose.
- Refill calendar (RefillCalendarView) — DONE: run-out and course-end days with icons, page flip between months.
- Lock Screen + Dynamic Island dose card (DoseLiveActivityWidget, TakeDoseIntent) — DONE: capsule, name, time, DUE tag, Take button, tick after. The workout keeps the island while it runs.
- Dose card on time without opening Paya (Dec 23, review 3) — DONE, needs your build and screenshot. Three paths, no server needed:
  - Reminder at the dose time: time-sensitive notification with "I took it" and "In 10 min" buttons (works with Paya closed). Planned one day at a time, up to 7 days ahead, so a dose taken early cancels that day's reminder. Only items whose card was saved (as before); daily medicines with a saved card too (the old 9:30 medicine reminder stays).
  - Live Activity starts early: when you open or leave Paya and a dose is due within 7.5 hours, the Lock Screen card shows at once with "NEXT" and a countdown; at the dose time iOS turns it to "DUE" by itself. Taking it from the card starts the next one.
  - Lock Screen widget "Supplements and medicines" (rectangular, round, one line): next dose, turns to DUE exactly on time, Take button.
  - Push from a server (APNs push-to-start) not built: needs an APNs key + a Supabase edge function. See review-3 report.
- Capsule pour after "I took it" (CapsulePourView) — DONE, off with Reduce Motion.
- Reminders: supplement times and refill reminder 5 days before stock runs out (local notifications). Medicine reminders stay with the existing scheduler.
- Kept as they were: Medications screen (pharmacy, flare link), Supplements list in Qida, the supplement checklist.
- New details (times, stock, course...) are saved in a small file on the phone, not in the database. Backup (Dec 23, review 3) — DONE: the backup file now also holds supplements, medicines, medicine dose logs, the supplement checklist per day and these details (old backup files still open). Cloud backup: each supplement / medicine row carries its details in a new column dose_meta; run supabase/migrations/20261223000200_dose_meta.sql once (also at the end of safe_setup.sql, "4 Copy Database Setup"). Until then the cloud backup works as before, without the details.
- Fixed in review 3: item colours changed on every launch; the Food checklist tick did not count for supplements taken 2+ times a day; "I took it" did not add the supplement's food entry like the checklist does; weekly medicines showed as due on a different day than the Medications screen; skip 08:30 then take 20:00 showed the wrong time as taken; times broke on phones set to 12-hour clock; the item card showed "Morning" while the list used the old timing; Refill tile mixed units and days; sign-out now also wipes the dose file.
- Hooks: PulseHealthView (DosesTodayCard after the check-in), PayaWidgetsBundle (DoseLiveActivityWidget).

## Backlog wave 3: train with a friend + calendar (Dec 23, Emin's picks: 1B, 2B, 3B, 4A, 5A, 6A, 7A)
Not compiled here. DONE means "code written, needs your build and screenshot".
- 1B Partner on one phone, side by side (PartnerSideBySideView) — DONE: Workout tools → Train together. Two columns (You / partner) on today's exercises, kg and reps steppers, Log per person, one shared rest timer. Finish saves your sets as a normal workout in your account; the partner's sets become a QR + link (paya://partner/import) that their phone opens and adds to their own account (no second profile, Dec 22 rule). Locked while a normal workout is running.
- 2B Two phones, shared timer (DuoTimerView) — DONE: Workout tools → Train together → Shared timer. Finds the partner's phone nearby (Wi-Fi / Bluetooth, no internet), asks before joining, one rest ring on both phones, both set counts, "I'm ready" ping. It counts sets for the timer only; the workout itself is still logged in the normal workout screen. Info.plist: NSLocalNetworkUsageDescription + NSBonjourServices added.
- 3B Training age timeline (TrainingAgeCard) — DONE: İrəliləyiş overview, under the habit grid. Months of consistent weeks (weeks with a gym workout), line Start · 3 mo · 6 mo · 1 yr · 2 yr, your picture at today's spot (latest front progress photo, else your render), one line on normal strength gain per month for that age.
- 4A Fatigue over time (FatigueWeeksCard) — DONE: İrəliləyiş → Load, under "This week". Same front + back body, buttons −3 · −2 · −1 · Now. Colour = that week's sets vs the muscle's own 8-week average (green fresh, amber recovering, red tired).
- 5A Common mistakes + alternatives (ExerciseMistakesCard) — DONE: exercise page, under Swap / Skip / Library. 3 mistakes with the fix for 30 common exercises (az / en / tr / ru), then the exercise's alternatives tagged Home or Gym; a tap swaps for today with the same swap the Swap tile uses.
- 6A Copy a friend's plan by link and QR (PlanShareSheet, PlanImportSheet) — DONE: Workout tools → Train together → Share my plan. Days with exercises, sets, reps, rest; weights are not shared. The friend's days are ADDED as new unscheduled days ("Tural · Push"); their own plan is never replaced.
- 7A Month calendar with icons (MonthIconCalendarView) — DONE: Home's This week card now opens it. Push / pull / legs / full body / cardio / rest icons instead of A / B / C, green tint on done days, dimmed missed days, orange ring on today, page flip between months, tap a day then a workout to review / edit it. The previous calendar is kept: toolbar button "Classic view".
- Hooks (one line each): PayaApp (.wave3LinkHandler + Wave3Inbox in onOpenURL), PulseProgressView (TrainingAgeCard, FatigueWeeksCard), ExercisePageTop (ExerciseMistakesCard), PulseDashboard (calendar sheet), TrainToolsSheet (Train together section) + PulseTrainView (passes today's exercises), CrewViews (myCrewPicture made internal).
- Nothing removed, hidden or merged.

## Bədən şəklim: each person's own body picture (Dec 23, Emin picked "B · Addım-addım")
Not compiled here. DONE means "code written, needs your build and screenshot".
- Own picture per person (BodyPictureStore) — DONE: front.png + back.png in Application Support/BodyPicture/<profile>, complete file protection, never uploaded. On save the person is cut out (Vision), cropped and fitted to the muscle map's 564 x 1008 frame. Nobody sees anybody else's picture; with no picture every body map shows the standard artwork.
- Wizard (BodyPictureWizard) — DONE: 1/4 two photos (Camera or Photos), 2/4 the prompt (EN / AZ switch, copy, send photos + prompt, Gemini / ChatGPT chips), 3/4 pick the two AI results, 4/4 preview on the muscle map + "Gym Duo-da göstər" (off by default) + save. Step 1 photos are never saved by Paya.
- Ways in — DONE: Profile → "Bədən şəklim" row (opens the wizard, or a sheet with both pictures, Gym Duo switch, Dəyiş, Sil); Home body: "+ Öz şəklini qoy" chip when there is no picture; Muscle Map card: small person button when there is no picture.
- Body maps that now show the person's own picture when they have one: Home, Train hero, exercise page, progress maps, fatigue weeks (already asked for it), plus Muscle Map card, session celebration, exercise muscle sheet, weekly body map (MuscleMapPro), exercise card, soreness card, body exercise browser. Body measurements: progress photo, else own picture, else the standard figure (points moved to fit it). Gym Duo: progress photo, else own picture only with "Gym Duo-da göstər" on.
- The emin-front-cut / emin-back-cut image sets stay in Assets for now (your call), but no code uses them any more.

## Backlog wave 4: friends and the week (Dec 23, Emin picked A for all 4)
Not compiled here. DONE means "code written, needs your build and screenshot". Coded on branch claude/project-thread-bfpb42; merge only after Emin's redesign build.
- 1A Friends' status, today strip (FriendStatusStrip) — DONE: Home, above the Gym Duo card, only when you have a crew. Faces with a ring: green trained today, orange pulsing at the gym now, grey not yet. Tap a face for split and minutes. When a friend has the same split today: one line + "Go together" (system share sheet, you pick WhatsApp etc.).
- 2A Weekly duel, tug bar (WeeklyDuelCard) — DONE: Home, under the Gym Duo card, only with a crew. You vs a friend, Monday to Sunday, scored as % of each person's own weekly goal (planned training days). Days left, last week's winner. 3+ people: pick the opponent; default is the closest one.
- 3A Invite reward, steps (InviteRewardSheet) — DONE: Workout tools → Train together → Invite friends. Friends who joined with your codes count: 1 → 1 week, 3 → 1 month, 5 → 3 months of Pro. Pro is open for everyone now, so it counts and shows only; nothing is granted yet (InviteReward.earnedDays for later). Invite button makes a crew link + QR (creates the crew if you have none).
- 4A Weekly plan strip, dots (WeekPlanStripCard) — DONE: Home's "This week" card place. Dots: done ✓, partial (under 70% of planned sets, amber ring), missed (grey dashed, never red), today (orange ring + split icon), rest, planned. Today's workout under it with one Start (goes to the Workout tab, like the big button). Keeps "This week n/goal", last workout and the calendar tap. HomeWeekCard stays in the code.
- New table crew_status (today's split, "at the gym now", weekly goal; no weights): supabase/migrations/20261223010000_crew_status.sql, also appended to gym-duo-tables.sql so one run covers both. "At the gym now" updates every 2 minutes while Home is open.
- Hooks: PulseDashboard (3 lines: FriendStatusStrip, WeeklyDuelCard, WeekPlanStripCard in HomeWeekCard's spot), TrainToolsSheet (Invite friends row).
- Proposal only, not done: Home now has two Start buttons (the big one and the strip's) and three crew cards. Combine later only if Emin says so.
- Nothing removed, hidden or merged.

## G3 B and G4 A (Dec 23, Emin's picks)
Not compiled here. DONE means "code written, needs your build and screenshot". Branch claude/g-picks-b.
- G3 B Həftən card (WeekReviewCard, NoopRound2Views.swift) — DONE: 7-day bar chart of Paya's daily load (same DailyLoad score as the Home load ring, number on each bar), three rings: workouts vs plan (training days, default 3) with "+6 keçən həftədən" under it, average daily load as % of today's target (same target and colours as the Home ring), sleep (nightly average vs 8 h). Heart-recovery % stays as the big number when both weeks have 3+ HRV days. "Şəkil kimi paylaş" opens WeekShareSheet: dark poster (load chart + rings + small "Paya" wordmark), Hekayə 9:16 (1080×1920) or Kvadrat (1080×1080), Share as PNG, Copy, Instagram Story (story size, when set up). The old text-only share is replaced by the image share (it was the card's only share action).
- G4 A Yeməyi saxla (CreateSavedMealTemplateSheet, QuickMealTemplates.swift) — DONE: big name + description, 6 meal-type chips with icons, 2×2 coloured macro tiles (calorie tile shows the macro estimate as its placeholder; empty calories still calculated on save), price card with live "X ₼ / 10 q zülal", short note and tip, big Saxla at the bottom (moved from the top bar; stays above the keyboard), keyboard Done button. Same validation (name + protein > 0); "34,5" now accepted. All fields kept.
- Nothing removed, hidden or merged.

## Backlog wave 5 (Dec 23, Emin's picks: 1B, 2B, 3A, 4B, 5A, 6A)
Not compiled here. Coded on branch claude/project-thread-bfpb42 only; NOT on the build branch until Emin says so.
- 2B Supplements in the workout, rest chip (RestDoseChip) — DONE: on the first rest of a workout, a before-workout dose that is still due shows as one chip with "I took it" (same take as Sağlamlıq). Later rests show nothing. Hook: LiveDock, under the smart rest hint.
- 3A Supplements on Apple Watch, one list with medicines (WatchDoseBridge) — DONE: today's supplement doses go to the Watch with the medicines; the Watch's existing Taken button logs them on the phone. Taking a dose on the phone refreshes the Watch. No Watch code changed, so the Watch screen title still says Medications (proposal: rename to "Qəbullar" when Emin agrees).
- 4B Stopwatch as its own tool (StopwatchSheet) — DONE: Workout tools → Exercises → Stopwatch. Start / Stop, Lap / Reset, lap list; screen stays awake while it runs.
- 6A Gym Duo share as a picture (CrewShareCard, CrewPictureShareButton) — DONE: the Share button on the Gym Duo screen now shares a picture (you and your friend side by side, training days, who leads, days left, stake) with the old text as caption. Falls back to text if the picture can't be made.
- Fix on the build branch (8c6d9fa): the wave 4 week strip's Start button said "Başlanğıc"; now "Başla".
- 1B Effort, automatic from the Watch (Wave5Effort, EffortLockChip) — DONE: during rest the lock screen shows the last set's effort, "Ağır · nəbz 168", read from the Watch (reps left from rep speed when the Watch sent rep data, else peak heart rate vs your max). One button corrects it ("Asan idi" / "Ağır idi"). The read is saved as the set's effort only if you hadn't rated it; a correction always wins. Live Activity state got 2 optional fields (both targets). Needs the Watch: no Watch data, no chip.
- 5A Dose streak share, filling jar (DoseJarCard, DoseJarShareButton) — DONE: the "all taken" sheet has a Share button with a picture of a jar holding one capsule per streak day (up to 30), in your doses' colours.
- Nothing removed, hidden or merged.

## Backlog wave 6 (Dec 23, Emin's picks: 1A round 2, 2A, 3B round 2, 4B, 5B)
Not compiled here. Coded on branch claude/project-thread-bfpb42 only; NOT on the build branch until Emin says so. All in Paya/Wave6.swift unless named.
- 1A Puls as two dials (PulseGaugesCard) — DONE: İrəliləyiş, right above the "Heart rate" fold-out. Left dial: heart load this week vs the 4 weeks before (0.8–1.3 = your usual, green; higher turns amber, then red). Right dial: latest one-minute heart-rate drop (25+ good, 13–24 fair, under 13 slow), "bərpa · 26 vur". Switch: this week / 2 weeks ago. Hidden when there is no heart data. The old 30-day load and HR recovery tiles stay below.
- 2A Crew feed, today list (CrewTodayFeed) — DONE: top of the Gym Duo screen, only with a crew. Everyone who trained today, newest first: face, split icon + name, sets, time, clap button with today's clap count (your own row shows claps received). "Gecə yarısı sıfırlanır". Uses the existing claps table.
- 3B Year race line (YearRaceCard) — DONE: Gym Duo screen, under the heat map. Two running lines of training days since January 1 (you vs the friend picked at the top), who leads by how many days, month arrows to step back through the year. Uses the 400 days the app already loads.
- 4B Targets as a plate (TargetPlateCard) — DONE: in the Protein sheet on Qida (under the macro card) with goal chips, and on Profile → Goal (no chips there, the page has its own). Ring split into protein / fat / carbs around today's calories, grams under it, line "83 kq · məşq günü · +250 kkal" (difference from your upkeep calories). Fat is 27% of calories and carbs are the rest: a display split only, no new stored target. Changing the goal does what the goal page does (new targets + supplements for the goal).
- 5B Rest-day doses move to the morning (DoseStore, DoseReminders, DosesViews) — DONE: on a rest day (no planned training day, no workout done, none running), supplements and medicines set to before/after workout show at one morning time, "09:00 · istirahət günü saatı", and get a reminder then ("Bu gün istirahət günüdür"). Training days keep the workout timing. The time is one setting for all such doses, in the item card under When ("İstirahət günləri"), default 09:00.
- Strings: 35 new keys in BacklogWave1 (az/en/tr/ru).
- Nothing removed, hidden or merged.

## Backlog wave 7 fixes (Dec 23, no pick needed; file order)
Not compiled here. Branch claude/project-thread-bfpb42 only.
- E1.9 Training Activity (TrainingHeatmapCard): Sessions / Active days / Avg per week now count only the 13 weeks the grid shows (they counted every workout ever).
- "Back" showing "Geri" (the button word) where the muscle or the body side is meant: muscle names now go through DeepL10n.muscle ("Kürək") in Program science, Session advisor, Smart program, Training insights, Soreness gate, Muscle freshness, Personalization focus; front/back labels on body figures say "Arxa" (Soreness, Exercise card, Body exercise browser).
- "t / klbs / tonnes": Last session card and Volume PR card now show "13 079 kq" (VolumeText). Share card posters keep their tonnes on purpose.
- Fatigue Index card: level badge, trend line and "N sessions" were English (plain strings never looked up); now translated.
- Wave 7 design items (all-time period, light mode, Puls inner cards, food list) wait for Emin's picks: claude.ai/artifact/3MKVx1i9MJvBkkbffivFX3
- Nothing removed, hidden or merged.

## Backlog wave 7 picks (Dec 23, Emin: 1A, 2A, 3B, 4A)
Not compiled here. Branch claude/project-thread-bfpb42 only, off the build branch.
- 1A Gym Duo "All" option — DONE: the compare switch has a 6th choice, Hamısı, counted from the first day either of you has data to today, with "… -dən bəri" under the bars. Older history (more than 400 days back) loads trained days only, so the answer stays small.
- 2A Light mode follows the phone — DONE (biggest change of the wave): the forced dark mode is gone from 20 screens; Paya now follows the phone. Colour tokens (canvas, cards, text, metric colours, tracks) have a light and a dark value, the 3 colour assets got light variants, about 220 fixed-white texts/lines in 84 files now use Pulse.ink (white in dark, near-black in light). Kept dark on purpose: share posters (share sheets, share gallery, week share, activity share), session celebration, camera scanners, text on photos. NOT checked: how each screen really looks in light mode; expect a few spots (white text on a picture, a dark-only image) that need a fix from screenshots.
- 3B Puls inner cards coloured by load — DONE: 30-day load bars are green (your usual), amber (more) or red (heavy) against your own median, with a soft "usual" band, legend adi / çox / ağır, tap a bar for its date and load. A/B/C colours and legend are gone. HR recovery card: one word in colour (Yaxşı / Orta / Yavaş), the big number "26 vur, 1 dəqiqədə", the value over each bar, bars in the same 3 colours.
- 4A Add food tiles — DONE: 3 even tiles per row, name on 2 lines (never shrunk below 13 pt), one line under it: the cooking note if there is one, else protein per 100 g. The three AI buttons (Təsvir et / Foto / Resept) moved into a bar pinned under the title, so the list scrolls under them and nothing overlaps.
- Nothing removed, hidden or merged.
- Turkish and Russian translation: dropped by Emin (Dec 23, "No need turkish and russian"). Strings already translated stay.

## Backlog H: 3D exercises (Dec 24, Emin's picks 1A 2A 3B 4A 5A 6A)
Not compiled here (no Swift compiler). Branch claude/project-thread-bfpb42 only, off the build branch until Emin says so.
- Source: github.com/cihataykas/talktofit-3d-exercises, MIT (copyright Mustafa Cihat Aykaş), commit 80680b7. The TalktoFit name and logo are not shown anywhere.
- Package check (done before coding): the Swift player has everything the picks need: drag/pinch/turn, good form vs each mistake (camera moves to that body part), tap or pick one muscle to light it. iOS 18, same as Paya.
- Name check: 64 of Paya's 68 program exercise names (warm-ups included) map to a 3D clip, and 128 of 134 swap exercises. No clip for: band pull-aparts, elbow circles, wrist circles, overhead reach & hold (they keep photos). Library exercises (873) are matched by name at run time; the ones that don't match keep photos.
- How it is added: a local Swift package in the repo, LocalPackages/Paya3D (the player code copied, two types renamed so they don't clash with Paya's own "Exercise"), linked to the Paya app target in project.pbxproj. Nothing is downloaded at build time.
- 4A Program exercises inside the app — DONE: 58 program moves (male model) ship in the app, about 30 MB. Everything else, and the female model (profile sex = female), downloads on first open from GitHub (pinned commit) and stays in the phone's cache.
- 1A 3D on top of the exercise page — DONE: program exercise page (ExerciseInfoSheet) and library page (ExerciseDetailView). Switch "3D | Şəkillər" on top; the photo cross-fade / carousel is one tap away, nothing removed. No match or download failed: photos as before.
- 6A Muscle highlight — DONE: chips under the 3D model, one per worked muscle (dot strength = how hard it works). Tap a chip: only that muscle lights; tap again: all. Tapping the body itself also works.
- 3B Right and wrong form side by side — DONE: "Düzgün və səhv forma" on both exercise pages: a chip per mistake (Boyun, Bel, Dirsəklər …), two players under it, green "Düzgün" left, red "Səhv" right.
- 2A Small loop in the set card — DONE: the current set's card shows a 48 pt looping 3D at the left of "Aim 8–10 reps". Tap opens a big 3D sheet (with muscle chips and the right/wrong pair). Shown only when the clip is already on the phone, so a workout never waits on a download.
- 5A License notice — DONE: Settings → About → Lisenziyalar, full MIT text word for word.
- Not checked: build, how the 3D looks in light and dark mode, speed with 3 players on one page, download on a slow network. Privacy policy does not mention the GitHub download yet (it sends only the phone's IP to GitHub, no user data): proposal to add one line.
- Nothing removed, hidden or merged.
- Dec 24 06:34 (Emin: "Add all"): waves 5, 6, 7 and H merged into the build branch feature/health-tracking-and-ux-falxux (40374a1). Still not compiled; waiting on his build.

## Open-items pass + code check (Dec 24, Emin: "Continue backlog task")
- Backlog read in file order for anything still open. All picked items are coded and in the build branch (Noop D1–D18 all placed on screens, E, F, G, Watch 20, waves 1–7, H).
- Privacy policy: the GitHub line now also names the 3D exercise animations (app policy + website/privacy.html). Only the IP address reaches GitHub.
- Still open, need Emin: (1) dose reminders by server push (APNs) are not built; they need an Apple push key from his developer account; the phone's own reminders work without it. (2) Noop idea 2: training variety ("monotony") is shown on İrəliləyiş but is not part of the readiness verdict; adding it would change how readiness is scored, so it waits for his OK.
- Code check of everything since 2c46b7c (44 commits, 175 Swift files): no duplicate types in any target, no unknown type names, no unknown Pulse/BW/DeepL10n/Haptics members, all BW keys present, no Paya-only code in the Watch/widget targets, no new screen left unlinked, no new English-only text, no SwiftData model changes.
- Fixed from the check: the 3D small loop (2A) and the right/wrong pair (3B) looked up their exercise in onAppear on an empty Group, which never runs, so they would never have shown; now looked up when the view is made. Same bug fixed in two wave 5 items: the rest-day dose chip (2B) and the jar share button (5A).
- Same pattern in 7 older cards (not from the backlog, left as they are): Muscle freshness map, Muscle volume chart, Soreness correlation, Strength radar, Training consistency banner, Coach feedback notes, Adaptive "steady 8 weeks" ask. If one of these never shows on his phone, this is the likely cause.
- Not verified: anything a compiler would catch beyond these pattern checks (types, optionals, argument types). Build errors pasted from Xcode get fixed right away.
- Dec 24 07:50 (Emin: "Fix the 7 cards"): same fix in the 7 older cards (Muscle freshness map, Muscle volume chart, Soreness correlation, Strength radar, Training consistency banner, Coach notes, Adaptive level-up ask): a 1 pt placeholder while empty, so their loading runs. Nothing removed, hidden or merged. Side effect: when a card has nothing to show, its list may keep one small gap (the list's spacing). Not compiled.
- Dec 24 07:55 (Emin: "Count variety"): training variety now counts in the readiness score, weight 10% (next to HRV 40, resting HR 25, sleep 25, yesterday's load 10, check-in 15; the score divides by the weights present). Same 7 days and same number as the "Variety this week" card, so the two never disagree: mixed days 85, alike 65, every day the same 45; under 3 training days it is left out. Readiness detail shows it as its own row "Məşq müxtəlifliyi" with icon, explanation and advice. The İrəliləyiş card stays as it is. Not compiled.
- Apple push key (server dose reminders): stays with Emin, not built.

## T. Tech debt (Dec 24, from Emin's build)
Not compiled. Branch claude/project-thread-bfpb42 and the build branch.
- T2 Rekord tarixçəsi chip black on black — FIXED: selected chip text is Pulse.onInk (white in light, near-black in dark).
- Light-mode sweep found while fixing T2 (all from wave 7's white→ink change): 23 texts/icons on solid colour fills (Onboarding Continue buttons, Log, Log check-in, Save key, Bathroom, Describe food, Aze quick add, Profile "Active", Body composition, Fatigue, Wearable, Adaptive, Settings icons, photo angle badge) back to white; the check-in and Save buttons keep grey text when disabled. 20 tracks/bands/skeletons drawn in white at low opacity (invisible on the light canvas) now use Pulse.ink: PulseRing track, wave bar, shimmer/skeletons, cardio bar, activity cards, readiness bands, learning ring, metric explorer, baseline reset, program import.
- T1 Bərpa dots — cause: band drawn in white (invisible in light mode), value only on tap, chart labels "3/4" are az one-letter weekdays. Chart fixed: short weekday names, always full 7/30 days, value over each bar (7 days), "· ms" in title. Signal rows: Emin picked A number + band (coded, see below). Nothing removed.
- T3 tappable invite link (Dec 24) — DONE in code: Emin picked "Invite page live" (Dec 24 14:59). docs/join.html pushed to main (a5b520d), so GitHub Pages serves https://eminhuseyn313.github.io/Paya/join.html; the https invite link (CrewService/CrewInviteInbox) is now in the build branch. Page not opened from here (github.io blocked for this session); Emin to check it opens. Not compiled.

# U. New ideas round (Dec 24, expert panel: product designer, QA, UX writer, fitness coach, competitor apps)
Proposals only, for Emin to order. Checked against Paya's code first: none of these exist yet. Mocks before any code. Nothing existing removed.
| # | Idea | What the user gets | Seen in | Effort |
|---|---|---|---|---|
| U1 | Form video check | Film one set with the phone, see it next to the 3D right form (uses H) | Coach, Hevy community, form-check apps | M |
| U2 | Machine settings per exercise | Seat height, pin, grip saved once, shown when the exercise starts | Strong / Hevy notes | S |
| U3 | My gym's equipment | Tick the machines your gym has; swaps and new plans use only those | Fitbod | M |
| U4 | Streak freeze | One missed day a month doesn't break the streak (rest days already don't) | Duolingo, Apple Fitness | S |
| U5 | Home Screen dose widget | Next dose with an "İçdim" button on the Home Screen (lock screen widget and Live Activity exist) | Medisafe | S |
| U6 | Gym arrival | Phone notices you're at your gym and offers today's workout, one tap to start | Apple Fitness, Strava | M |
| U7 | Pre-workout fuel nudge | 60–90 min before the planned workout: eat, coffee, water, from your plan time | Coach, Whoop | S |
| U8 | Medicine buddy | A person you choose gets a message if an important medicine is missed (opt-in, per medicine) | Medisafe "Medfriend" | M |
- U1–U8 mocks (Dec 24, Emin picked "New ideas" next): one page, 2 options each, tap to pick; the order he taps = build order (claude.ai/artifact/63DNKCoR3QciBVewcp6qr8). No code before his picks.
- Emin's picks (Dec 24), build order U1→U8: U1 Dəyiş, U2 A, U3 B, U4 A, U5 A, U6 A, U7 A, U8 Dəyiş. New options for U1 and U8: claude.ai/artifact/7sB2dJL2Qo4JWH3bEd5pAx (U1 A score every rep / B lowest point + knee angle; U8 A weekly summary to one person / B full-screen reminder only for you). Waiting on his pick.
- U2 A — CODED: chip row under the exercise name on the card (machines, cables, barbells): "Oturacaq 4 · Ayaq: orta". Tap opens a sheet with +/− and presets (Oturacaq, Pin, Söykənəcək, Ayaq yeri, Tutuş, Bucaq, Dayaq hündürlüyü). Saved per exercise per profile. MachineSettings.swift.
- U3 B — CODED: Training Profile → Equipment → "Zalımdakı avadanlıq": 12 picture tiles (Ştanq, Hantel, Kabel, Smith, Leg press, Hack squat, Ayaq aparatı, Pec deck, Turnik, Brus, Girya, Digər aparatlar). Save swaps current-plan exercises that need missing gear to the first listed alternative that fits ("Plan: 3 hərəkət dəyişdi"); old name kept as an alternative; new plans skip missing gear. GymInventory.swift.
- U4 A — CODED: the week streak saves itself once a calendar month: a past week one workout short keeps the streak (doesn't add). Snowflake next to the flame on Home when used this month. DayTotals WeekStreak.detail.
- U5 A — CODED: small Home Screen widget (same Paya dose widget, new size): pill, name, dose · İndi, "Qəbul etdim" button; "Hamısı · bu gün" when done.
- U6 A — CODED: Xatırlatmalar → "Zala gələndə" (off by default, asks Always location). Learns the gym from 2 workout starts within 200 m, watches that spot (150 m) with region monitoring; on arrival, on a planned day, not trained yet, once a day: "Zaldasan · Bu gün: …" with Başla. Gym spot stays on the phone (privacy text + Info.plist updated). GymArrival.swift.
- U7 A — CODED: Xatırlatmalar → "Məşqdən əvvəl yemək" (on with training reminders): one notification 90 min before your usual workout start (median of last 10, else reminder time), "18:30 məşq · İndi yüngül ye: banan və ya yoqurt", button Etdim. Not before 06:00 or in quiet hours.
- None of U2–U7 compiled here.
- U1 A (Emin, Dec 24 13:14) — CODED: "Formamı yoxla" button under the 3D right/wrong form (exercise info sheet and exercise page). Full-screen back camera, live body-pose detection on the phone (Apple Vision; nothing saved or sent), live rep count; on "Seti bitir" every rep is a green/amber/red chip, tap one for its frame and one tip (depth, lockout, speed, left/right). Joint chosen from the exercise name (knee for squats/lunges, hip for hinges, elbow for presses/pulls/curls). Camera text in Info.plist and privacy policy updated. FormCheck.swift. Not compiled.
- U8 "Dəyiş" again (Dec 24): round 3 options A Apple Watch keeps tapping (every 10 min, 3 times) until "Qəbul etdim" / B monthly report for your doctor (PDF you send yourself). claude.ai/artifact/34nnQWFCyQJjPS6bDufTsY. No code until his pick.
- U8 A (Emin, Dec 24 14:00) — CODED: medicine card → "Vacib: israrla xatırlat". If the dose isn't marked, the reminder comes back every 10 min, 3 times ("Hələ qeyd olunmayıb · 1/3"), with the "Qəbul etdim" button; iOS shows it and taps on Apple Watch while the iPhone is locked. Taking the dose clears the rest. Replaces the 1-hour follow-up for that medicine only. Not compiled.
- U1–U8 all coded (Dec 24). Next: Emin's call.
- Dec 24 check of everything listed as coded: two items exist in code but are on no screen: NextFoodCard (Qida, dropped in the E2 build, b263bfa) and ShareCardsRow (dropped from 4 screens Dec 20, 169a8ae; ShareCardsSheet still opens from Sağlamlıq). DailyWhyCard also left Home Dec 20. Everything else named in this file is in code and used by a screen. Not compiled.
- T1 pick A (Dec 24) — CODED (46d9da9): every Bərpa row shows the number, a grey band for your normal range, "normal lo–hi" and one word; tap for one sentence. Legend "Grey band = your normal · dot = today".
- T4 icon B (Dec 24) — CODED (46d9da9): three-rings icon for iPhone (light, dark, tinted) and Watch. Old icon kept in docs/old-app-icon.
- T4 notifications A (Dec 24) — CODED (793cc9c): every reminder is a short title + one line + one button (Başla / Bax / Etdim), plain Azerbaijani, no "flare risk" words on the lock screen. NotificationCopy.swift.
- T5 timing A (Dec 24) — CODED: morning doses 15 min after you wake (today's wake from Health, else your usual one), evening doses 30 min before your usual bedtime, midday doses 2 min after you log a meal (10:00–16:00), after-workout doses 5 min after Finish, before-workout doses when a workout starts; a missed dose gets one more reminder 1 hour later, then quiet. Without Health sleep data the old fixed times stay. DoseAnchors.swift.
- T5 Home A (Dec 24) — CODED: a dose due now is a card at the very top of Home (pill, name · dose, "İndi · oyandın", "Qəbul etdim" + "30 dəq"); hidden when nothing is due; "+2" when more are due. HomeDoseDueCard.swift.
- None of T1/T4/T5 compiled here. T3 still waits for Emin's OK to put join.html live on main.

## V. New items (Dec 24 evening)
- V1 Plate food logging (Emin, Dec 24: "Add to baxklog" with a screen recording, saved as paya-backlog/shots/plate-food-logging-idea-2026-12-24.mp4 + stills). The video is a design concept posted on X ("log your lunch by putting it on a plate"): a plate in the middle, food chips in a row below (avocado, broccoli, egg, tomato…), you drag a food onto the plate, a green ring around the plate fills and the meal's kcal counts up (410 → 570 → 670 of a 700 kcal lunch budget), one "Log lunch" button. Paya idea: a playful way to build a meal in Qida. Mocks first, Emin picks; not started.
- V2 App slow / buttons react late (Emin, Dec 24 after the crash fix). First fix pushed 16f72bb (3D views cached their profile/clip checks; Home dose card timer). Still slow per Emin; waiting on which screen and a recording of the slowness itself.
  - Dec 24 recording (shots/paya-slowness-2026-12-24.mp4, 89 s, stills beside it): Home → Bərpa → Həftən share → Davət QR → Paya-dan soruş → Paya nə öyrənib → Məşq/Tarixçə → Qidalanma → Həyat tərzi planı → Sağlamlıq. Sheets open and close within ~0.5 s in the frames. The screen stands still 7 s on Qidalanma (0:51–0:58) and 1.5–2.6 s at 6 other points; the recording shows no finger, so not yet known whether those were waits after a tap.
- Dec 24 "Do all" (Emin): 3 dropped cards back on screen — DailyWhyCard and ShareCardsRow on Home after the list (as before 20 Dec; the "why" card also got its empty-Group fix and loads once per app run), NextFoodCard at the top of Qidalanma's Bu gün (as before 22 Dec). Nothing removed. Not compiled.
- V1 mocks ready: claude.ai/artifact/YHLvpZnimKx444zBRhJYpQ (A drop food on the plate, ring fills / B plate in 4 parts: zülal, karbo, tərəvəz, yağ). No code before his pick.
- Gym Duo tables: Emin ran supabase/safe_setup.sql on Dec 23 (18:11); no SQL changed since, nothing new to run.
- Dec 24 V1 pick (Emin): A, drop on the plate. Coded: Paya/PlateLogView.swift (your recent foods + common ones as tiles; tap → lands on the plate, ring fills toward this meal's share of today's calories; one button logs the meal). Opened from a new "Boşqab" button beside "Add food" on Qidalanma's next-food card. All other ways of logging stay. Not compiled.
- Dec 24 plan (Emin): "expand the list of features to complete everything what's left, then test." Next: new ideas round W (mocks first, his picks, he gives order), then one combined test list at the end.

## W — new ideas round (Dec 24, mocks only, waiting on Emin's picks and order)
Mocks: claude.ai/artifact/XQFbKq5H8Lbd7ppdgjKqmj. Each checked against the code first; none exists yet.
- W1 Vaxtım azdır: A pick 20/30/45 min, plan fits / B superset pairs to shorten
- W2 Hədəf tarixi: A "~12 mart" date card / B progress bar start → goal
- W3 Qulaqda məşqçi (AirPods voice): A rest end + next set / B counts reps too
- W4 Seti səslə yaz: A hold mic, say "80, 8" / B AirPods asks after each set
- W5 Səfər rejimi: A one switch + days / B pick hotel gym gear
- W6 Alış-veriş siyahısı: A from your most-eaten foods / B to fill the protein gap
- W7 Dostlarla həftə cədvəli: A gym days / B % of plan done
- W8 Məşqdə musiqi (Apple Music): A mini player / B playlist starts with the workout
- Dec 24 W picks (Emin): W1 A, W2 B, W3 Dəyiş, W4 B, W5 A, W6 A, W7 A, W8 A; order W1→W8.
  - W1 A coded: "Vaxtım azdır" chip on Məşq (20/30/45 min → TrainViewModel.applyTimeBudget keeps exercises in order at 2.5 min/set; "Tam plan" undoes). The old "Short · 20 min" chip stays.
  - W2 B coded: GoalPathCard on İrəliləyiş under the Weight tile (first weight → goal bar, "N kq getdi", "~date" from ProjectionEngine trend).
  - W3: new options page claude.ai/artifact/1quLRqAqCFG9mqMeQ2fqz2 (A screen-free workout / B choose when it speaks). Waiting on pick.
  - W4 B coded: VoiceSetLogger, off by default, Settings → Training "Seti səslə yaz". After a set: "Neçə dəfə vurdun?" (Turkish voice; iOS has no Azerbaijani), listens 5 s, "8" or "80, 8" fixes the set. Mic text + privacy line updated.
  - W5 A coded: "Səfərdəyəm" chip on Məşq (3/5/7 days, "Qayıtdım"); TravelMode swaps barbell/cable/machine moves to dumbbell/bodyweight for today only, ends by itself.
  - W6 A coded: GroceryListView + "Bazar siyahısı" row on Qidalanma (your most-logged foods of 30 days, usual portion, ticks reset weekly, Share).
  - W7 A: already existed (Gym Duo weekly board for crews of 3+, ranks by Days with claps). My code check missed it; no new code.
  - W8 A coded: WorkoutMusicBar on the live workout (Apple Music play/pause/next, song + art; asks Apple Music access on first tap). NSAppleMusicUsageDescription added.
  - None compiled yet.
  - W3 B coded (Emin's pick, Dec 24): VoiceCoach + Settings → Training → "Səsli məşqçi" (4 switches, all off until he chooses: rest over + next set, next exercise, new record, halfway; "Dinlə" preview). Hooks: RestTimer finish, TrainViewModel.toggleSet. Shares one voice with W4 so they don't talk over each other. Not compiled.
- Dec 24: every backlog item built. Next: Emin builds and tests with the combined checklist.
- Dec 24 (Emin "Fix week N too"): roadmap "Sən buradasan · həftə N" fixed. Cause: the start was saved the first time the card was opened, so it read week 1. Now RoadmapStart v2 starts at your first finished workout (backfilled once), repeats every round length (e.g. 12 weeks), and a goal change starts a new round that day. Not compiled. Goal / pain duplicate settings left as they are (his call).

## Audit Dec 24 evening (Emin: "Review the backlog and find out what is left") — nothing fixed yet, waiting on his order
Checked the build branch: no other branch holds code missing from it (main has only the website page). A code scan found 88 screens/cards that no screen opens; most are the old tabs replaced by the redesign. Open items:
- NOT BUILT: (1) widget does not refresh right after logging water/food, only when Home opens; (2) share cards 6/17/29 friend duels (now possible with Gym Duo), 31 supplement streak (now possible with the dose streak), 40 star sign, 43 flights climbed (new Health permission); (3) server dose reminders (needs his push key); (4) paywall items 9/11/14/16 parked while everyone is Pro.
- BUILT, NOT ON ANY SCREEN (dropped in earlier redesigns, no replacement found): Weekly review card, Momentum, Milestone celebration, Dynamic warm-up, Ready to train, Rest day card, Strain card, Correlation builder, Behaviour tags recovery card, Volume alert, Offline coach card, Pre-workout mood check, Last session card, Quick water card, Training consistency banner, Supplement timing card, Weekly plan card, Weekly stats card, Morning brief hero, Sleep stages card, Health narrative card. (Replaced, fine: old Train/Nutrition/Health/Progress tabs, session banner → VolumeVsLastRow, rest bar → live dock, describe-food card → "Type / say" button, activities card → Sağlamlıq row.)
- OPEN DECISIONS: goal set in 2 places; pain switch vs chronic condition; 3 exercise questions (dumbbell step, lunges per side, push-up share of body weight); share cards 40 and 43; which dropped cards come back.
- HIS STEPS: build + test list; deploy the coach server function (AI cards fail until then, can't check from here: Paya's Supabase isn't in my connector); USDA key; Apple Sign-in secrets; Facebook App ID (Instagram Stories button hidden); Xcode HealthKit Background Delivery tick; Apple push key (optional).
- Dec 24 (Emin "Do all in order"), audit follow-up:
  - Widget: water and food now update the widget right away (WidgetSnapshotWriter.patchToday from WaterStore.addWater and NutritionLog.recalculateTotals; reload batched 1.5 s). Not compiled.
  - Share cards (ShareCardsWave7.swift, ids 406/417/429/431, in the card gallery): 6 Birlikdə məşq (you + friend today, combined), 17 Həftəlik duel (gym days, volume/sets if shared), 29 Uduzan bişirir (who leads this week, rope picture), 31 Əlavə pasportu (dose streak 3+ days, stamps). Uses cached Gym Duo data only. Note: ids 6/17/29/31/40/43 had stand-in cards in Wave 6 already; those stay. 40 star sign and 43 flights climbed not built (need his yes). Not compiled.
  - X1–X21 hidden cards page: claude.ai/artifact/WfGQcHnurNiDWzo8ArQ6sw (bring back or leave hidden; my pick: bring back 9). No code before his picks.
  - Y1–Y5 decisions page: claude.ai/artifact/WL9ATrwJA3MDqgN2yVzBCs (goal linked in 2 places, pain switch linked to chronic condition, dumbbell step now 2.5 kg, lunges per side now, push-up 64% now).
  - His steps: double-click "3 Setup AI Server" (asks the USDA key and Apple Sign-in keys, deploys coach and the other server functions); Xcode Background Delivery tick; send Facebook App ID so I add it; Apple push key optional.

## BF — body picture fit (Dec 24, Emin's screenshot of his wife's Home)
- BF1 (was Z1) BUG: on another person's body picture the muscle shapes and chips float off the shoulders and arms. Cause: BodyHeatmapView.ownFront/ownBack shapes and HomeBodyHero.ownChipSpot are fixed points drawn for Emin's render (564 x 1008); BodyPictureStore only scales the person head-to-feet, so narrower shoulders or arms close to the body don't match.
- Proposed fix (mocks: claude.ai/artifact/ECmRT5PQg2VuXguMiEHfTQ): A automatic — when the picture is saved (and once for pictures already saved), Vision body pose finds shoulders, elbows, wrists, hips, knees, ankles; each muscle shape and chip is moved and scaled between the joints it sits on; if no pose is found, muscles fall back to a silhouette-width fit. B = A plus a "move the shoulder" step in the picture wizard. My pick A. No code before his pick.
- Same screenshot, 3-expert notes: all chips show 0 yet the line under says only "Chest is behind · 0 / 10–20"; chips sit on top of the muscle they name; quads chip ring + "9" reads like ")9"; "46" ring has no label and "Learning · 10/14 days" is unclear; legend colours shown while every muscle is grey. Proposed with Z1: hide 0 chips, put chips beside the body with a short line, one plain line when nothing was trained this week, name the ring.
- Gym Duo invite from Emin's wife was the old paya:// link: her phone runs a build from before T3. The build branch only makes https join links (CrewService.inviteLink, every share path uses it).
- Dec 24 (Emin "everything, the bugs, ideas … everything"), built with my suggested options where he hadn't picked (he can change any):
  - BF1 = Z1 A (his pick) CODED: BodyFit.swift finds shoulders/elbows/wrists/hips/knees/ankles with Vision on each saved body picture (once for old pictures), muscle shapes and labels move between those joints. Labels: no "0" labels, labels beside the body with a thin line, readiness ring named "Hazırlıq", "Learning · 10/14" now "N gündən sonra dəqiq".
  - BF1 v3 (Dec 25, Emin: "Brachioradialis not fitting … fix for everybody, my wife Şöşü … or any fat person"; Fatigue screen and Hərəkət kitabxanası too): every shape point now maps onto the person's limb/torso measured along its whole length (BodyFitMath.swift, cache bodyfit_v3_); arms on the torso cut off, missing joints filled from the outline; forearm shapes (front + back) re-traced inside the arm; same fitted path on every screen with the own picture, chip labels and warning dots follow. CODED, not compiled. Details + numbers: docs/MUSCLE-FIT-REVIEW-25DEC.md.
  - BF2 Gym Duo picture CODED: "Mənim şəklim" switch in Gym Duo sharing (off until he turns it on); one head-and-shoulders crop goes to crew_photos (new table: supabase/migrations/20261224000000_crew_photos.sql, appended to safe_setup.sql) — HIS STEP: run "4 Copy Database Setup", paste in Supabase SQL editor, Run. Photos no longer spill out of tiles (CrewFill), circles use the face crop, clap button white on dark.
  - BF3 loading screen CODED: PayaMark redrawn as the three-rings icon (arcs fill in, still with Reduce Motion), light and dark. Used on launch, sign-in and onboarding.
  - X1–X21 hidden cards CODED (ReturnedCards.swift): on screen — morning brief hero, recent achievements, rest-day card (Home); dynamic warm-up, volume alert (Məşq); correlation builder (İrəliləyiş); habits vs recovery, sleep stages (Sağlamlıq); supplement timing (Qida əlavələri). In a closed "Daha çox kart" fold-out — Home: momentum, ready to train, offline coach, quick water; Məşq: mood check, weekly plan, last session; İrəliləyiş: weekly review, consistency, weekly numbers; Sağlamlıq: strain, health story. Some old cards may still show English text.
  - Y1 A CODED: goal is one value (training block now syncs the app's profile; roadmap and Profil already shared it). Y2 A CODED: choosing a chronic condition turns pain/condition tracking on. Y3–Y5 A = current (2.5 kg step, lunges per side, push-up 64%), no change.
  - Share card 443 Floors climbed CODED (Apple Health flights climbed: new line in the Health permission list). Star sign NOT built: Paya keeps only the birth year, no birth date to read; needs a birth-date field (ask).
  - Older "open" notes from early rounds (paywall/StoreKit items, AI 429 message) stay parked: everyone gets Pro for now (his Dec 22 decision).
  - Not compiled.

## S — Sweep Dec 24: asks that never reached this file (Emin: "I gave you bugs, requests, features and more")
Sources checked: paya channel (Dec 16-23), FIXES-23DEC, BUILD-BRIEF audit, Dec 19/20 review reports, code. Order = build order; my suggested option where he hasn't picked.
- S1 Number source sheet also on nutrients, steps and the month story (Dec 20 leftover).
- S2 Meal templates and quick meals keep iron, calcium, magnesium, zinc, vitamin D, potassium, vitamin C, sodium (Dec 19 "Iron 0%").
- S3 AI card C (his Dec 19 pick): big number, 7-day line, 3 tips on the daily coach card.
- S4 Share card 8: body drawing; share card 10: real video (Dec 18 "partly built").
- S5 Workout coach review answers in the app language (English seen 23 Dec) + untranslated line.
- S6 Mənim yolum to the Mən B mock (FIXES-23DEC §6).
- S7 Həyat tərzi planı to its mock (FIXES-23DEC §6).
- S8 Trend gündəliyi to the Bu həftə → Trend jurnalı mock (FIXES-23DEC §6).
- S9 Günün sonu card and Daha çox menu to the H3 rows (FIXES-23DEC §6).
- S10 Pick Apple Health or Fitbit per number (BUILD-BRIEF 3.9 gap; F3 "nothing shows which source").
- S11 Apple Fitness strength with no sets: ask once "Hansı hərəkətləri etdin?" with the planned day filled in (FIXES-23DEC §7).
- S12 Optional birth date in Profil; star sign share card 440 shows only when it is filled in.

## Sensors — Apple Watch, AirPods, Fitbit (Dec 24, Emin: "Lets do all of them")
Research and mocks: project files paya-sensors/ (RESEARCH.md, mocks page claude.ai/artifact/9w5SvYBywcRWHaHGnai7Wh). Called Z1–Z9 in the project backlog. Built in order 1→9, my recommended option for each; Emin can switch any to the other option. Nothing removed: "Log Set", live cues, rep counting and every card stay. NOT compiled here.
1. Strength today — option A (Watch, after the set). SensorExtras.swift: first confident set at a weight vs your own last 3–6 days at that weight (rep cycle time). +6% or more: "+6% · Ağır gedə bilərsən" with "+2,5 kq" / "Eyni"; −10% or less: "Bu gün yüngül saxla" with "−5%". The button moves this exercise's next sets on the Watch only (phone plan unchanged). Needs 3 earlier days at that weight, so it is quiet at first.
2. Hidden progress — option A (row per exercise). HiddenProgressCard on İrəliləyiş → Strength, under the header: exercise, weight, weeks, speed line, "+9%". Needs 3 days at the same weight over 2+ weeks; weight is saved with each effort read from now on (SetEffortRecord.weightKg), so older sets don't count.
3. Never miss a set — option B (catch unlogged sets). A confident set (3–30 reps, slow enough not to be walking) that ended without "Log Set" before the next one started shows on the set screen: "Yazılmamış set · 60 kq × 8 · Əlavə et" or ×. Only for the same exercise, because the phone logs into its current exercise. Adding it starts the phone's rest timer like any logged set.
4. Lowering speed — option A (live wrist cue). Vertical wrist speed splits reps into up/down; lowering under 0.9 s twice → one tap + "Yavaş endir" per set (same "Live cues" switch). Rest screen shows "Endirmə 1,4 s". Pulldowns, pushdowns, pull-ups count the hand going up as lowering; rows give no cue.
5. AirPods counting — option A (count only). Exercise card "…" → "AirPods ilə say": big count from head motion, says each rep (Turkish voice, switch), ± buttons, "Set bitdi" puts the reps on the next open set. Needs AirPods Pro/Max/3+.
6. Shake meter — option A (live bar on Watch). Timed exercises get "Saniyəölçən": timer + shake bar vs your first seconds, tap when shaking stays high ("Forma pozulur"), "Tutuşun 80%-i sabit" at the end; Stop fills the seconds. High-rate accelerometer: 800 Hz on Series 8/Ultra and newer (CMBatchedSensorManager), 100 Hz on older watches. Rep counting stays 25 Hz (batched data comes ~1 s late).
7. Workout time split — option A (timeline). SessionDensityCard in session detail under the verdict: work / rest / idle bar + minutes + longest idle gap ("12 dəq boş · Bench sonrası"). Work time is estimated (~3 s a rep), marked "təxmini". Needs 4 sets with times.
8. Run form — option A (after the run). RunFormCard on a run's detail: stride, ground contact, bounce, power vs your last 60 days. New Health read permissions; iOS asks again once.
9. Fitbit / Pixel Watch — option A (guided sync). FitbitSyncGuideCard in Connect wearable: 3 steps in Google Health → Apple Health. Readiness already works without heart variability (uses resting pulse + sleep). Option B (direct Google Health connection) not built: needs Google's privacy review.

## Sensor map picks N1–N24 (Dec 24, Emin's 21 picks in his order; sensor map claude.ai/artifact/24rL6Biau25MNmzu9ZkUJm)
Not needed (Emin): N2 range trend, N15 video bar path, N17 smart treadmill/bike, N25 Polar strap HRV, N26 bike power/swim. All below coded, NOT compiled. Nothing removed.
1. N1 Log by itself — Watch Controls tile "Özü yazsın" (off by default). A confident set still unlogged 3 s after it ends is logged with the Watch's count; "Özü yazıldı" shows; the phone starts rest as usual. Log Set button stays.
2. N3 Max from speed — VelocityMaxCard under hidden progress: speed vs weight line (3+ weights, 45 days) down to your own slowest last-rep speed from near-failure sets. "~ kq · təxmini, adətən bir az yüksək".
3. N4 When to stop — rest screen: same weight later in the workout 25%+ slower than the first set → "−27% · Bu hərəkəti bitirə bilərsən" (tap hides).
4. N5 Rower / ski-erg strokes, 5. N6 jump rope, 13. N14 stair machine — new Watch page "Sayğac": pick machine, Start; counts from the wrist (stairs: Watch pedometer steps ÷ 16 = floors, since a stepper doesn't move you up), shows time, per-minute, pulse; saves a workout with the count to Apple Health.
6. N7 Pulse drift — run / walk / ride detail: speed-per-beat first half vs second half; under 5% "Sabit".
7. N8 Stand-up test — new Watch page: 1 min sitting, 1 min standing, pulse rise vs your usual (needs 3 days); 8+ higher → "yüngül saxla".
8. N9 walking pulse, 9. N10 night breathing disturbances, 19. N22 music volume, 20. N23 fat and lean mass — SensorTrendsCard on İrəliləyiş → Insights (rows show only when Apple Health has the data). New Health read permissions.
10. N11 Double tap — pinch twice presses Log Set (and Start on the new Watch pages). Series 9 / Ultra 2+, watchOS 11.
11. N12 Effort to Apple Fitness — when the app opens, each finished Paya workout of the last 3 days gets its effort (your reflection, else average set effort) attached to the Watch's workout in Apple Health. New Health write permission.
12. N13 Cardio plan to Apple Watch — Settings → Devices: 3 interval plans (treadmill, bike, rower) sent to the Watch Workout app (WorkoutKit preview).
14. N16 NFC stickers — exercise "…" → "NFC stiker yaz"; tapping the sticker with the iPhone opens a sheet with that exercise and its saved machine settings. Added the NFC entitlement + usage text: if Xcode signing complains, tick "Near Field Communication Tag Reading" in Signing & Capabilities.
15. N18 Phone on the thigh — "AirPods ilə say" sheet now has "AirPods | Telefon budda"; thigh angle counts squats/lunges.
16. N19 Body scan — Body page row "Çiyin-bud skanı": camera body tracking, shoulder and hip width (approx. cm) and their ratio, saved over time. No picture kept.
17. N20 AirPods pulse — Settings → Devices switch (off by default): with no Watch connected, a Paya workout also runs an iPhone workout session so AirPods Pro 3 / Powerbeats Pro 2 pulse shows in the live pill; that phone workout is discarded (no duplicate in Health).
18. N21 Head position — in the AirPods count sheet (switch on): head 25°+ down for 0.6 s → "Başını qaldır" (voice, at most every 10 s).
21. N24 Fitbit HRV — Settings → Devices → "Fitbit HRV": Google sign-in (PKCE) with your own Google Cloud iOS client ID; reads last night's RMSSD and shows it on its own (not mixed into readiness). Waits on Emin: Google Cloud project + Google Health API + iOS OAuth client + his account as test user; Google review only needed for other users. API path and scope URL could not be confirmed from Google's pages here.

## Do-everything round (Dec 24 night, Emin: "Do: Yarımçıq 5 / Yoxdur 7 / Sənin seçimin 26 / Sənin addımın 10 / Dayandırılıb 4")
All coded and pushed to the build branch, NOT compiled. Nothing removed.
- S1–S12 (section S above) — all CODED: number sources on nutrients/steps/month; minerals on quick logs, plate, saved meals (USDA per 100 g, ~90 foods); AI card C on the daily coach card; card 8 body figure + card 10 as a 5 s video; workout coach review in Azerbaijani; Mənim yolum, Həyat tərzi planı, Trend jurnalı, Günün sonu + Daha çox to their mocks; pick the device per number; ask once after a setless strength workout; optional birth date + star sign card 440.
- Earlier "not built" items: share card 443 floors climbed — CODED.
- Stopped items brought back (his message reverses them):
  1. Turkish and Russian — BACK: all 1,550 short texts (buttons, titles, labels) translated, about 3,050 lines added. Longer sentences (about 2,900) still show in English in TR/RU. Coach/notification texts are AZ/EN only.
  2. Paywall — BACK (everyoneIsPro = false). CSV export of your own data stays free. Testers keep Pro through "6 Give Pro to Testers".
  3. Second profile — BACK (Profiles list on Profil: add, switch, edit).
  4. MoveKit — free CC BY 4.0 data on the exercise page (muscles, level, push/pull, one side); no paid video pack.
- Sensor picks N1–N24 — done by the sensor session (section above).
- His steps — one page: docs/HIS-STEPS.md (build, database, Pro for testers, AI server, Mənim şəklim, Facebook App ID, App Store products, wife's build, push key, Fitbit HRV, screenshots).
- Dec 25 (Emin: "remove Turkish and Russian"): Turkish and Russian STOPPED again. Picker shows System / English / Azərbaycanca; tr and ru removed from the project languages and string catalogs. Restorable from commit a1b5089. Not compiled.

## GD — Gym Duo on Home (Dec 25, Emin's screenshot 07:40: "texts are mixed", "only my body, not head")
Screenshot is from an older build (before BF2, Dec 24 evening): photo spilling out of its tile and the torso-only circles are what BF2 fixed. Not compiled; check after the next build.
- GD1 Picture covers the card above, the lead line and the dot rows — fixed in BF2 (photo fits its tile); extra clip added so nothing can cover "Sən 2 gün öndəsən" or the dots. CODED.
- GD2 Avatars show the torso — every Gym Duo circle uses the face crop (BF2); the empty/waiting card's circle was still the full picture, now face crop too. CODED.
- GD3 "Workout · 22 dek", "Strength · 24 dek" in English — workout names on the tiles now in the app language (Məşq, Qüvvə, Qaçış…); day codes read as Məşq; names you typed stay. CODED.
- GD4 "Kecən həftə" — the app text is "Keçən həftə"; at that scroll spot the tab bar hid the bottom of "ç". No change.
- GD5 Duel bar 60/40 vs 100% / 67% — mocks A (keep the tug, add a middle line) / B (each person's own goal bar). Waiting on Emin's pick: claude.ai/artifact/2CUwMW3nCEdc6BeFBBpAu6
- Sweep: every Gym Duo text goes through translations (all have Azerbaijani); no other English found in Crew screens.
- GD5 Emin picked B (Dec 25): duel card shows two bars, each against that person's own weekly goal (100% full, 67% two-thirds); tug bar replaced. CODED, not compiled. Mock page fixed to fit one phone screen (B was below the visible area on his iPhone); future mocks: compact options, no fixed button covering them.

## BUGS — one list (Dec 25 on). Every screenshot Emin sends is added here with a status.
- B1 Xcode red errors (14 of 34 issues) — FIXED in code, not yet built: SwiftData imports (GymArrival, SensorPhoneCards2), acos (FormCheck), widget update from a model (Models), iPhone workout builder iOS 26 only (SensorPhoneCards3: AirPods pulse needs iOS 26), Google HRV name clash, Wave6 type-check + colour helper.
- B2 Yellow warnings (20) — partly fixed (fps, muscleAZ); the rest are harmless (Sendable captures, unused values).
- B3 Turkish/Russian leftovers in language code — FIXED (only az/en).
- GD1–GD5 Gym Duo screen — see section GD.
- B4 Slow builds since Dec 24 — FIXED in settings: Cmd+R back on Debug (Release recompiled the whole app every time), Debug unoptimised again (Dec 25 04:30: -O stalled at 240/263, most likely the 4,448-line exercise list in SupplementalExercises.swift; TestFlight builds stay optimised), slow-code warnings on (200 ms), build steps no longer say Shift+Cmd+K every time. Unverified until his next build.
- B5 Build stall (Emin's log Dec 25): Məşq tab body took 15 s to type-check — split into trainScrollContent + trainToolbar. CODED.
- B6 Muscle lines off the body (Home, Hərəkət kitabxanası, any picture) — every shape now as wide as the limb/torso measured from the person's own cut-out, and nothing is drawn outside the person. Generic, not tuned to one picture. CODED, check on Emin's and Şöşü's pictures.
- B7 Məşq yaşın: "4 ay" marker vs "3 ay" and "Başlanğıc"/"3 ay" overlap — milestones evenly spaced, face crop. CODED.
- B8 Supplements: weekday picker added (time was already there under "Nə vaxt"); reminders and today's list follow the days. CODED.
- B9 Library: search/filters/muscle tiles hide while scrolling down; scroll freeze cause (a new timer per card per redraw) fixed; 539 vs 697 = the gold seal shows recommended only. CODED.
- B10 Wording: Alovlanma günü → Kəskinləşmə günü, REM yuxusu → yuxu görmə mərhələsi, Yorğunluq zamanla → Yorğunluq necə dəyişir, Məşq tab sentences to "sən", missing English for Azerbaijani food names and 2 lines. CODED. Full copywriter pass over all texts: OPEN.
- B11 Logs: removed duplicate workouts can no longer come back from the cloud; config download already falls back on failure (TLS reset is the network); "system" language read correctly. CODED. "Publishing changes from background threads": source not found yet, OPEN.
- B12 Gym Duo: Şöşü shows a letter — her phone needs the new build, "Mənim şəklim" on, and the database step. HIS STEP.
  Dec 25 QA root cause (docs/QA-25DEC.md): the picture sent was 900 x 1200 on 3x iPhones (base64 over the 110,000 limit), so the database refused every upload silently. FIXED in code (300 x 400, quality steps down, stable hash, "Yalnız sən görürsən" chip opens the switch, partner photos refresh every 2 min). SQL: supabase/fix_crew_photos_25dec.sql. Both phones: new build + "Mənim şəklim" on.
- B13 AI: every coach card already uses Apple Intelligence on the phone; only recipe/menu link import uses the server. Apple's model doesn't write Azerbaijani, so in Azerbaijani the built-in notes show. NO CHANGE.
  Dec 25 QA (docs/QA-25DEC.md): FIXED 5 gaps — AIService sent "reasoning" tasks to Claude first (now phone first, Claude only with own key); roadmap on-device always failed (plain text vs JSON); on-device cards still asked "Share with Google Gemini?"; Azerbaijani now skips the model and says so plainly; real on-device reason shown instead of "AI is not available".
- B16 Məşq yaşın 4 ay: only Paya-logged weeks counted (Apple Health import is 14 days). Dec 25: now max(Paya ∪ Apple Health strength weeks for 3 years, onboarding answer 1–3 yr = 12 mo / 3+ = 36 mo, "Məşqə başladığım tarix" set by tapping the card). CODED.
- B14 Məşq → Proqram screen: mock A/B, waiting on pick: claude.ai/artifact/B8A4FrQWPXGLv8dFao9Dqm
- B15 Exercises without a picture: 255 of the 297 extra moves have none (42 drawings). Needs Emin's pick of a source. OPEN.
  Dec 25 (docs/EXERCISE-VISUALS-25DEC.md): exact count 195 of 1,136 library moves have nothing (no photo, drawing or 3D); 247 show a blank grey box today (a "Paya_" drawing name with no drawing). CODED, not compiled: blank box fixed (muscle icon shows), 109 more moves get 3D (hand-checked list), 5 more get free-exercise-db photos, list cards can show a still 3D picture (rendered once, cached). Left: 86. Options mock: paya-pages/pictures (A 3D, B line drawing, C muscle card, D paid photos). Waiting on Emin's pick + the 2 list-card code swaps in ExerciseLibraryView.swift (written in the doc).
- B17 Hazırlıq showed 80 then 40 on app open (Emin, Dec 25). Cause: the hero ring started on a built-in default (75 "Ready") until data loaded, then the flare check capped it at 40; and the load ring below printed the raw engine number as "Hazırlıq 80" next to it. Fix: one builder sets every input at once; today's last finished value is stored and shown on open; with none yet the ring shows "…"; the load ring uses the same number. Background: iOS refresh (about hourly) + Apple Health wake-ups for HRV, resting heart rate and sleep compute today's Hazırlıq before the app opens (ReadinessPrecompute.swift, Info.plist: "fetch" + task id). CODED, not compiled.
- B11 update (Dec 25): "Publishing changes from background threads" source found: the settings-change listener on the workout screen ran on a background thread; fixed with receive(on: main) in TrainViewModel+LockScreen.swift. Config download now retries at most once an hour after a failure. CODED. Build-log review: docs/ISSUES-FILE-REVIEW-25DEC.md.
- B14 update (Dec 25): Emin picked A on the task card (09:43, after "B" in the chat at 09:09; newest pick used). Built: orange main button "Bu həftənin planını yoxla" on top, "N təklif · növbəti 2 həftə" with short titles (Yüngül həftə / Bel: +2 set / Əvəz et: …), Program card rows "Seç · gətir · yoxla" and "Günlər · hərəkətlər · keçmiş məşq" (each opens a small menu with the same tools), Yol xəritən, AI nə görür. Prep, roadmap tiles, gap card, tidy banner, Mənim yolum, library all kept below. CODED, not compiled.
- B15 update: the 2 list-card swaps are now applied in ExerciseLibraryView.swift. Picture options page: claude.ai/artifact/6T1nqvH6qTGnKhPrZmdHEb. Waiting on Emin's pick for the 86 left.
- B10 update: Azerbaijani copy pass applied: 857 texts changed (776 from the copywriter's review + 81 "siz" → "sən"), 5 exercise names added (Step-Up, Machine Incline Press, Chest-Supported Row, Glute Bridge, Rope Pushdown), Məşq suggestion titles shortened. The review was cut off by a usage limit partway, so not every one of the ~9,300 texts was read by a person. PARTLY DONE.
- B6 update: muscle shapes now fitted point by point (13 points per limb and torso, separate chest and waist width, arms touching the torso, missing joints filled in, forearms redrawn inside the arm); one shared path for every screen with the own picture. Simulation: shapes outside the body Şöşü 13.6% → 1.5%, Emin 2.4% → 2.1%. docs/MUSCLE-FIT-REVIEW-25DEC.md. CODED, not compiled.

## NEW — Dec 25 09:59 (Emin: "Add to backlog")
- N1 Apple Intelligence for every AI feature. Done in code: all coach/review/brief cards phone-first (B13); "Qidanı təsvir et" no longer asks for a Gemini key: without a key the text goes to the on-device Quick Add (food catalogue + Apple Intelligence). Still needs internet: recipe/menu link import (reads a web page). Food photo: Apple's on-device model can't read pictures; without a key the photo screen still asks for a key. OPEN for the photo only.
- N2 Apple Watch icon: the watch already had the three-rings icon in the repo (since T4); now a watch version with bigger rings so they read in the round watch frame. Old watch icon on his wrist = watch app not reinstalled from the new build. CODED.
- N3 Supplements: "My Supplements" had a free-text "Timing" box that the schedule never read. Now a button there opens the schedule card: when (morning … after workout, set times), weekdays, and new "İstirahət günü də" switch for workout doses (off = creatine after gym only: no card and no reminder on rest days). Reminders follow weekdays and the switch. CODED, not compiled.
- N4 Hazırlıq 80 → 40 — see B17. CODED.
- N3 update (Dec 25 13:05, Emin: "tarix saat reminder yoxdu, düz işləmir"): schedule card now saves when swiped down (it used to throw changes away unless Save was tapped), asks notification permission on the first save (nothing asked before, so reminders could silently never fire), shows a line when Paya's notifications are off; creatine / whey / protein with no schedule default to "after workout" instead of mornings. After-workout reminder fires 5 min after a workout ends (existed). CODED, not compiled.
- N5 App Store screenshots (Emin, Dec 25): 2 styles to pick: claude.ai/artifact/9VZTLYhHvSDhvHiBzZUKeT (A orange + phone frame, B dark full screen; language AZ or AZ+EN). Final sizes after the pick: iPhone 6.9" 1320 × 2868, Apple Watch 422 × 514. WAITING ON PICK.
- N5 update: Emin picked A, AZ + EN. Image maker done (tools/appstore, double-click "7 Make App Store Images"). AZ draft made from his Dec 25 screenshots (old build: shows Alovlanma, siz, AI yol xəritəsi). Final set: fresh screenshots from the new build in both languages, then double-click. Watch: needs a watch screenshot. DRAFT.
- B15 update (Dec 25 13:45): Emin picked B (line drawings). 86 drawings added in the same style as the 42 (Assets Paya_*.imageset, now 128). The app finds them by name, so list cards, rows and the exercise page show them with no code change. Not yet checked by a trainer; complex moves (Front Lever, Jacob's Ladder, Husafell Carry) read less clearly. CODED.
- B10 update (Dec 25 14:30): copy pass finished. About 8,800 of 9,289 texts read (406 not used anywhere in the app were skipped); 1,999 changed in total (776 + 81 + 1,142). Fixed: "sən" everywhere, HRV no longer called "ürək bərpası", Turkish words, wrong food names (Kəsmik, Araxis…), argument order, typos. A few new food words are the copywriter's judgement (Krıjovnik, Kolrabi, Medbol). DONE in code.
- N1 update (Emin 14:11: "Geminiyi unut hələki. Bahadı"): Gemini switched off everywhere (GeminiSwitch.enabled = false, code kept). Food photo now works on the phone: Apple Vision names the foods it sees, you tick what's right, Quick Add counts calories (food catalogue + Apple Intelligence). Not recognised → type it. Gemini key row hidden in Settings. CODED.
- B18 Əlaqələr (Emin 14:12, screenshot): "Bu həftə nə sınamalı" repeated one sentence; obvious pairs (sleep vs REM), meaningless pairs (noise vs pressure, REM vs supplements) on 12 days; "r=0.88"; lowercase titles. Fixed: only "something you do → how your body responds" pairs, no pair where one is part of the other, at least 21 days and a strict chance check across all ~600 pairs; tips are concrete and never repeat; "r=" replaced by "güclü / aydın əlaqə"; titles start with a capital. Same rule feeds Home's daily "why" card and the doctor report. Food-timing card: "r=" removed too. CODED.
- B19 AI bağlantısını yoxla (Emin 14:12): "Qoşulub" next to net=0, spinner spinning. Cause: a second run started while the old list stayed on screen. Fixed: one run at a time, list clears while checking ("Yoxlanır…"), details frozen at the end; developer details only in Xcode builds; Apple Intelligence on this iPhone is the first check; the 60/month line now says it is server messages for recipe/menu links only. CODED.
- Dec 25 14:25 final checks: all 65 Swift files changed today balanced, duplicate-key check OK, 3 text files load with no duplicate keys, every Azerbaijani text keeps the same number and kind of values as English (17 flagged were "40%-" style text, not real values). Last jargon removed: ACWR on 2 load-spike cards. Remaining texts not read by a person: 406 that the app never uses.
- B12 update (Dec 25 15:15, Emin: "Şöşü downloaded last version but picture is not visible"; SQL was run; she uploaded before the fix). Her old upload never reached the server (too big), so nothing is stored there. The new build re-sends her saved photo by itself, small enough, the first time Home opens (no need to pick it again), and once a day after that. New: the Gym Duo tile says why there is no photo ("Şöşü hələ şəkil paylaşmayıb" / "Şəkil yüklənmədi") and the sharing sheet shows "Göndərildi · 14:20" or the reason. Needs the new build on BOTH phones; TestFlight has not been sent today. CODED.
- N6 TestFlight (Dec 25 15:25): Şöşü is an external tester, so she still has the old build. "2 Send to TestFlight" now stops if the Mac is behind the build branch, and after the upload waits for processing, sets the Azerbaijani "what to test" note (tools/testflight/whats-new.txt), adds the build to every external group and asks Apple for beta review (tools/testflight/distribute.swift, uses the same API key). Not run here. Faster route: make her an internal tester (App Store Connect user), no review wait.
- B12 DONE (Dec 25 15:45, Emin: "Now worked"): Şöşü's photo shows on his phone. CONFIRMED BY EMIN.
- Round 48 (25 Dec, from TestFlight use at the gym): Music bar no longer talks to the Music player on the main thread (it froze the app and the Məşq tab); lock-screen rest card fits 160 pt (one-line title, smaller ring/buttons/chip); "Hərəkət seç" now has muscle tiles + big photo cards (same switch as the library). Smoothness: needs an Instruments trace on the phone, nothing found by reading code beyond the Music freeze.
- Round 48b (25 Dec) expert audit of freezes/crashes — fixed: duplicate-id crashes in Dictionary builds (7 places), set-index crashes in TrainViewModel (5 functions), duplicate refresh after a meal, Live Activity updates now in order. NOT yet fixed (listed by the audit, need a build + phone check): Home body figure recomputes muscle history per frame (cache it), Progress tab loads whole history on every open, five tabs all reload on each data change, launch-time repairs on main thread, throwaway TrainViewModel on foreground, tabs as lazy stacks, unbounded fetches (Nutrition/Health), library filter on main, deleted-session reads.
- Round 48c (25 Dec) audit items done: Home body figure maths cached (once per data change, not per frame); Progress tab reloads only when data changed or after 20 s and counts only the last 13 weeks; hidden tabs (Qida, İrəliləyiş, Məşq) skip data-change reloads; launch repairs/dedup/watch pushes moved to 0.7 s after first screen; TrainViewModel deinit removes its observer; Qida 'yesterday' and Sağlamlıq/Məşq health-log fetches bounded by date. Still open: tabs as lazy stacks, Home/Health/Nutrition appear-throttle, library filter off main, deleted-session reads, always-on blurred orbs.
- Round 48d (25 Dec): Health/Nutrition tab-appear throttled (20 s), rest timer loop stops when finished, session delete after sheet closes, readiness precompute skips during workout, breathing orbs rasterised once. Still open: lazy stacks, library counts in one pass, DeepTile off-main check, Live Activity back-off.
- Round 48e (25 Dec): library muscle counts in one pass, Live Activity request back-off (30 s), progress tile summaries staggered, Home/Progress/Nutrition scroll roots lazy. Left on plain stacks on purpose: Məşq and Sağlamlıq (they scroll to a spot by code; needs a phone check first).
- Round 49 (25 Dec): 'Both are right' button on the double-meal card now works (state kept in @State). Owner's 25 Dec gym session (8 exercises, 26 sets) added by a one-time local import (fixed ids) + matching cloud SQL in release_prep/add_todays_session.sql. Guesses: 'Hummer' = Hammer Curls, 'Lat pull normal' = Lat Pulldown.
- Round 49b: Log Past Workout picker now searches the whole exercise library (1,000+) plus the program pool; before it only showed the program pool.
- Round 49c (25 Dec): share-workout swipe crash (very likely memory: every pager page and every grid cell drew a 1080x1920 picture, up to 21 x 8 MB). Now only current page +-1 are drawn and kept; grid cells no longer render.
- Round 50 (25 Dec): CRASH CAUSE FOUND from owner's log: a translation had %lld in the wrong place for the share poster text (String(format:) mismatch). Fixed 5 translations; Tr.f now checks placeholders against arguments and falls back to English instead of crashing. New scripts/preflight.py + CLAUDE.md rule 5. Also fixed duplicate-key dictionary traps (5 places), ChronoNutrition force unwraps.
- Round 51 (25 Dec): HealthMonitor (crash/freeze black box): breadcrumbs, unclean-exit report at next launch (console + Diagnostics log), main-thread freeze watch (2 s), MetricKit crash/hang reports. Purpose: stop guessing, get the exact place.
- Round 52 (25 Dec): Home water total cached (no DB read per redraw); Train day-chip 'last done' cached; supplements: start date, 'N times a week' line in the schedule card, Add-supplement row says 'Choose days and time' until set (days + times already existed in the card). Preflight OK.
- Round 53 (25 Dec): three expert agents reviewed Home/Health, Train/live workout, Nutrition/Progress/share/app-level. Fixed: set tap merges watch + lock-screen pushes into one; Home memoises adaptive inputs and record line (no JSON decode/2-month fetch per redraw); big glow blurs become gradients; progress photos downsampled + cached; crew picture fetches one row; share photo decoded off main; sync and launch repairs yield between steps. NOT done (needs a compiler or a bigger refactor): split TrainViewModel (one big @Observable), cache orderedExercises, SyncManager on a background ModelContext, exercise PR lookup off main, BodyMetricsView photo decode, Health tab cards and HomeBodyHero were only partly reviewed.
- Round 54 (25 Dec): Hazırlıq 70→40 jump. Cause: Health/Stress/Home each nudged single inputs (flare, readiness, stress) from partial data after Home had built the verdict. Fix: publishToday ignores side writers once today has a verdict; only a full rebuild (applyFreshToday) changes it; Home rebuilds at most every 5 min (or right after a check-in); Health tab heavy load waits 0.4 s after opening and runs at most every 90 s (data changes still reload it). Still open: Health heavy chain (flare assess, narrative) runs on the main actor; needs a background context.
- Round 55 (26 Dec): Backlog NC, notifications that fit what you're doing (Emin's 30 picks, claude.ai/artifact/MC4fkvY7Gw2CWGMtgkP2WY). New NotificationContext.swift (shared check: asleep / in a workout / driving, from the phone motion chip, Watch stand hour, Apple Health workouts and the learned sleep window; held queue: 1 most important later; max 6 a day, medicine not counted) and NotificationEvents.swift (wake, workout end, long walk end, hourly re-check). All 27 notifications wired to their picks, nothing removed (morning 3→1 and week 3→1 keep every part inside). NOT COMPILED. Details + test list: docs/NOTIFICATIONS-CONTEXT.md.
- Round 56 (26 Dec): Backlog GG, Gym Duo group challenges (Emin's 12 picks 1A 2B 3A 4B 5B 6B 7A 8A 9A 10A 11A 12B, mocks claude.ai/artifact/RqHL3XgbAbHvzecigyneEL, built in his 4-step order). New ChallengeModels/ChallengeService/ChallengeViews/ChallengeGame.swift. Home: carousel (Gym Duo card stays first and unchanged, then one card per challenge, then "+ Yeni yarış"). 13 sports as tiles (Zal, Gəzinti, Qaçış, Üzgüçülük, Velosiped, Yürüş, Yoqa, Komanda idmanı, Rəqs, HIIT/kardio, Hər hərəkət, Yuxu, Su); finish line, team vs team, relay chain; raw numbers (hand-typed Health workouts don't count); 2–20 people; several challenges at once; podium; you vs friend; friend's muscle map only when shared; "Nə paylaşıram" switches per challenge; 12 badges; "X səni ötdü" alert (max 1 a day, through the NC gate, Clap/Start buttons). Same invite link page as Gym Duo (the app tells crew and challenge invites apart). Database: supabase/migrations/20261226000000_challenges.sql, also at the end of safe_setup.sql (his step: "4 Copy Database Setup"). Apple Health asks once more (exercise minutes). Nothing removed. NOT COMPILED.
- Dec 26 (Emin's 8 issues from the new build, 20:29 Baku):
  1. "Dəvət internet olsa da yalandan yoxdur deyir" — every Gym Duo / challenge / invite error said "check the internet" for any failure. Now the screen says the real cause (no internet / sign in / database step not done / server refused / server down, with a code). Most likely cause on his phone: the challenge tables from today aren't in Supabase yet → run "1 Update Paya", then "4 Copy Database Setup" → Run. CODED.
  2. "Bu məşq bloku boş səhifədir" — the card's root was an empty Group, and onAppear never fires on an empty Group, so it never loaded. Fixed (VStack root + empty-state line). The same bug hid 52 other cards (they never loaded, so never showed): each now loads once (after the screen opens, to keep taps smooth) and then shows or hides as designed. Nothing removed. CODED.
  3. "AI ingiliscə olsun amma olsun da" — in Azerbaijani, Apple Intelligence now answers in English instead of staying silent (switches to Azerbaijani by itself the day Apple supports it). The doubled "…göstərilir. …göstərilir." line fixed. CODED.
  4. "App donmasın deyə plan tətbiq elə, donur" — the 52 cards load after the screen opens (not during the tap), Home's adaptive profile and the 90-day behaviour log are decoded once per change (were decoded ~14×/redraw), "Tətbiq et" lets the tap finish before rebuilding the day. Freeze log: Ayarlar › Diagnostics › Share shows "MAIN THREAD STUCK … after step …" for the next freezes. CODED, unverified.
  5. "sözləri düzəlt - çömbəlmə nədi" — "çömbəlmə" → "squat" everywhere (15 texts), hinge → "deadlift", "Full body A/B/C" → "Bütün bədən A/B/C", day focus "Squat günü / Deadlift günü / Tək ayaq + arxa əzələlər", "Kəskinləşmə günü" pill → "Ağrılı gün", "dartılma" → "dartınma". CODED.
  6. "Burda ui da issue var, həm text həm də training günləri" — Home rest day: the plan sentence is now a quiet caption (it was a link that opened a workout list, contradicting itself); the link says "Yenə də məşq et"; the list has a title "Hansı məşq?", names in Azerbaijani, and the picked day now really opens in Məşq (it only switched tabs before). CODED.
  7. "səhər xülasəsi tapa bilmirəm aktiv edim" — the switch was hidden until "Gündəlik sağlamlıq məsləhətçisi" was on. Now: one-tap "Səhər xülasəsini aç" on the card itself, and the switch always shows in Ayarlar › Gündəlik sağlamlıq məsləhətçisi. Turning it on also turns on the consultant's built-in notes (stay on the phone; AI stays a separate choice). CODED.
  8. "boşqabda sırf şəkilləri və eyni şəkillər izah etmir" — plate tiles now show the food name, amount and kcal (3 per row), the plate lists what's on it in words, and duplicate foods are merged. CODED.
- Dec 27 (Emin, build 579 test: walk challenge invite → Şöşü's phone shows "A friend invited you to a 30-day race" and "This invite didn't work"): that is the Gym Duo duel sheet, not the challenge sheet, so the link was taken for a duel invite. Two causes: (a) if her phone still has the build before 579 (external testers wait for Apple's beta review), that build has no challenges at all; (b) in 579, one failed "is this a challenge?" check sent it to the duel sheet. Fixed: the check retries before deciding, and the duel sheet now joins the challenge itself if the code turns out to be a challenge code; both join sheets show the real cause on failure. The challenge join sheet can't show the sport before joining without a web page or database change (both need Emin's OK). CODED, not compiled.
- Dec 27 (Emin's 9 issues from build 579, 12:48 Baku):
  1. "Lock screen ui fitting and ui issues" — while resting the effort line was its own row and "Ağır idi" spilled off the card. It is now a small pill in the +15 / Keç row (tap = correct it), set pill shows "3/4". CODED.
  2. "Gym duo data disappears, my wifi and me data disappeared" — the phone sent all 35 days to the duel each time, including "not trained" for every day it found nothing; one empty read (no saved profile id, store still opening) wiped the trained days for the whole crew. Now only trained days are sent (never turned back to "not trained"), and with no profile id it reads all workouts. Next app open re-sends the trained days from each phone, which should bring the data back. The SQL run on Dec 26 deletes nothing (checked). CODED, unverified (no screenshot of the empty card; Paya's database isn't reachable from here).
  3. "When I click on şəkil kimi paylaş it gets dark mode" — that sheet forced dark mode on the whole screen. Removed; the poster image stays dark by itself. (5 other share sheets do the same; left as they are until he says.) CODED.
  4. "weight add screen needs to be improved" — mock A/B on the Dec 27 picks page. MOCK.
  5. "Qidalanma seriyası screen is chaotic" — mock A/B on the same page. MOCK.
  6. "davranış bərpa screen too bad for UI" — mock A/B on the same page (proposed name "Vərdişlər və bərpa"). MOCK.
  7. "I cancelled session but in lock screen it shows it" — ending the workout now ends every Paya workout card on the lock screen (one left from before a restart stayed), drops queued updates, and on app open a leftover card with no workout running is ended. CODED.
  8. "notification of the supplement that I took… collagen is for night" — ticking a supplement in the checklist now rebuilds reminders (today's reminder is dropped); evening/night doses inside the sleep window come 30 min before usual bedtime the same evening instead of next morning; the "not marked yet" follow-up and important-dose repeats are dropped if they would fall in sleep (they used to move to the next morning). CODED.
  9. "qarın geri qalır button 10-15 saniyə latency ilə işləyir" — the body picture redrew 8×/second while any muscle was recovering (almost always), keeping the main thread busy. Now it breathes 6 s after Home opens or the view changes, then stays still, and pauses while a sheet is open. Likely also behind the general Home freezes. CODED, unverified.
  Also: Əl ilə əlavə et no longer prefills "Meal"; the duplicate name field is now 4 meal chips (Səhər yeməyi / Nahar / Şam yeməyi / Qəlyanaltı, picked by the clock). CODED.
- Dec 27 open-items pass (Emin: "Do all tasks in backlog"). Read the whole file; status of everything still open:
  - Share sheets that turned the app dark (rest of Dec 27 #3): workout share (2 sheets), activity share, share-cards gallery now keep their dark poster look only inside the sheet; they no longer flip the app. Celebration screen after a workout stays dark on purpose. CODED.
  - Freezes, "Health heavy chain runs on the main thread" (open since Round 54): the flare check, wellness and narrative steps now give the screen a frame between steps; a full move to a background database context is still open (needs a compiler to do safely). "Tətbiq et" waits one frame. CODED, partial.
  - Dec 27 #4 Çəki, #5 Qidalanma seriyası, #6 Davranış ↔ Bərpa: mocks, WAITING ON EMIN'S PICKS (claude.ai/artifact/KzN31g8tHe7xgSfqCKzdWt).
  - X1–X21 hidden cards, Y1–Y5 decisions, GG group challenges, NC notifications, share cards 6/17/29/31/40/43, widget refresh: already CODED (sections above).
  - HIS STEPS (only he can): build + TestFlight; deploy the coach server function ("3 Setup AI Server"); Facebook App ID; Xcode HealthKit Background Delivery tick; Apple push key (optional); fresh AZ/EN screenshots for the App Store set.
  - Needs a phone / real test (can't be done here): watch rep counter accuracy, breathing during a set, Charts in PDF, Live Activity look, everything marked "not compiled".
  - Older rounds' "not done" lines (Rounds 1–45) were superseded by later rounds; nothing found there that is both still missing and doable without his pick or a device.
- Dec 27 Emin's picks for the 3 redesigns (all A, 13:02 Baku):
  4. Çəki qeyd et A — big number with −/+ (0.1 kg), prefilled with the last weight, "Son dəfə 83,6 · 3 gün əvvəl", small 30-day trend line, Saxla. A comma ("83,2") now saves too (it was silently refused before). Same sheet everywhere it opens. CODED.
  5. Qidalanma seriyası A — two numbers in words ("3 gün zülal", "1 gün kalori"), two labelled rows (Zülal / Kalori) for the last 7 days with clear day names (B.e, Ç.a, Ç, C.a, C, Ş, B), one short line with the 14-day protein rate (kept, not removed). Removed only the P/C letters, the legend row and the long sentence. Fixed: the streak was counted from 14 days ago forward, so it often showed 0; now from today backward. CODED.
  6. Davranış ↔ Bərpa A — renamed "Vərdişlər və bərpa"; empty state is a ring filling toward 14 logged days and one button "Bu günü qeyd et" (opens the habit tags). Patterns list unchanged once there is enough data. Fixed: today's tags were never read back into the picker. CODED.

## Dec 27 full sweep (Emin: "Do everything in backlog", "Do all of them")
Every OPEN / Still open / NOT done / NOT BUILT line in this file (about 130) was checked against the code. Nothing removed. Not compiled.

CODED today:
- Watch smart alarm now obeys the phone's "use watch" switch (watch stays out when it is off).
- MacroFactor .xlsx import: Excel files are read (first sheet) and go through the same CSV import.
- Food: portion words in Azerbaijani (dilim, stəkan, ədəd... 115 words, no plural after a number); tap the amount on the portion sheet to type any number; packaged foods save sugar and sodium; name on the portion sheet in the app language.
- Food: each row in "Paya understood" has − / + and a bin at the lowest amount; the "Added" message shows "+N q zülal".
- Whey or a protein shake logged as food ticks today's whey supplement without adding its protein twice (old bug 39).
- Health: pull down to refresh (Health data + health feedback card); today's follow-up AI answers are kept for the day.
- My journey: new milestone "First time you lifted X kg" (20, 40, 60... kg). "%lld records" Azerbaijani fixed (was "qeyd", now "rekord").
- Exercise page (Hərəkət A leftovers): favourite star (starred moves come first in the library), own note, "Durğunlaşıb" opens "Niyə dayanıb" (6 reasons, one thing to try each), Məlumat block, sticky "Bu hərəkətlə başla" / "Bu hərəkətə keç".
- Live workout rest card: Z1–Z5 heart-rate zone bar (only with a watch or strap).
- Share gallery (S1 leftovers): group chips with counts (Hamısı, Məşq, Sağlamlıq, Qida, Həftə), WhatsApp and Saxla buttons (Photos permission line added to Info.plist).
- Training block week: counted the same way everywhere, starts at Week 1 (was "3/8 vs 4/8"); deload week count no longer breaks in the last days of December; block text in Azerbaijani.
- Sleep: Home and Health use one answer for last night (Paya's night first, Apple Health total only if none).
- Decimal comma: 104 one-decimal numbers on screen now show "82,5" in Azerbaijani (input boxes keep the dot).
- Ask Paya: "couldn't answer" line in Azerbaijani.

CLOSED (already in code, checked today): widget refresh after water/food; monthly recap notification; Siri phrases (Siri has no Azerbaijani); AI "limit reached" vs offline; server knows Pro (code); Ask Paya quota (runs on the phone, free); food names translated; roadmap Apply + Undo; 1RM-jump weight check; Rest screen pick B; real GIFs replaced by your pick B drawings; RingDetailSheet on all rings; swipe to log; set type row; effort chips; workout tools menu; heart-rate rest readiness; Təkrarla in history; Öz bədənin (Bədən şəklim); "2 səbəb" count matches; vitals "Dünən"; Ürək/Tənəffüs/Oksigen numbers; D3 dose note; Həftən protein; profile filter in exercise history; coach name match; old picks W3, B14, B15, GD5, N5, Y1–Y5; perf items (lazy stacks, library counts, Live Activity back-off); 28 popular foods checked against USDA reference values (all within rounding; not the live site).

NEEDS EMIN:
- Picks (one page): claude.ai/artifact/MiaePSxeB25RBMWrD8tydu — 1 two protein cards on Home, 2 three add-food buttons, 3 long "Niyə bunu görürəm?", 4 "Harada olduğun" row, 5 Bento look for Profil/Cihazlar/Ayarlar, 6 Pro lock blur vs sample, 7 flare card + AI card.
- Phone checks: widgets, watch rep counter, PDF charts, AirPods counting, Apple Intelligence in Azerbaijani, which of the 18 old-look screens still look old (send screenshots).
- His steps: Sign in with Apple keys + deploy apple-link/delete-account; USDA key + food-search deploy (then the USDA field in Settings can go); App Store Connect (StoreKit test, win-back offers, one real test purchase); Facebook App ID; HealthKit Background Delivery tick; Apple push key for server dose reminders; database security check (RLS) "go".
- Still partial: Health heavy chain on a background database context (needs a compiler to do safely).

- Dec 27 expert pass (Emin: "I think these are not work of experts"): the 7-choice page was rebuilt as 4 real choices with screen mocks and a recommendation each (same link). Three of the 7 were stale (already solved by his later picks): two protein cards on Home (now one ring since H3), three add-food buttons (replaced by his E2 pick), flare card + AI card (both come from the same Today call). Fixes from the review, CODED: exercise page Məlumat no longer repeats the muscle line and set range (now equipment, level, how-to steps from the library; hidden without a library entry); share destinations as round icons in a scrolling row (six square buttons squeezed their labels); food rows show amount and kcal on one line so the name has room next to − / +; "Niyə bunu görürəm?" 12 → 13 pt. Picks waiting: 1 Niyə line (rec B), 2 Harada olduğun (rec B), 3 inner pages (rec A), 4 Pro lock (rec B).
- Dec 27 Emin's 4 picks (14:10 Baku): 1 Niyə bunu görürəm? B — a "Niyə?" chip under the card opens the same reason on tap (was a 2-line paragraph), CODED. 2 Harada olduğun B — new Sağlamlıq row opens "Yaşıdlarınla müqayisə" with Fitnes yaşı, Bioloji yaş and VO₂ maks (existing cards), CODED. 3 Profil · Cihazlar · Ayarlar A — Profil gets one number on top (weight → goal), lists stay; Cihazlar and Ayarlar already lists, CODED. 4 Pro kilidi A — blur stays as it is, nothing to change, DONE. Also "Paya öyrənir" pill 12 → 13 pt.
- Dec 27 Gym Duo slow to show the real numbers (Emin, 17:22 Baku). Causes found in code: (1) 8 server reads ran one after another, and my own upload of 35 days ran before any of them; (2) nothing was saved on the phone, so until all of that finished the card showed "30 days, who trains more · Invite a friend" as if there were no duo; (3) the card loaded pictures before the numbers; (4) a plain read had no retry when the sign-in token had expired (about hourly), so the first open after a while failed until something else refreshed it; (5) every card on Home started its own refresh. Fixes CODED: the last good copy is saved on the phone and shows at once; a quiet "Gym Duo yüklənir…" card instead of the invite card on the very first open; reads run side by side; my upload and the old history run after the numbers are on screen; small spinner while updating; cards share one refresh (20 s); reads retry once after refreshing the token, and only one token refresh runs at a time (two at once could sign you out). Group challenges: reads side by side with the upload. Not compiled, not measured on a phone.

## Dec 27 evening — Emin's 6 points (5 screenshots)
1. "Ui very bad" (Məşq ••• menu, big pill popover) — DONE in code: native small menus for Proqram rows and "Train anyway". Not compiled.
2. "eng issue, it should be aze" — DONE in code: Zal yol xəritəsi uses Azerbaijani text when Apple's model can't write az; Hərəkətlilik yoxlaması fully translated. Not compiled.
3. "əlavə et basanda training tab a aparır... exercise lib açıb həmin əzələ filterli list" — DONE in code: muscle sheet opens that muscle's exercise list, pick a day, tap to add; Məşq refreshes. Empty "— · —" now says "Son vaxtlar işlənməyib, tam dincdir". Not compiled.
4. "sessiya başlayanda vaxtı görmürəm" — DONE in code: workout time is the big centre line of the top bar. Not compiled.
5. "səhər yoxlaması bad ui" — layout + translation fixed in code; redesign A (cleaned, all on one screen) vs B (one test per screen) waiting on Emin's pick.
6. "boşqabda search yoxdu, limitli yemək sayı var" — DONE in code: search over all ~600 foods, 18 tiles instead of 12. Not compiled.
Open: roadmap labels ("1–4", "2/8 əsas hərəkət artır", "0 rekord") could be clearer — proposal later.

## Dec 30 — Emin (Dec 29 message)
- "fix the issue of inability to add exercise from library while doing session" — DONE in code, not compiled. Causes fixed: (1) "Add exercise" in the exercise list opened the library while that list was still closing, which iOS drops silently; now it opens after the list closes. (2) A move already in the day but hidden (past the session limit or removed) was "added" with nothing showing; now it always shows. (3) "Add exercise" is also in the top ••• menu during a workout.
- "I cannot log my exercise information yesterday... add in the database" — Workouts live on the phone (SwiftData), not on the server. Added "Mətndən doldur" in Məşq → Tarixçə → Keçmiş məşqi qeyd et: paste his text, it fills the 7 exercises with sets, drop and AMRAP marks, matched to his own exercise names. He picks Dec 28 and saves.
- "Continue where you left": Yol xəritəsi labels in plain words ("1–4 həftə", "əsas hərəkətdə çəki artıb", "Təxmini maks ≈ 35 kq · 4 həftədir eynidir"), 13pt. Mobility check look still waits on his A/B pick.
- Dec 30: Hərəkətlilik yoxlaması look — Emin picked B. DONE in code, not compiled: one test per screen (big icon, name, one line), 3 big answers (Gərgin / Normal / Əla), Geri on screens 2–3, saves itself after the third. Same tests and scores.

## Dec 30 — Emin's new feedback (main chat, 12:23–12:27)
1. "my wife is using Amazfit, and their heart rate is not indicating" — DONE in code, not compiled. Zepp writes plain heart-rate readings to Apple Health, not Apple's daily resting HR, so Rest HR stayed empty: now estimated from the last 24 h (marked "təxmini"). The source chip shows "Zepp · son ölçmə HH:mm" instead of "No watch". Live HR in a workout: Amazfit can share HR over Bluetooth (Zepp: "Heart rate sharing"); the Nəbz ölçən scan now also lists a watch that Zepp keeps connected. Her steps: Zepp → Profil → Apple Health on; Sağlamlıq app → Paya → Heart Rate allowed.
2. "collagen ... night ... notifying me for the morning time" — DONE in code. Cause: a dose reminder that came while asleep moved 15 min again and again until wake; moved ones also survived edits. Now a dose reminder moves at most 45 min and is dropped while asleep after that; editing a supplement clears every old moved reminder for it.
3. "Gym Duo ... disappeared" — DONE in code: Gym Duo is its own Home card again, group challenges carousel under it.
4. "illogicality in the recovery indicator" — partly coded: (a) a calendar rest day no longer drops Hazırlıq to 40 (chip says "Planda istirahət günü"); (b) "Ardıcıl 23 həftə" now counts weeks in a row, label "N həftə ardıcıl"; (c) "Həcm azalır 0 kq −100%" compares the same days of past weeks and says nothing before a workout is logged. Look of the recovery card: in the Məşq redesign mock.
5. "Those screens are chaos" (Məşq) — plain bugs fixed (warm-up chips one letter per line, "Ön bud" twice, English drill labels, second week card ignoring your real days, "1 training · 6 rest" English, "İstira…" cut). One redesign mock waits on his picks/OK.

## Dec 30 — new feature (end of list; Emin picks the order)
- "Add feature that ability to lock notification on the application of the phone, like Instagram, X" — DONE in code (B now, A after Apple approval, see below), mock with A/B: https://claude.ai/artifact/9dWLRhsVbe498rVBrCJdDf
  - Already in the code (FocusModeManager / FocusModeSettingsView): blocks chosen apps during a workout with Apple's Screen Time API, but switched off because Paya isn't signed with Apple's Family Controls capability. Works in development once the capability is added; TestFlight/App Store need Apple's approval request from his account.
  - Other way, no approval: iOS Fitness Focus silences chosen apps' notifications during workouts; Paya would show the one-time setup.
- Dec 30 (Emin, live workout screenshot): "show in the circle next exercise with its screens ... mini circles ... click and start it" — Emin picked A (Sıra). DONE in code, not compiled (LiveExerciseQueue). First mock rejected ("2 options looked the same", emojis). v2 with real exercise pictures, two different designs (A round photo queue, Future/Fitbod; B big next-exercise preview, NTC/Fitness+): https://claude.ai/artifact/6Smi7n5eJLZ4aWrW8PB6Ri. Header repeats move to the Məşq redesign.
- Dec 30: "Apple Music should be complementary ... turned on, off" — DONE in code: the music player shows only when switched on in the workout's ••• menu (off by default, remembered). Not compiled.

## Dec 30 — tester feedback (friend who uses Strong), via Emin
1. "başlanğıcda çox sual soruşursan" (too many questions at the start) — onboarding has 5 steps / ~12 questions. Emin picked "2 sual": DONE in code (see Dec 30 picks below).
2. "Strong işlədirəm, UI çox sadədir, nə qədər sadə olsa o qədər rahat" — the new Məşq design follows Strong's simplicity.
3. "Start empty workout tapa bilmədim ... içinə bir-iki exercise əlavə etmək istəyirdim" — Paya has no empty-workout start today (only "Train anyway" with a planned day). DONE in code: "+ Boş məşq başla" under today's card (see Dec 30 picks below).
- Emin on the first Məşq redesign mock: "So bad, so unprof" — redone from scratch (Strong / Fitbod / Hevy based, real photos, iPhone-size screens), same link https://claude.ai/artifact/TFNk5tx7f9SYmfo566ZJrF.

## Dec 30 — Emin's picks on Məşq mock v2 ("Dizayn: Bəyəndim / Başlanğıc sualları: 2 sual / Qızınma: Birləşdir / Qeyd kartları: Birləşdir / Yol xəritəsi: Birləşdir"; he saw only screen 1)
- Dizayn: Bəyəndim (Məşq tab, screen 1) — DONE in code, not compiled: today's moves as real photos on today's card (first 4 + "+N"); "+ Boş məşq başla"; "Proqramın" = the other days as cards (name + first 3 moves, tap shows that day); short rows Qızınma and Hərəkətlilik yoxlaması; one Qeydlər card. The exercise list, week strip, start buttons and chips stay (he didn't pick "Həftə kartları" or "Başla düymələri").
- Boş məşq (tester: "Start empty workout tapa bilmədim") — DONE in code: pick the first move, the workout starts, "Add exercise" adds more. Nothing goes into a day's program; History shows it as "Məşq"; it survives an app restart; the day's plan comes back after.
- Başlanğıc sualları: 2 sual — DONE in code: quick start = goal, then training setup (experience + equipment), then the program. Name is an optional field. "Özün haqqında əlavə et (ad, bədən, zədələr)" on the program screen opens the old 5 steps, nothing removed.
- Qızınma: Birləşdir — DONE: one "Qızınma" row (Məşq and Proqram), one sheet with the dynamic warm-up, the general warm-up and the smart warm-up sets.
- Qeyd kartları: Birləşdir — DONE: Set hədəfi + Yüngül həftə + Həcm in one "Qeydlər" card, one line each; a tap opens the full old card with its buttons.
- Yol xəritəsi: Birləşdir — DONE: "AI nə görür" moved into the Zal yol xəritəsi card; "Yol xəritən" opened the same roadmap as "Harada olduğun", so one row covers both.
- Not built: "Hazırsan · N" pill and "Əzələlər dinc" (the score ring on the card already shows readiness; muscle freshness has no data source yet).
- Screen 2 (Məşq zamanı) — his OK came ("Bəyəndim / Cədvəl / Böyük"), DONE in code, see below. Page: https://claude.ai/artifact/U74g4hqGAUcUSsdWi71vBQ
- App lock (notification lock): picked "Yol: B", "İkisi də: Bəli", DONE in code, see below.
- Dec 30: Emin's picks on screen 2 ("Məşq zamanı: Bəyəndim / Set cədvəli: Cədvəl / Böyük şəkil: Böyük") — DONE in code, not compiled:
  - Böyük şəkil: the exercise's own two library photos, 220 pt tall, alternating, name + "Set n / N" + muscle on the photo; tap still opens the muscle map. Moves with no photo keep the old small card.
  - Set cədvəli: during a workout done and coming sets are table rows under SET · ƏVVƏL · KQ · TƏKRAR · ✓ (same words as the plan table). Tap the numbers to edit, ✓ undoes a done set; PR, effort, 1RM, heart rate and effort chips still show under the newest set. The set being done keeps its big +/− controls and log button. Setting key paya_live_set_table (on).
  - Already there: timer in the top bar with Bitir, Sıra photo row (his pick A).
- Dec 30: app lock — Emin picked "Yol: B" and "İkisi də: Bəli" (B now, A after Apple says yes). DONE in code, not compiled:
  - B: "Məşqdə tətbiqləri kilidlə" screen (Sağlamlıq › Daha çox, Ayarlar › Xatırlatmalar, and a new "Məşqdə tətbiqləri sustur" row on Məşq) shows the 3 iOS Fitness Focus steps, "Ayarları aç" and "Qurdum". iOS silences the other apps; Paya can't do it itself. Auto-start needs the workout on Apple Watch (not tested whether iOS starts Fitness Focus for Paya's watch workout); without a watch, Fitness is turned on in Control Center.
  - A: the Screen Time block code is on the same screen, unchanged. It needs Apple's Family Controls (Distribution) approval: his request at developer.apple.com/contact/request/family-controls-distribution. When Apple's email comes, the capability goes into Paya.entitlements (one line, done by Claude) — adding it before then breaks TestFlight signing.

## Dec 30 — sweep for the gym-day build (Emin: "finish everything in the backlog ... everything I told you when I was out of the tokens")
Every message of his from Dec 26 to now was read again on the main chat. Each list has its own section above with a status per item:
Dec 26 (8 items), Dec 27 morning (9 items), Dec 27 picks (4), Dec 27 "Gym Duo slow", Dec 27 evening (6 points), Dec 29 (library add + Dec 28 workout text), Dec 30 (Amazfit, collagen, Gym Duo, recovery logic, Məşq chaos, app lock, next-exercise circles, Apple Music, tester feedback, mock picks, screen 2 picks, app lock picks). All are coded; none waits on code.
- Fixed in this pass: a past workout filled from text saved set types as "drop" instead of the app's "dropSet" (drop / AMRAP marks would not show in History). Now the same values as live sets.
- Compile read of every Swift change since Dec 28 (30 files): names, labels and types checked against their definitions. No compiler here, so Xcode is the real check.
- Still waiting on Emin, not code: Gym Guide picks (separate page), Apple Family Controls request (app lock A), push key, Fitbit Google project, 4 body images, MoveKit licence.

## Dec 30 — Emin, Proqram tab (screenshot 14:43)
1. "When I click on add button for one, then I go to click on other add button, the first one turn into the previous version" — DONE in code, not compiled. Cause: the screen and the plan kept one "applied" slot and one undo for all suggestions, so a second Tətbiq et took the first one's place. Now each suggestion keeps its own applied state and its own Geri al (also in the Zal yol xəritəsi sheet); undoing one only puts back what that one changed.
2. "no action, no logic" (Yüngül həftə row) — a row Paya can't apply now shows an arrow and opens its text. A real "Başla" (7-day light plan) is a pick on the Proqram mock.
3. "this screen is so outdated, so bad, so unprofessional" — mock with 2 genuinely different designs (A Strong/Hevy program list, B Fitbod "this week" by muscle) and 4 picks: https://claude.ai/artifact/7QazZxi9CM3kzGv8PvTvug. Nothing removed in either. Not built until he picks.
- Dec 30 (Emin, Proqram picks "Proqram dizaynı: A / Yüngül həftə: Başla düyməsi / Planı yoxla: Kiçik keçid / Alətlər: Kafel") — DONE in code, not compiled: header card (days a week, block week + bar, Dəyiş: seç · gətir · yoxla), day cards with move photos (tap opens the day on Məşq; Redaktə and "+ Gün əlavə et" open Manage days), suggestions card with a small "✨ Yoxla" link instead of the big orange button (the button stays only when there are no suggestions yet), Yüngül həftə "Başla" (same 7-day light week as the Yüngül həftə card; "Gedir · Bitir" while on), prep, roadmap, tool tiles (8, Səliqəni geri al when there is a backup). Nothing removed.

## Dec 30 — Emin: "axşam üçün qeyd elədiyim kollagen supplementi hələ də görsənir. Lock screen-də, appdə ... Sən düzəltmədin bunu."
- What the morning fix covered: only the notifications (a night reminder drifting to the morning; old moved reminders after an edit). Two other places were missed and are fixed now (not compiled):
  - In the app (Qida əlavələri və dərmanlar screen): the big card with "Qəbul etdim / Keç" showed the NEXT dose even when it was hours away, so at 15:00 the 20:00 collagen looked due. Now the big card shows only a dose that is due; a later one is one line "Növbəti: Kollagen · 20:00". The Sağlamlıq row says "Növbəti: … · 20:00" or "… · indi".
  - Lock screen widget: it showed the next dose all day. Now it shows a later dose only in the last 2 hours before it (same as the Dynamic Island card); before that "İndi qəbul yoxdur".
- His 13:06 screenshot still shows the old "Növbəti" card, so the phone has a build from before today's fixes.

## Dec 30 — Emin, screenshots 15:07–15:13 ("I will add more")
1. "İmage of exercises is not visible not loaded" — DONE in code, not compiled. Cause: the photo list (exercise library) was loaded only when the library screen opened, so Məşq, Proqram, the workout photo and the Sıra row got no pictures. These screens now load it themselves.
2. "some screens need improvement" — fixed in code: Proqram day cards counted all 26 moves of a day ("~225 dəq"), now what one workout uses (8 at most); Məşq list renamed "DİGƏR GÜNLƏR" (today's day is the card above); "AI nə görür" shows plain labelled rows in Azerbaijani with rounded numbers, the exact JSON folded under "Texniki görünüş"; warm-up: "2×8 each" → "hər tərəf", Dead bug / Bird dog in Azerbaijani, "Core (main)" chip → "Gövdə əzələləri", the long citation is one short line. Open: warm-up sheet look (icons, two blocks) — can go in a mock if he wants.
3. "məşq günləru ui issue" — DONE in code: colour dots were 8 × 44 pt in one row and pushed the card off the screen; now their own swipeable row. Names show in Azerbaijani ("Bütün bədən A") without changing the saved names unless he types; weekdays in Azerbaijani.
4. Home (15:13, marked in red): "upper part ... too much", "2 plus button", "indicators like sleep, recovering ... should be visible at first glance" — 3 expert reviews + mock with now / A (Whoop, Oura: 4 dials on top, smaller body) / B (Bevel, Apple Fitness: body left, 6 indicators right), 3 picks: https://claude.ai/artifact/PgA5PwqmLHWNzVFYLq8Uo4. "Bərpa g…" cut next to the 40 ring: fixed in code.
5. Home picks (Emin 15:22): "Əsas ekran: B / Plus düymələri: Bir düymə / Yuxu: Göstər" — DONE in code, not compiled.
   - Body card: your body picture on the left (smaller, Ön/Geri under it), a column on the right: Hazırlıq (number + word, opens Niyə), Yuxu (last night, opens Sağlamlıq), Məşq (1/3 bu həftə), Zülal (25 / 160 q), Su (tap +250 ml, hold for details), Addımlar. Son 7 gün / Bərpa / Bu gün under them. Files: HomeStatColumn.swift (new), HomeBodyHero.swift (`side`, `addActions`), PulseDashboard.swift (homeStatColumn, homeAddActions, heroChips).
   - One "+ Əlavə et" on the card (next to streak and Mərhələ): Güc · 80 dəq · setlər yazılmayıb (when a workout has no sets; orange dot on the button), Yemək, 250 ml əlavə et, Çəki, Hiss, own body picture (when none). The old Log row and the "+ Güc…" row are inside it now (his OK: "Bir düymə").
   - The five rings row under the body (it sat under the tab bar) is now the right column. Muscle labels sit on the muscle instead of beside the body (the column took their place); tapping a muscle opens its sheet as before.
   - Gap under the greeting: a hidden dose card no longer adds 16 pt.

## Dec 30 15:35 — Emin, 9 screenshots of the Home B build
1. "Whey və collagen yenə görünür axı" — FIXED in code (not compiled; needs his check). Home card showed "Collagen II · İndi · oyandın" with a medicine icon: Collagen is listed twice (as a medicine "Collagen II" and as a supplement). The night time is saved on one; the other had no card and fell back to the morning default ("oyandın"), so it showed as due all day. Now: a copy without a saved card is left out when the same name exists in the other list; medicines without a card guess their time from name/notes instead of always morning; the Home "Qəbul etdim" card, Lock Screen card and widget only use medicines whose card was saved. Whey ("+1"): after-workout dose, due because he trained today; if he took it and it still shows, he tells me how he logged it.
2. "bu günün hədəfi olan hissə nəsə qəribədu arada boşluq ... ui expertlər review elısin" — gap fixed in code (the hidden illness card took 16 pt under the body card). 3 expert reviews + mock now / A line bar with walk button inside / B one row: https://claude.ai/artifact/TfgBV1qjwxbU8cZ1ramW7G, 3 picks (card, Hazırlıq shown 4 times, Zal yoldaşı invite card while the duel runs). Waiting on picks.
3. Found in the screenshots, fixed in code:
   - Number tiles cut ("Bər…", "8 saat 45…", "bu həf…"): word under the number; sleep "8:45 saat".
   - "Məşq 1/3" next to "Bu həftə 2/3": the week strip counted a walk day; both now count gym days against the plan (walk day keeps its tick).
   - "Həftən 21–27 dek" showed last week under a this-week title: now "Keçən həftə"; "15 məşq · plan 3" counted walks, now gym days.
   - Temp card English ("1 active", "1-day streak", "/21d", long citation): Azerbaijani, short.
   - Temp "Qida əlavələri · Aktiv deyil" though supplements were ticked: it only read medicine logs; now reads supplement ticks too.
   - Water card "+50 / 0ml" wrapped and "0.0L / 2.5L": one line "+500 ml", "0,0 L / 2,5 L".
   - "Səhər xülasəsi · Xoş gördük" at 15:35: on Home until noon, then inside "Daha çox kart".
   - Stress "–" with no reason: says "Saat məlumatı lazımdır".
4. Emin 15:46: "the problem is not related to the design of the ring, but the pixels space between the cards and UX items ... bring some experts to review all the spaces" — DONE in code, not compiled. Audit of his 9 screens: card gaps were 12/16/17/29/32/33 pt because hidden cards still took a 16 pt gap. One spacing system (HomeSpacing.swift): edge 16 (was 20), card to card 16 only while a card shows (`.homeSlot()` on every Home card, LazyVStack spacing 0), card inside 16, tile grid 12 (was 10), the walk/start button attached 12 pt under the load card, "Daha çox kart" inner gap 16, list end ~100 pt (was ~140). Before/after on his own screenshots: https://claude.ai/artifact/Wr2BJMD8t4tiHrX76K1zLg.
   - "current ring design doesn't give me any insight. Maybe we should change it" — separate pick on that page (Dəyiş / Saxla). The ring mock (TfgBV1qjwxbU8cZ1ramW7G) stays for the shape if he picks Dəyiş.
5. Emin 15:53 "Halqa: Dəyiş · Change to bar" — DONE in code, not compiled: "Bugünkü yük" bar with the target zone (Hazırlıq sets it), one line ("Hədəfə X% qalıb" / "Bu günün hədəfindəsən" / "Hədəfdən çoxdur"), "hədəf X–100%". Readiness ring removed from this card only (Hazırlıq stays in the right column).
6. Emin 15:53 "You should be adding this for all screens ... checking gaps between cards" — DONE in code, not compiled. Same spacing rule on every screen (HomeSpacing.swift: `.homeSlot()` gives a gap only below views that show):
   - Əsas: done earlier (16 edge, 16 between cards, 12 tiles, button attached 12).
   - Məşq (Məşq/Proqram/Tarixçə and the workout screen list): hidden rows no longer leave 16 pt holes; Proqram cards 16 apart (were 14); warm-up sheet 16 (was 14).
   - Qidalanma, Sağlamlıq, İrəliləyiş: same, hidden cards take no space.
   - Week sheet, exercise details, Sağlamlıq/Məşq "Daha çox kart": same; fold-out inner gap 16 (was 12).
   - Every tile grid in the app: 12 pt (was 10), 16 files.
   - Screen edge 16 pt on 29 full screens that used 20 (onboarding, Sağlamlıq journey, water, bathroom log, lifestyle plan, workout done, health profile).
   - Workout done screen: edge 16 (was 24).
   - Rule for me from now: every screen and every mock gets a spacing check (gaps between cards, inside cards, edge) in the expert review, without being asked.
## GG2 — Gym Guide ideas (Emin 15:48 picks, 15:53 "All of them") — all DONE in code, not compiled
1. "İlk çəki təklifi: A Set sətrində" — a first-time move shows "Təklif · 12,5 kq × 12" above its sets; one tap fills the open sets. From a similar move with history (same muscle and equipment, 80%), else body weight × equipment share × training time. (GymGuideParts.swift, ExerciseCardView liveSets)
2. "Məşqdən sonra dartılma: A Bitişdə kart" — workout done screen: "Soyuma · N dəq" card with up to 4 library stretches (photos) for the muscles worked, 30 s each; "Başla" runs a 30-second timer per stretch.
3. "Əzələyə toxun: A 3 tab" — tap a muscle on Home: İsınma · Hərəkət · Dartılma tabs with photos; Hərəkət filtered Bədən / Hantel / Zal. Sheet can go full height.
4. "Sevdiyin qidalardan yemək: B Bu gün nə yeyim?" — Qidalanma Bu gün: protein and kcal left, one meal from the foods you log most (a protein food + one more), "Qeyd et" logs both, "Başqa" shows the next pair. No AI.
5. "Daha çox avadanlıq: B Qruplu siyahı" — Zalım: grouped list with switches (Sərbəst çəki, Aparatlar, Bədən çəkisi, Kiçik alətlər, Kardio), 14 new items (trap bar, EZ ştanq, rezin lent, TRX, plyo qutu, sled, ab təkəri, fitbol, medbol, kəndir, preacher skamya, hiperekstenziya, adduktor aparatı, qaçış zolağı). Plan swaps work for the new ones too.
6. "Paya üçün pulsuz veb alət: B Paylaşma şəkli" — new share card "Bu həftənin əzələsi": body lit by this week's sets, "Bu həftə sinə · 12 set", "Paya · App Store-da yüklə" line. The download link itself needs the App Store page once Paya is live.
## Dec 30 16:01 — Emin: "Why you cannot build yourself ... sending it to test flight ... while I'm far away from home"
- Repo made Xcode Cloud ready (ci_scripts, shared schemes already there, automatic signing, no secrets needed). His one-time steps in docs/XCODE_CLOUD.md (Apple sign-in and GitHub access are his). Not verified until the first cloud build runs.

## Dec 30, 17:15 screenshots + Apple Watch (Emin's words, status)
- "Why this notification?" (Whey · VAXTDIR · Məşqdən sonra): a walk/Apple Fitness session counted as a workout. Now only a gym session (Paya's own or a strength workout from another app) makes after-workout doses due. Coded, compiles in cloud pending.
- "Recovery indicator seems illogical": Hazırlıq 40 + "rest" came from the flare rule (air quality, noise, pressure or pollen alone counted). Now a flare needs a body signal + elevated level. Coded.
- "Bad design still" (Məşq): lower part to the approved mock: "Proqramın" tiles 2 per row + "Hamısı", rows in 2 grouped cards, 16 between blocks. Coded.
- Sağlamlıq: 6 rows in one grouped card; 14-day ring says "Nəticəyə N gün qalıb"; correlation line only when patterns exist. Proposal (needs OK): drop the footer "Təxmindir, tibbi məsləhət deyil" into the info sheet. Empty bottom area: not found in code, re-check on next build.
- Watch "older icon": repo icon is the new 3-ring one; the watch shows whatever build is installed. Re-check after the new TestFlight build.
- Watch English everywhere: language only reached the watch during a workout. Now sent with every push. Coded. Watch app needs one reopen.
- Watch numbers disagree (73 · 125h ago vs 34 vs phone 40): watch now gets the phone's Hazırlıq number + advice with every verdict, hides scores older than 24 h, same 75/50 zones. Coded.
- Watch "Flare risk rising" paragraph: follows the phone's new flare rule. Coded.
- Watch "Full body C" vs phone B: plan follows the day selected on Məşq; name now in app language. Open.
- Watch "too much text / buttons too big / hard to reach features": mock with 2 navigation designs + button sizes, waiting on picks (artifact 39kSZHzYAzV4DjUesEkjKW).
- Watch sleep 6.7 h / HRV 13 vs phone: not checked yet. Open.

## Dec 30, 18:27 at the gym (Emin's words, status)
- "lock screen, set management for the session is not here, not at all": the lock-screen workout card was ended right after it started (Dec 27 clean-up read the list too late). Fixed in 54643dd.
- "No synchronize with Apple Watch because I start in the phone and no information in the Apple Watch": no code cause found on the phone side; likely the Watch still runs an older Paya (old icon). Ask him to reinstall the Watch app from the iPhone Watch app. Open.
- "When I click on start workout, align with phone, it doesn't respond": with a phone workout already running the phone answered "not available". Now counts as started and resends it. Fixed.
- "Today's session OpenPy on the iPhone, it doesn't respond": same cause as above; also shown when the phone can't be reached. Fixed for the running case.
- Workout screen "crowd of numbers text": experts to challenge it, keep every feature. 2 mocks to come. Open.
- ƏVVƏL 65×12 but KQ 50: a weather-only flare allowed a 25% cut; fixed. Not confirmed as the only cause. Open to verify.
- "real-time update of the muscle map and homepage, muscle recovery, the number of sets I work based on the exercise and muscles ... while adding some sessions. If I didn't cancel the whole session ... update information of my week, months, real time.": not started.
- Dec 30 15:12 (Emin): workout screen redesign PARKED. "I didn't like it ... let's keep this aside. Later we can maybe look at ... I don't want your offer more anymore." No more options unless he asks. Mocks kept: HbPXXnrF6Nbt9W1S3ygJjx, DxmrkbaLEEvd3RisCEyz5W.
- Dec 30 15:12 (Emin): Home muscle map number → its sets. "if I click on number 6 in the body map, it shows the exercise sets that I did in this logic." Today the number = completed gym sets in the last 7 days plus today, 1 per set for the main muscle, ½ for a helper muscle, rounded. Build: tapping a muscle lists exactly those sets (exercise, day, sets × kg × reps, full or ½), adding up to the number. Not started; waiting on his order.

### Dec 30 afternoon (Emin, 3 asks)
- "Just once GIF works, then stop. But it should be constantly working while scrolling in the library." DONE in code 89b7eb2 (timer keeps running while scrolling; 3D cards now get a second picture and move too; card gaps 16). Not on phone yet.
- "Mainly I don't like this part" (rest block on the workout screen). Options page 3vFAsCDGixBXxVaPEepeDU: A small bar (recommended), B ring card, C button fills itself. Only that block changes. Waiting on his pick.
- "some of the exercises are duplicated in the library ... offer me to which one to remove, because my priority would be removing the ones that we don't have any picture or GIF". 18 pairs found (15 where one copy has no picture), pick page 8qvPZGsAB5n6KjZw7fYqrF. NOTHING removed yet. Plan once picked: hide the removed entry from the library and map its name to the kept one, so history, programs and plans still open it.
- Dec 30 19:44 (Emin picks): "İstirahət bloku: A · Kiçik zolaq" DONE in code eb353cf (one 64 pt strip: ring in heart-rate zone colour with pulse, time, next set, Undo, +15 with hold for −15, Keç). Duplicates: pairs 1, 2, 3, 4, 6, 16, 17, 18 DONE in code eb353cf (10 copies hidden, old names open the kept copy; Machine Bench Press and Thigh Adductor got the 3D clip). Pairs 5, 7-15: he marked both copies, which would remove the exercise; NOT done, asked which copy stays (page 8qvPZGsAB5n6KjZw7fYqrF updated). Correction: my first page called the 15 Paya copies "no picture", but each has a 3D moving picture.
- GIF fix build 89b7eb2: passed Apple's build (21 warnings), in TestFlight.
- Dec 30 20:38 (Emin): "Not all changes should be sent to test flight, but when I confirm" (Xcode Cloud hours are limited). From now on work stays on claude/project-thread-bfpb42; the build branch gets it only on his go. eb353cf (rest block A + 8 duplicate pairs) had already built (success, 21 warnings) before this rule, so it is in TestFlight. Nothing is waiting for the build branch now.
- Dec 30 20:39 (Emin keepers for pairs 5, 7-15): kept Incline Chest Press Machine, Hip Abduction Machine (Glute Abductor), Low Cable Fly, Cable Glute Kickback, Cable Woodchop, Bicycle Crunch, Captain's Chair Leg Raise, Resistance Band Overhead Press, Cat Cow, 45-Degree Hip Extension. Removed the other copy in each; old names open the keeper; each keeper now has the photo plus its 3D clip. DONE in code on claude/project-thread-bfpb42 only, NOT on the build branch (waiting for his go).

### Dec 30 20:44 (Emin, muscle sheet screenshot)
- "if I click number of the recovery, the number of the sets, like 6, 3, here is good, but needs some improvement, a little bit chaotic ... I want to see the exercises I did that generate this number". Mock page XdAjkPfhrLBWb9No2YSwwC: A number + list (recommended), B colour bar, C two tiles + day line, or keep. Nothing removed in any option. Waiting on his pick. Read as: muscle sets list goes first (confirming).
- Bugs found in the same screenshot, fixed in code (working branch only, not built): "Bərpa olunacaq 2 yan, Ş., 20:43" now = last workout + recovery hours, full weekday ("Cümə axşamı 20:00"); "Hantel" no longer lists body-only moves (Bodyweight Walking Lunge); chips that overlap on the body map (11 on the chest, 12/11/15 at the shoulder) move down until they don't touch.
- Checked: 1 % right after training is correct; 72 h for a big muscle like ön bud is the app's rule (big 72 h, small 48 h, x1.2 after 6+ sets in one session).
- Dec 30 20:51 (Emin): "Əzələ paneli: C · İki kart + gün xətti". DONE in code (working branch only, not built): two tiles (Set · 7 gün ring with 10–20, Bərpa ring with % and ready time, "Tam bərpaya N saat"), then the workouts behind the number by day, each exercise with its photo/3D, "+3" points and every counted set (70×12 · 70×12 · 80×10). The list adds up to the number on the body (same counting: main 1, helper ½). Kept: plan button, Isınma/Hərəkət/Dartılma tabs, "not trained recently" text, Son məşq.

### Dec 30 21:35 (Emin): "Still, Gmail [GIF] loading is very slow" + "screens ... waiting for UI improvement, but you just ignore it"
- GIF loading slow: DONE in code (working branch, not built). Library looks 8 cards ahead (was 4) for photos, and downloads the 3D clip of the next picture-less cards early; a 3D card waits 350 ms on screen before its picture (was 600).
- Sağlamlıq empty area at the bottom (his 13:15 screenshot): FOUND and fixed in code. Sağlamlıq and İrəliləyiş reserved the tab bar space twice (124 pt + 28 pt); now 28 pt like Əsas, Məşq and Qidalanma. Check on phone that the last card isn't under the tab bar.
- Screens list sent to him with a status each (Proqram, 6 Məşq screens, Home top, 9 Home screens, 3 screens 17:15, 10 Watch photos, workout screens, library, rest block, muscle sheet). Open from it: other Watch screens after reinstall (his photos were of the older Watch app), 2 picks on the Home ring page.

### Dec 30 21:40 (Emin, 7 screenshots): "consider whole page for the UI UX improvement, especially for the food section. Some buttons are too big ... a little bit chaotic ... check the icons of the food ... expand the list of food ... icons are not matching"
- Mock page FyWLGj9pfwANQtMPuoYWib: Qidalanma top (A search line / B one + button), "Bu gün nə yeyim" + "Yenidən əlavə et" (A one card / B swipe cards), Məşqdən sonra card (A compact / B 30-min ring), Məşq top (A one choice row / B chip row), Home 4 small cards (A list / B small tiles), food list order (icons first / new foods first). Nothing removed in any option. Waiting on his picks.
- Fixed in code now (working branch, not built): "4 eggs (200 g)" shows in Azerbaijani ("4 yumurta (200 q)"), old saved portions too; meal timeline uses the food's own picture (boiled egg showed a black oval); Sağlamlıq "Bugünkü məsləhət" row has the same card look as its neighbours (looked stuck to the card above).
- Food list today: 463 foods (375 world + 31 AZ + 29 TR + 28 RU). Expansion (~150 Azerbaijani dishes and products) and a full icon check wait on his order.
- "just give me for the cases you're expecting me to pick": pick list sent (duel bar, 3 cards, App Store screenshots, Home ring page 2 picks, Sağlamlıq footer). Morning check was already picked (B) and built.

## Dec 30, 17:53 picks (Emin) — status
- Duel zolağı: B — already built Dec 25 (each person's own bar to their own goal). Nothing new.
- 4 Çəki qeyd et A, 5 Qidalanma seriyası A, 6 Davranış ↔ Bərpa A — already built Dec 27 (his screenshot shows "Vərdişlər və bərpa 2/14"). Nothing new.
- App Store şəkilləri A · AZ+EN — image maker built Dec 25 ("7 Make App Store Images"). HIS STEP: fresh screenshots from the new build in AZ and EN, then double-click.
- Hədəf kartı B — CODED (not compiled): "Bugünkü yük" is one row: small ring with %, "hədəf X–100%", one line; on a rest call the walk is a green "15 dəq" pill at the end of the row and "Yenə də məşq" is the link under it. Other days keep the big Start button.
- Hazırlıq təkrarı: Bir yerdə — CODED: the "Hədəf Hazırlıq N-a görədir" line left the load card (kept for VoiceOver); "Məşq bərpası" was already in "Daha çox kart". Hazırlıq shows on the hero only.
- Zal yoldaşı: Birləşdir — CODED: while a group challenge runs, the "Dostunun qoşulmasını gözləyirik" card becomes one row under the challenge card with "Yenidən dəvət et". Without a group challenge the card shows as before.
- 5- yes (Sağlamlıq footer) — CODED: footer removed from the screen; the same line is in the Niyə info sheet and Settings.
- Qida siyahısı: Əvvəl ikonlar — CODED: all 461 foods checked. 15 fixed: coloured dots replaced (Plum 🍑, Prunes 🍑, Fig 🍐, Dried figs 🍐, Persimmon 🍊, Dates 🌴, Pomegranate 🍎, Beetroot 🍠), organ meats 🥩 (chicken liver, heart, gizzard), Beef jerky 🥩, Goose 🦆, Okra 🫛, Corn starch 🌽, RU vegetable plate 🥗. Apple has no emoji for plum, fig, pomegranate, persimmon, dates or beetroot, so those are the closest look. Meals of two foods ("Yumurta + Bal") now take the first food's icon in the day timeline. Food list expansion (~150 AZ foods) is next, not started.
- Qidalanma üst hissə B, sürüşən kartlar B, məşqdən sonra B, Məşq üst hissə A, Əsas 4 kiçik kart B: waiting — the 7-screen before/after design moved to a separate design session.
- Nothing pushed to the build branch. All on claude/project-thread-bfpb42, waiting for his go.
- Dec 30 18:17 (Emin, build go: "No"): "Before building anything, you should be sending me the examples ... very good ones that I can choose." No TestFlight. No new UI coding until he picks from strong visual options (7-screen design is with the design session). Commit 029d848 stays on the working branch as is.

## Dec 30, 18:35 — 7 screens (Emin's picks 1A 2B 3B 4B 5A 6A 7A 8B) — CODED, NOT COMPILED, not on phone
Spec: /mnt/project-files/paya-redesign-dec30/SEVEN-SCREENS-SPEC.md (design session). Replaces the earlier food/Məşq picks.
- 1A Məşq · Proqram: day cards in a side-scroll with 2×2 exercise photos (today first, orange border, "Bu gün" / weekday / "Edildi"); Hazırlıq card 3 columns (Qızınma, Hərəkətlilik, Sustur, "N/3"); tools card 4 tiles (Plan və məşqçi, Mənim yolum, Kitabxana 1 126, Set hədəfi 3 × 8). Set hədəfi tile opens the Qeydlər sheet with all its rows (Set hədəfi, Yüngül həftə, Həcm). Files: MesqProgramFeed.swift, PulseTrainView mesqLowerSection.
- 2B Məşq top: two round 40 pt buttons (flame = Ağrılı gün, •••); photo strip clipped so "8 hərəkət · 25 set · 62 dəq" sits under it ("· Bu gün" left out, older "N gün öncə" kept); one Variant row ("Tam · 62 dəq", Dəyiş) opens a sheet with Ağrılı gün, Yüngül/Tam/Bərpa and every time chip (62 dəq, Qısa, Vaxtım azdır, Səfərdəyəm, why chip, finish time); "+ Boş" beside Başla in the bottom bar (the old button stays only when a day has no moves). UNVERIFIED: iOS 26 may still draw one glass pill around the two round buttons.
- 3B Əsas: one card, 4 rings (Çəki neutral ring, Rekord full amber ring, Alovlanma ring = score, Stress ring = score, or dashed ring + watch + "Saatı qoş" without data). Same taps.
- 4B Qidalanma after workout: header "Məşqdən sonra" + intensity chip + timer chip (minutes left in the eating window, "Vaxt bitdi" after); one meal at a time (80 pt icon tile, Zülal/Karbohidrat bars against the targets, Yağ "az"); Qeyd et (logs it) / Başqa; paging dots; header tap opens the full advice + all 3 meals with Qeyd et. Meal macros are typical plate values. 3 tiles: 72 pt, bar or 5 segments, one-line titles. Sticky strip: solid background + shadow, 16 gap.
- 5A + 6A Qidalanma top: orange + button (60 pt, bottom right, long press = camera) opens "Əlavə et" with 8 items (Şəkil çək, Yaz/de, Son, Barkod, Etiket, Kalori, Boşqab, Daha çox = old ••• menu). Big Şəkil çək + tiles removed from the top. Meal card: header = that food's kcal, 44 pt icon tile, "4 ədəd · 200 q · 310 kkal", round ↻ repeat, two outlined pills (Yemək əlavə et, Boşqab). "Bu gün nə yeyim?": no 96/1973, one row with round Başqa (⇄) and Qeyd et (+). Timeline: MealIcon helper (catalog emoji → word list → 🍽️), never SF symbols; preflight now fails on NutritionE2.icon(for:).
- 7A Sağlamlıq advice: verdict (Tam məşq et / Yüngül məşq et / Bu gün istirahət et) from today's call, up to 2 real reason chips (Hazırlıq N, Alovlanma yox/riski, Stress yüksək, Yüngül həftə vaxtı), divider, today's workout row (photo, name · minutes → opens Məşq) or "İstirahət günü"; ↻ and ••• apart; body tap = full text. New AppState.requestedTab for the tab switch.
- 8B Food list: chips Hamısı · Yerli · Səhər · Ət · Süd · Şirin + old categories; 4-column icon grid, name under; "Yeni" badge for 14 days. 12 new foods (kətə, xəngəl, fəsəli, sabzı qovurma, çığırtma, küftə bozbaş, lahmacun, pide, mantı, borş, sırnik, tərxun; macros checked 4P+4C+9F), şəkərbura already existed. AZ names added: balıq, qızılbalıq, omlet, kolbasa, sosiska, mərcimək, şaftalı, fıstıq, kəsmik, dönər, qarabaşaq, mürəbbə. WAITING: his list of foods he couldn't find.
- Nothing on the build branch. Waiting for his "send".
- Dec 30 evening: Emin said 'Send the build now'. 447c285 on the build branch, Xcode Cloud archive SUCCESS (21 warnings). Waiting on his screenshots of the 7 screens.

## Dec 30, 23:23 Baku — Emin's 4 points from the new build
1. "Gym dou app açılanda yüklənməmiş olur" — CAUSE: Home is a lazy list, so the Gym Duo card only started loading when it scrolled into view; the saved copy was also skipped for good if it was tried before sign-in finished. FIX (coded, not compiled): CrewService.warmUp() runs when the app opens, after sign-in and every time the app comes back (asks the server again after 60 s, retries once after 3 s on failure, then group challenges); the saved copy is tried again once the user id is known.
2. "screendə insana click edəndə o visual pro versiyada maraqlı insightlarla açılmalıdı" — tap the body figure on Məşq → Pro insights. With the design session for mocks.
3. "həftəlik trendlər səhifəsi textlər bir birinə girib" — FIX (coded): Həftəlik cəmi yük: a date every 3rd week ("2 noy", "23 noy", "14 dek"), touching labels dropped, chart 120 pt high, "28 570 kq". Həftəlik trendlər: labels only every 3rd week (Charts had ignored the list), and the badge now compares this week with the same 8-week average shown below it (was +198% vs last week next to "8 həftəlik orta 21.7k"; now about +32%).
4. "məşq yaşını maraqlı screen etmək olar" — better Məşq yaşı screen. With the design session for mocks.
- His screenshot confirms the Məşq flame + ••• buttons still render inside one iOS 26 pill (noted for his review).

## Dec 30, 20:01–20:08 Baku — Emin's approved picks (all coded on claude/project-thread-bfpb42, not compiled, not sent)
- 5 risky lines: 4 Azerbaijani lines with wrong number slots fixed (4178, 4179, 8373, 8381). Voice coach (9932): tries an Azerbaijani voice first; iOS has none today, so it falls back to Turkish, then English.
- 747 translation fixes: all applied (Localizable 644 lines + 18 BacklogWave1 + 86 Swift lines; 13 duplicates covered).
- 13 words app-wide (152 lines): Nəbz dəyişkənliyi, Ağrılı gün (day/toggle) / Kəskinləşmə (risk; Home tile now "Kəskinləşmə"), Ayarlar, Nəbz, Qızınma, Cəmi yük (only where it means kg × reps; set-count "həcm" for MEV/MAV, food size and muscle size left), Omba, Dartınma, Zülal, Üst bədən / Alt bədən, Güc, Məşq yoldaşı ("Zal yoldaşı" kept as the Gym Duo feature name), q.
- 9A Məşq yaşı screen "Məşq pasportu": tap the card on İrəliləyiş → half-ring gauge (Yeni/Orta/Təcrübəli), milestone dots, 3 tiles (məşq həftəsi · məşq · ardıcıl), Sən vs Normal monthly strength gain (Sən hidden under 4 weeks of data), next milestone, "Necə hesablanır ›" opens the existing sources sheet + start-date setting, share poster.
- 1A Bədənim "Canlı xəritə": tap the small body picture on the Məşq card → full screen, Ön/Arxa, Bərpa / Bu həftə set / Güc colours, tap a muscle → card (Bərpa %, Set vs ideal, Güc 4 həftədə, one line). No own picture → anatomy figure + "Öz şəklini əlavə et". The old "Bu günün əzələləri" sheet opens from a row inside (kept). PRO chip shown; no lock (everyone has Pro now).
- 12B Day names "Sıra nömrəsi": days Paya named (ready-made programs, Session A/B/C, New day) show as "1-ci məşq, 2-ci məşq…" in program order everywhere (Məşq card, Başla, program list, Watch, history, share). A name he typed stays. Məşq card: 20 pt name + week dots + top 3 muscle tags (focus line replaced by tags, as picked). Program list: number badge + tags line.
- Dec 31, 08:29 Baku (Emin: "Send again to testflight"): the 00:17 build never left the Xcode Cloud queue (no build mail after 1005), so a new build was sent with the same work.

## Dec 31, 08:47–09:00 Baku — Emin's points on the new build
1. "İki dəfə düşüb günə başla" — FIXED (coded): the Home composer added its own "Gününə başla" copy with a "Niyə?" line on top of the fixed card. Only the fixed card shows now.
2. "Daha yüngül və qısa variantı necəsə bir button kimi" — mocks A (merge into the Variant row) / B (one advice button opening a sheet). Page: https://claude.ai/artifact/Hb38xxg9b3pBScupLNgtNP. Waiting on his pick.
3. "Butterfly zad exerciseləri expandable ya səliqəyə salmaq" — mocks A (one card, expandable rows, Hevy) / B (2-column photo tiles). Same page. Waiting on his pick.
4. "2 dənə archer pull up var" — the library has one Archer Pull-Up and one Archer Push-Up (different moves); the picture under the pull-up name belongs to the push-up card below it. Full sweep of all 1116 moves:
   - Real duplicate the Dec 30 review missed: Leverage Shoulder Press = Machine Shoulder Press. PROPOSAL: hide Leverage Shoulder Press (old name opens Machine Shoulder Press). Needs his OK.
   - Near duplicates, PROPOSAL: hide "Pushups (Close and Wide Hand Positions)" (opens Pushups). Keep as separate moves: Cable Lateral Raise / Cable Seated Lateral Raise, Body Saw / TRX Body Saw, Squat with Bands (barbell) / Squats - With Bands, Band Good Morning / (Pull Through).
   - Wrong equipment tags FIXED (9): Close-Grip EZ Bar Curl, Decline EZ Bar Triceps Extension, Reverse-Grip EZ Bar Curl → EZ bar; Lying Close-Grip Barbell Triceps Press To Chin, Reverse Barbell Preacher Curls → barbell; Smith Incline Shoulder Raise → machine; Band Assisted Pull-Up, Seated Band Hamstring Curl → bands; Medicine Ball Rotational Throw → medicine ball.
   - Wrong 3D clips, PROPOSAL (needs OK): Band pushdowns and Resistance Band Pushdown show a cable clip; Outdoor Walking shows a treadmill clip.
   - 108 moves have no own photo or 3D clip (app guesses a picture by name or shows the muscle icon), e.g. Archer Pull-Up, Suitcase Carry, Lateral Lunge.
5. "Bud xarici · 1" tile — FIXED (coded): tile counts were made while "recommended only" was on and never redone when he switched to all moves (abductors are 10).
6. Hərəkət seç: filters hide on scroll down, come back on scroll up — CODED (search, switch, filters and tiles all kept). The total no longer shows twice.
- Dec 31, 09:20 Baku (Emin's picks): 1B "Bir məsləhət düyməsi" CODED: the lighter-day banner and the "Qısa et" card are one small button in the Məşq card ("Bu gün yüngül · 13% az ›"); its sheet has the reasons, "Bu nə deməkdir?" and "Qısa et · 20 dəq". 2B "Şəkilli 2 sütun" CODED: today's moves before the workout show as photo tiles, 2 a row (number, name, plan, last result); tap opens the move's page; "Daha N hərəkət ›" tile after 6. Flare and glucose warnings stay as they were.
- Dec 31, 09:21 (Emin: "Hamısını gizlət (5)") DONE in code: Leverage Shoulder Press and Pushups (Close and Wide Hand Positions) hidden (old names open Machine Shoulder Press / Pushups, so history stays); 3 wrong 3D clips removed (Band pushdowns, Resistance Band Pushdown, Outdoor Walking).

## Dec 31, 19:42 Baku — QA pass on onboarding and sign-in (Emin: "Merge and build")
Report: https://claude.ai/artifact/E6iDtSNTqj5SM524yR6Vav (issues, 6 decisions, 16-step phone test).
- CODED (11): password hint 6 vs button 8 (6-7 char passwords could not sign in); error shown twice; email trimmed; server/Apple errors as plain AZ/EN sentences; "Continue with Apple" translated + outline in light mode; Kişi/Qadın translated; experience titles not Title Cased; name optional in full onboarding + white Continue text; Supabase 5xx no longer signs people out; "(A)/(B)" mock labels removed from Lock apps copy; InfoPlist.xcstrings with Azerbaijani permission prompts.
- WAITING ON EMIN (proposals, my pick A for each): D1 remove "Not now" from the Health explainer (App Review 5.1.1); D2 hide "Block apps" until Apple approves Family Controls; D3 portrait only; D4 guest → existing account: ask keep phone data or restore backup (mock first); D5 reset link opens Change Password; D6 retry cloud restore when back online.
- APP STORE TEXT: review note 7 in APP_STORE_METADATA.md says no external AI, but Gemini AI is on. Needs rewriting before submit.

## Dec 31, 20:00 Baku — Go-live review panel (Emin: "more QAs ... database, cybersecurity expert, architect")
Findings + verdict in the QA report (Go-live sections). Verdict: not ready yet.
- FIXED in code on claude/project-thread-king6g (not built): new installs got the owner's Dec 25 workout and day C change; store recovery looked in the wrong folder (crash loop) and now falls back to memory; failed workout save cleared the recovery copy; a workout with logged sets was deleted after 6 h (now 24 h).
- WAITING ON EMIN: Q1/Q3/Q4 read-only SQL results (RLS on health tables, Gym Duo/challenge guards, delete-account foreign keys); challenge_members guard SQL (his yes); privacy policy update; show "—" for readiness with no data; hide dev "Test as" screen and API key fields in Release; auto backup decision; server settings (PAYA_ALLOW_SANDBOX=false, email confirmation/CAPTCHA, Google spend cap).
- TO FIX (on his OK): Watch/Lock Screen sets lost before Train tab opens; check-in ignored without Health; second profile sees first's data; paused+killed Resume dead; 0-set workout saved; last set ends Watch workout; auth deep link PKCE; 12,5 comma on label scanner; Home water 2.5 L fixed; launch speed (readiness x3, dedup, Home loads all).
- Dec 31, 20:00 (Emin: "Fix all 10") CODED on claude/project-thread-king6g, not built: Watch sets and Watch End wait on disk until the Train screen is ready (never dropped); Lock Screen "Log set" taps wait the same way; Resume works after the app was killed during a pause; 0-set workout = discarded (button says "End without saving"); last set no longer ends the Watch workout (Watch shows "All sets done" + End & Save); records compared per profile; check-in counts without Apple Health; Home, effort and strain filtered by profile, profile switch reloads at once, profile screen line made honest; label scanner takes 12,5; Home water uses your goal; "Product not found" translated; email sign-in link must match the email this phone asked about; readiness worked out once at launch (not 3 times); duplicate cleanup scans the last 45 days after one full pass.
- Dec 31, 20:14 (Emin: "take a decision for the best practice ... fix everything ... full control") CODED on claude/project-thread-king6g, not built. Decisions taken (each in the QA report with a reason): Health explainer has only Continue; "Block apps" hidden in Release until Apple approves (familyControlsApproved flag); iPhone app portrait only; guest → existing account asks "Restore my backup / Keep this phone's data"; reset link opens Change Password; offline reinstall retries restore once; readiness shows "—" with no data; dev "Test as" tiles, fixed v1.0.0 tile and own API key fields DEBUG-only; auto backup after a workout and on background (max every 6 h); different account asks before removing data; privacy policy + terms + App Store notes updated (on this branch; GitHub Pages serves main, so not public yet); new SQL migrations and docs/GO-LIVE-SQL.md for Emin to run; server functions changed (redeploy needed). Not done: workout date stays the finish time (two places depend on it), duplicate custom-session index left off (would break backup), two-phone overwrite needs a server change, exercise images still load from a third-party repo.

## App Store go-live (Jan 1, 2027)
- DONE: privacy + terms live on the website (main, checked live). App Store Connect: listing, subtitle, categories, age rating (13+), privacy answers (Publish = Emin), price Free, 174 countries (no mainland China), iPhone only (Mac/Vision off), Pro products (yearly $29.99 + 1 free week, monthly $4.99, lifetime $79.99), review notes + contact, build 1012 attached (permission texts fixed, exercise images pinned).
- Jan 1 later: LAUNCH FREE (Emin "Go ahead"). PurchaseManager.paidProEnabled = false; coach function gives everyone 60/month until secret PAYA_PAID_PRO=1. TO ACTIVATE PAID: set paidProEnabled = true, supabase secrets set PAYA_PAID_PRO=1, accept Paid Apps agreement + tax + bank, attach the 3 products to the version, paywall screenshots, send a build.
- EMIN: EU trader (DSA) status, medical device declaration, content rights, Publish privacy, demo account login, screenshots (iPhone, Watch), Add for Review. Supabase: redeploy coach (free launch cap).
- OPEN (code): workout date = finish time; two-phone overwrite needs server change; MoveKit list from Hugging Face not pinned.
- Jan 1 14:00 (Baku 18:00): Paya 1.0 (build 1014) SUBMITTED, status Waiting for Review, releases automatically once Apple approves. EU: declared non-trader (not sold in EU). Demo account: none, reviewer uses guest mode + Sign in with Apple.
- AFTER REVIEW (parked, in order of need): Home weekly-streak flame showed 4 then 0 on build 1014 (PulseDashboard weeklyStreak, not yet investigated); redeploy Supabase coach so everyone gets 60 AI messages (Emin); "activate" paid Pro later; refresh Home/Health/Nutrition screenshots; saved food names stay in the language they were logged in (FoodMemoryStore); Train chips "Back.../Tric..." cut off.
- Jan 1 (Emin, "Code it"): Body picture wizard 4 → 3 steps. Photo step and "Send photos + prompt" removed; step 1 is the prompt with "Copy and open Gemini" (hero), Copy only, ChatGPT; then upload front + back; then Ready. Coded on claude/project-thread-king6g, not built yet. On his "Send it" (16:50Z) sent as version 1.0.1 build 1015 (push did not trigger Xcode Cloud; started by hand in App Store Connect). 0 errors, on TestFlight. Widget and complication Info.plist versions now follow MARKETING_VERSION.
- Jan 2 2027: Apple REJECTED 1.0 (build 1014), guideline 2.5.1: automated scan found Screen Time APIs (FamilyControls, ManagedSettings in FocusModeManager / FocusModeSettingsView) without the Family Controls entitlement. Emin: "Leave it out, resubmit". Fix: that code is now behind compile flag PAYA_FAMILY_CONTROLS (off), so it is not in the app; hidden "Block apps" section unchanged for users, Workout Focus unchanged. Also swapped the private "App-prefs:SCREEN_TIME" link for the public Settings link. preflight 2b now blocks both. To bring Block apps back: get Apple's Family Controls approval, add the entitlement, turn the flag on.
- Jan 2 12:01 Baku: version renamed 1.0 -> 1.0.1 in App Store Connect, build 1016 attached and RESUBMITTED (Emin: "You did, I am consent"). Status: Waiting for Review. Build 1016 = Screen Time fix + 3-step body picture flow.
- Jan 2 2027 (Emin: Fitbit tester's Health data not read; sleep 7h11 -> 7h55 in Health after Fitbit sync, Paya kept old): branch claude/health-sync-fix, NOT built. (1) Setup started with Apple Health and Fitbit OFF, so tapping Next switched Paya's Health reading off: now ON by default, one-time migration turns both on for saved profiles, explicit switch flips are remembered. (2) No refresh when another app syncs: HKObserverQuery per signal + reload a few seconds after opening, posts .healthDataChanged; Home and Health redraw. Health tab sleep card read a stale copy and loaded history only when empty: now live + refreshIfStale(60 s). (3) Steps / active energy summed every device (iPhone + Watch + Fitbit double count): now Apple Health's daily totals. (4) Resting HR and weight kept the day's oldest value: now newest. (5) Sleep merged all devices into one night: now one device per night (most sleep), like Apple Health. Known gap: Fitbit does not share HRV with Apple Health.

## Jan 2 2027 · Automatic phone checks and wider tests (Emin: "Can we expand the testing and can we build the logic that you can do manual testing as well")
- UI test target PayaUITests: 9 tests for the 9 phone checks plus a tap-every-button pass, screenshot of every screen. CODED, not compiled or run.
- Test mode -PayaUITest (own database, English, fake Apple Health with a Watch night and a Fitbit sync, seeded workouts). Off for everyone else. CODED.
- Cloud read-back: ci_post_xcodebuild.sh exports screenshots after a test run and, with Emin's secret PAYA_SHOTS_TOKEN, pushes them to branch ui-test-shots. tools/ui_shots/compare.py compares two runs. CODED, checked locally on made-up pictures.
- New Linux logic tests: gym_logic_test (Tidy my days, Gym Brain statistics, 28 checks), health_logic_test +5 (fake Health numbers). PASS.
- Jan 2 (Emin "Set it up and run"): workflow "Paya UI Tests" made (manual start only, iPhone 17 Pro simulator). Run 1017: 0 build errors, 8 of 9 passed, 16 min. test05 flame read 0 on first paint; test now waits for the loaded number. Emin added PAYA_SHOTS_TOKEN. Next run waits for his go.

## Jan 2 2027 · Paya for everybody (Emin: Flare showed on a friend's phone)
- One switch for condition features: Paya/ConditionGate.swift (profile condition or "Track pain or a condition"). Default off. Emin's profile keeps everything. 13 leaks gated, list in docs/REGRESSION_2027-01-02.md. CODED, not compiled.
- Persona tests: PayaUITests/PayaPersonaChecks (no condition, condition, pounds, woman, no Health/Watch; all as guest), tools/persona_logic_test (15 checks, PASS).
- OPEN (needs Emin's OK): take "Log a Flare" and "Flare Risk" off Apple's automatic Shortcuts list (shown to every user).

## Jan 2 2027: Apple Watch workout doesn't start (Emin, high priority) — FIXED ON BRANCH, not compiled
Emin: "I started the session in phone, but it doesn't start in Apple Watch... when I click on Start Workout in Apple Watch, it doesn't start. Just same buttons again and again."
Causes found in code (builds 1014 and 1016 have them too):
1. Watch "Start workout · With iPhone" only asked the phone. If Paya on the phone was closed, not on the Train tab, or out of reach, it changed a small subtitle and nothing started. Now the Watch always starts: linked to the phone, or today's plan on the Watch (sets sync later), or a plain strength workout.
2. Phone start calls the Watch start twice (startWatchApp launch + phone context). The second HealthKit session failed and its error set the running workout to "not active": screen back to the start buttons. Now one start at a time, a running session is taken over, and only the current session's failure counts.
3. A Watch plan session whose workout failed stayed "active": every new start was refused and the phone's updates were ignored. Now it is released.
4. One failed start never came back (only the first "running" message started it). Now the Watch retries every 30 s while the phone session runs.
5. Start errors were below the grid, off screen, in English. Now at the top, in the Watch language, with the Health settings path.
Tests: tools/watch_logic_test (19 checks, pass on Linux). Watch screens can't be UI-tested in the cloud run (no paired Watch simulator); needs Emin's Watch after a build.

## Jan 2 2027: crash after logging a set (Emin, "10 times", top priority) — FIXED ON BRANCH, not compiled
TestFlight crash reports 4:04, 4:12, 4:15 PM (build 1016, iPhone 16 Pro, iOS 27.2.1) all have the same stack:
VoiceSetLogger.ask -> SpeechDictationService.start -> AVAudioNode.installTap -> NSException (SIGABRT).
After a set is ticked, "Log sets by voice" (AirPods ask reps) starts the microphone. The audio engine was made once
and kept; after the route changed (voice coach speaking, AirPods, lock screen) its microphone format was stale, and
installTap threw an exception Swift can't catch. Every build since Dec 24 (W4 B) has it, 1014 and 1016 included; only
people who turned on "Log sets by voice" (off by default) hit it.
Fix: new engine each start, format checked against the mic before tapping (AudioTapFormat), one start at a time,
safe cleanup on failure, a kind message instead of a crash. preflight now blocks any unchecked installTap.
Test: tools/crash_logic_test (11 checks pass). Workaround until a new build: Settings > Reminders > "Log sets by voice" off.

## Jan 2 2027: Hyperextension / Back Extension disappeared (Emin: "Fix it") — FIXED ON BRANCH
Cause: the Dec 30 library duplicates round 2 hid "Hyperextensions (Back Extensions)" as a copy of "45-Degree Hip Extension"
(ExerciseDuplicates). Its name still opened the 45-degree entry, so history stayed, but the name he looks for was gone and a
search for "hyperextension" found nothing. Fix: visible again; "hyperextension" and "back extension" now find all three
(Hyperextensions, Back Extension Machine, 45-Degree Hip Extension); preflight 2c fails if a name on ExerciseDuplicates.mustStayVisible
is hidden or a hidden copy points to a name missing from the catalog.

## Jan 2 2027: expert review "Paya for everyone", plain bugs fixed on the branch (not compiled yet)
Fixed: Siri Log my weight takes pounds/kilos (150 lb was saved as 150 kg); Log a Flare only with flare tracking on;
owner-only data fixes (25 Dec workout, rope 353 kg, Machine Lateral Raise day C, flat 12 reps) never run on other phones
(OwnerOnlyFixes); old migration no longer marks people as having RA; AI: name no longer sent, weekly insight uses their
planned days and drops flare/joint pain without a condition, Ask Paya condition parts only with a condition, symptom diet
uses their condition not "e.g. RA", no-food AI uses their targets, offline coach uses their water goal; protein reminder
only on days with food logged; reminder times in the phone's 12/24-hour format; condition picker starts on "Choose…";
medicine default Daily with neutral examples; biological age uses sex-aware norms; glossary Flare day only with a condition;
"Condition log" -> "Journal"; "No joint pain" -> "No pain"; Watch "Pain log" -> "Quick log", Supplements header matches;
What's new Watch page only with a Watch; "Çay counter" -> "Tea counter" in English.
Left for Emin's picks (1-12) and for item 14 (App Shortcuts list: Apple's list is the same for everyone, so hiding needs his pick).
Not done yet (plain fixes still open): chosen days per week saved as training days + calorie training days, second setup
with Fitbit on, "Friend" greeting, permission texts, warm-up band moves, My gym machines, day-one chips, jargon on cards,
strength standards exact lifts, week start by region, steps goal, duel by volume, food per-$ and currency, Digestive
Patterns flash, hips "good", jet-lag line in Azerbaijani, Watch HRV/RHR tile names, "band" wording, Fitbit tile, share routes.

## Jan 2 2027: Emin's "Paya for everyone" picks 1A-12A
Picks: 1A ask 3 quick questions, 2A starter from their answers, 3A 3 reminders on / setup asks the rest, 4A 5 Home cards
then more with data, 5A food region setting, 6A supplement suggestions, 7A opt-in "More tracking", 8A one Units page,
9A plain words with source in "Why?", 10A neutral card colour, 11A one-time fixes only on his profile, 12A hide until they work.
Done on the branch (not compiled): 11A (OwnerOnlyFixes), 12A (invite reward hidden while paid Pro is off, invites still work;
"Block Distractions" rows renamed "Workout Focus" with its real on/off; UI test 22, persona logic checks).
1A-10A: not started in this thread.
