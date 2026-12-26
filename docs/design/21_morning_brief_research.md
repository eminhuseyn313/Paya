# 21. Morning Brief: research

Written for the owner. Plain words. Short.
The brief is for ALL customers. The owner's own story (a Fitbit Air band, Paya on the phone) is one use case.

## What I looked at
Whoop, Oura, Garmin Morning Report, Fitbit / Google Health Readiness, Athlytic, Gentler Streak, Apple Fitness and Health, Strava, Hevy, Strong, Fitbod, JEFIT. Also Apple's own notes on HealthKit background delivery and notifications.

Honest limit: search gave me articles, Apple forum threads and App Store pages. It did NOT give me Reddit threads. Bevel returned nothing useful. What people say below comes from reviews and articles, not from a survey I ran.

## What the best apps do in the morning
| App | The morning moment | What to copy | What to avoid |
|---|---|---|---|
| Whoop | One recovery score, calculated each morning after sleep. Separate sleep score. | One clear "what to do today" idea. | A score that swings and has no words. |
| Oura | Three scores (Sleep, Readiness, Activity). Appears once the ring has synced a finished sleep. | Calm, gentle words after a bad night. Detail is under the summary. | Three numbers at once. |
| Garmin Morning Report | A screen on the watch. Sleep, recovery, weather, the day's planned workout. The user picks what is in it. | Bundling "sleep + how today looks + what is planned" in ONE place. | Needs a watch; shows many items. |
| Fitbit / Google Health | A Readiness card and a Readiness notification. | The idea of "ready when sleep is in". | Users call the notification annoying and cannot find how to turn it off. Scores differed a lot from Whoop and Oura on the same nights. |
| Athlytic | HRV and resting heart rate turned into advice. | Plain advice from data the person already has. | Features locked behind a subscription is the main complaint. |
| Gentler Streak | Rest-first. "Some days you are ill, tired or on holiday." | Kind wording. Rest is part of the plan. | Streaks that punish a missed day. |
| Apple Fitness / Health | Rings and Summary. No morning report. | Quiet rows, one big thing first. | Rings that push you to move when you are sick. |
| Hevy / Strong | Strong logging, PR tracking, clear volume and e1RM charts. | Simple charts, PRs as a timeline. | Charts "show data but not insight" (one review of Hevy). |
| Fitbod | Tells you what to do, tracks muscle recovery. | A coach voice that says what to do next. | Paid only. |
| JEFIT | Per-muscle analysis, one combined progress score (strength, volume, balance, consistency). | Muscle balance next to strength. | One mixed score nobody can explain. |
| Strava | Weekly, monthly progress, kudos. | Progress over weeks. | Social pressure. |

## What people say they want
- A short answer to "how did I sleep and what should I do today", not a dashboard.
- Advice tied to their OWN normal, not a global number.
- Rest is allowed. Illness, holiday, shift work are normal.
- To see real progress over weeks, not only today.

## What annoys people
- Too many notifications. Several articles say people turn all notifications off, or put the watch in a drawer.
- Guilt: "streak ends today", red marks, "you failed".
- Scores that confuse. Different apps give different scores for the same night. Some users ignore the score and read the raw data.
- Readiness popups they cannot switch off.
- Features hidden behind a subscription after the person started to rely on them.

## Notification best practice (what I found and decided)
- Apple: use the Time Sensitive level only for things that matter right now. It can break through a Focus. A morning brief does not. So Paya does NOT use Time Sensitive for it.
- Apple: a Focus can delay the banner. The notification is still there when the person looks. That is a good fit: with Sleep Focus on, the brief shows up when the person picks up the phone and the Focus ends.
- Vendor guidance (OneSignal, Braze): when in doubt, use Active or Passive. I use Active, no sound.
- Ask for notification permission only when the person turns the feature on. Not at launch.
- Never put health numbers on the lock screen. Anyone can read a lock screen.

## iOS technical facts I must respect
1. **Background delivery needs an entitlement.** `com.apple.developer.healthkit.background-delivery` is already in `Paya/Paya.entitlements`. In Xcode, HealthKit > Background Delivery must also be ticked, so the provisioning profile has it. (The Xcode tick cannot be done from here.)
2. **The frequency is a ceiling, not a promise.** Apple's doc: the system wakes the app at most once per period. Some types are capped at hourly. Apple's DTS answer in a forum thread: an hourly cap applies to some types even with `.immediate`. I found no Apple table for sleepAnalysis. So: treat delivery as "when iOS allows", possibly late, sometimes missed.
3. **Wearables write to Apple Health only after their own app syncs.** Apple Watch syncs to the iPhone by itself. A Fitbit Air, Oura, Whoop or Garmin writes to Apple Health through its own app (for Fitbit: the Google Health app). That app must run and sync first. Paya cannot make it sync.
4. **Sleep data arrives late, sometimes minutes later.** A developer building a "good morning" feature reported sleep reaching HealthKit many minutes, sometimes longer, after waking. No Apple answer in that thread.
5. **Force-quit stops background wake-ups.** Developers report observers do not fire for an app the user has force-quit. Opening Paya again fixes it. So Paya ALSO checks every time the app becomes active.
6. **There is no API for "the phone was unlocked" or "the alarm was dismissed".** Only while Paya is running can it see protected data becoming available or the app becoming active. So Paya cannot detect the moment of waking, or the moment of picking up the phone.
7. **Local notifications are enough.** No server, no push. A local notification can be scheduled when the observer wakes the app.
8. **Live Activities** are for things in progress (a workout). A morning brief is not in progress. Not used.

## Decisions
1. **The brief is ready when sleep data lands in Apple Health, not at the moment of waking.** Paya works out the wake time from the END of the main sleep, and the brief becomes available when that data arrives. The wake time can be earlier than the moment the brief appears. This is said honestly in the app ("Ready when your sleep reaches Apple Health").
2. **Two doors, same logic.** (a) Background: HKObserverQuery wakes Paya, which may schedule one local notification. (b) Foreground: every time Paya becomes active it runs the same check, and the Home hero shows.
3. **One notification a day at most.** Active level, no sound, no numbers. Text: "Your morning brief is ready." Tap opens the Morning Brief.
4. **The notification respects the person.** Earliest time (default 06:30), optional quiet hours, "any time" for shift workers. If Paya was already opened after waking, or the brief was already seen, no notification.
5. **Wait for the data to settle.** If the last sleep sample ended less than 30 minutes ago, wait (still writing). If the main sleep is under 3 hours and woke under 2 hours ago, wait too (a half-synced night). After that, show what we have.
6. **The main sleep is the longest session in the last 20 hours.** Sessions are split by a gap over 60 minutes. Naps under 90 minutes are ignored unless nothing else exists. A nap-only day gets a quiet card and NO notification. No fixed clock is assumed, so shift workers and night owls work.
7. **No score from 0 to 100.** Words: "Good to push", "Steady day", "Take it easier". Not red. Not guilt. Rest is a valid plan.
8. **AI is optional.** The expert panel uses AI only when the person allowed it (existing consent, quota, send sheet). Otherwise the private on-phone panel. The brief never needs an account.
9. **My journey in the Train tab.** One screen that answers "am I growing?": strength per main lift (estimated one-rep max, warm-ups left out), weekly sets per muscle against a target range, PRs, weeks trained with a kind streak, body weight trend, milestones, and one coach line. Existing cards are reused (muscle map, PR timeline, muscle balance). Only the missing parts are new.
10. **Opt in.** The switch is OFF by default. The notification permission is asked only when the switch is turned on.

## What is NOT possible (say it plainly to customers)
- Paya cannot wake up the exact second you wake up.
- Paya cannot know when you pick up the phone. With Sleep Focus, iOS holds the banner until then. That is the closest thing.
- If your band's app has not synced, there is nothing to read yet. The Home screen then shows no brief, and the normal card stays.

## Sources
- Whoop recovery: https://www.whoop.com/ae/en/recovery/
- Oura sleep and readiness via automation (sync-triggered): https://ifttt.com/applets/ZmvUV4MS-receive-oura-sleep-summary-after-each-sleep
- DC Rainmaker, Fitbit Readiness compared with Oura and Whoop: https://dcrainmaker.com/2021/11/fitbit-readiness-review.html
- Garmin Morning Report: https://the5krunner.com/2022/06/28/garmin-morning-report/ and https://techradar.com/opinion/garmins-morning-report-has-changed-my-training-plan-forever
- Garmin Training Readiness manual: https://www8.garmin.com/manuals/webhelp/GUID-C144B465-A0C8-4FE9-AFE6-41A3FE3F1D9A/EN-GB/GUID-C21BE0C8-A08E-4DA1-B6C6-2E0E2DDDB372.html
- Fitbit readiness notification complaint: https://community.fitbit.com/t5/Get-Moving/How-do-you-turn-off-the-quot-Readiness-quot-notification-feature-on-the/td-p/5747356
- Guilt and notifications: https://www.androidcentral.com/wearables/im-sick-of-fitness-watches-guilting-me-into-poor-life-choices
- Streaks and engagement: https://the5krunner.com/2026/06/09/how-modern-fitness-apps-ruin-real-progress/
- Wearable burnout: https://www.thryve.health/blog/wearable-burnout-minimalist-tracking
- Gentler Streak: https://9to5mac.com/2022/02/17/gentler-streak-apple-watch-app/ and https://apps.apple.com/us/app/gentler-streak-workout-tracker/id1576857102
- Athlytic: https://apps.apple.com/dk/app/id1543571755
- Workout app comparisons (vendor-written, treat with care): https://www.jefit.com/blog/fitbod-vs-strong-vs-jefit-vs-hevy and https://repreturn.com/hevy-app-review/
- HealthKit background delivery, Apple doc: https://developer.apple.com/documentation/healthkit/hkhealthstore/enablebackgrounddelivery%28for:frequency:withcompletion:%29.md
- Apple forum, frequency of sleepAnalysis delivery: https://developer.apple.com/forums/thread/790004
- Apple forum, hourly cap and DTS answer: https://developer.apple.com/forums/thread/823699
- Apple forum, wake-up detection, delay, no delivery when not foreground: https://developer.apple.com/forums/thread/763329
- Apple forum, force-quit: https://developer.apple.com/forums/thread/803365
- Apple Human Interface Guidelines, managing notifications: https://developer.apple.com/design/human-interface-guidelines/managing-notifications.md
- Interruption levels and Focus: https://documentation.onesignal.com/docs/ios-focus-modes-and-interruption-levels
- The Google support page about Readiness could not be opened from here (network). Not used.
