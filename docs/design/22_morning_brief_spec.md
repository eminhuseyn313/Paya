# 22. Morning Brief and My Journey: spec and expert review

Written BEFORE the code (rule 3 in CLAUDE.md). Plain words. The code follows this file.
Status: built in code, NOT compiled, NOT seen on a phone. Logic tests pass on Linux (tools/morning_brief_test). Wired: Home hero, Morning Brief sheet, Settings rows, Train "My journey" (row + menu), launch + foreground checks.

## 1. The whole flow, from waking to Train

```
Sleep ends (band or watch writes sleep)   ->  band's own app syncs to Apple Health
   -> iOS may wake Paya (HealthKit background delivery)  [maybe late, maybe not at all]
   -> Paya finds the MAIN sleep, works out the wake time, checks the rules
   -> if allowed: ONE quiet local notification  "Your morning brief is ready."
   -> person picks up the phone (Sleep Focus ends and the banner shows) and taps
OR
   -> person opens Paya first  -> Home shows the Morning Brief hero at once
   -> taps "Open your brief"
   -> Morning Brief screen (sleep, how today will feel, what is coming up, food, experts, check-in)
   -> "Open today's plan" goes to the Train tab
   -> Train tab > "My journey" shows the longer story (weeks, not one morning)
```

Honest timing: the brief is ready when sleep data lands in Apple Health. It is not the instant of waking. Paya cannot see the alarm, the unlock or the pick-up.

## 2. Expert panel (UX, UI, CX). Challenge, then decide.

### UX (flow and effort)
Challenges:
1. "Another screen the person must open." Decision: the Home hero IS the entry. One button. No hunting.
2. "Too much in the brief." Decision: five blocks only, in the order of the person's question: How did I sleep? How will today feel? What is today? What should I eat? What should I do? Experts are one tap deeper (collapsed).
3. "Two cards compete on Home." Decision: while a brief is unseen, the hero REPLACES the consultant card. After it is seen, the normal consultant card returns.
4. "Apply / Keep my plan." Paya has no switch that changes today's plan by itself; it already lowers suggested weights a little on low-recovery days. So the brief gives advice and ONE button: "Open today's plan". No fake Apply button.
5. "Check-in is a chore." Decision: three one-tap buttons (Great / Okay / Tired). A longer check-in stays one tap further.
6. "What if there is no data?" Decision: the hero never shows without data. The screen, if opened by hand, says what is missing and what to do.

### UI (layout, type, contrast)
- Same dark glass cards (`pulseCard`). Tab colours: sleep and calm = teal (`Pulse.recovery`), the brief hero = violet (`Pulse.ai`) because the experts are the voice, food = amber, plan = orange (`Pulse.energy`).
- Text is 13 pt or bigger. Targets 44 pt or bigger. One hero button per screen (Home: "Open your brief". Brief: "Open today's plan" only if a session is planned, otherwise no hero button and the check-in is the action).
- No red anywhere. Amber only for "needs attention" (for example notifications are off).
- No 0 to 100 number. Words with an icon (colour is never the only signal).
- Sleep stages: one horizontal bar with a text list under it (minutes per stage). The bar has an accessibility label that reads the same list.
- Reduce Motion: no animation. VoiceOver: each card is one element with a full sentence.
- Lock screen: no numbers.

### CX (trust, honesty, money, feelings)
- Positive framing. A short night starts with the duration, then "a little shorter than your usual", then a kind suggestion. Never "bad sleep", never "you failed".
- Honest about timing, and about the band: "Ready when your sleep reaches Apple Health."
- Honest about AI: a status line says "AI feedback" or "Rule-based (private, offline)". Free people have 5 AI messages a month: the brief never spends one by itself. The brief is complete without AI.
- Privacy: the brief is built on the phone. Nothing leaves the phone unless the person taps the AI button and shares.
- Not medical: "Estimate, not medical. Your own doctor has the final say."
- Money: no feature in the brief is Pro-only. AI follows the existing allowance.
- Shift workers, travellers, new parents, nappers: no fixed clock. "Any time I wake up" switch.
- Guilt: no streak is shown in the brief. In My journey the streak is counted in weeks, and a missed week pauses it kindly (see section 7).

## 3. Screens

### 3.1 Home hero (only when a fresh, unseen brief exists)
- Violet glass card, eyebrow "MORNING BRIEF" (13 pt caps).
- Title: "Good morning" (before noon) or "Welcome back" (noon or later, for shift workers).
- Line: "You slept 7 h 20 min." (duration only. No score.)
- Hero button (52 pt, full width, violet fill): "Open your brief".
- Small line: "From Fitbit · synced 9 min ago" (source name) when known.
- Tapping anywhere opens the brief. Opening marks it seen.

### 3.2 Morning Brief screen (sheet, large)
Order, top to bottom:
1. **How you slept** (teal). Duration big. Times in bed. Compared with the person's own normal in words. Stage bar + list. Source row (existing `WristbandStatusRow`).
2. **How today is likely to feel** (violet). Word + icon + one sentence. Under it, **Do this today**: ONE line.
3. **Coming up today** (orange). Today's planned session (the session's focus, never "Session A"), one sentence adapted to recovery, deload note, and the button "Open today's plan". Rest day says so, kindly.
4. **Food focus** (amber). One line from the existing nutrition rule (protein, water, or a simple meal idea).
5. **Your experts** (violet). The existing consultant panel in a collapsed group: nutritionist, strength coach, sleep and recovery coach, wellness note (defers to the doctor), habit coach. AI through the existing send sheet, consent and AI allowance. Rule-based when AI is off.
6. **How do you feel?** Three buttons. One tap saves a check-in.
7. Footer: "Estimate, not medical. Your own doctor has the final say."

### 3.3 Train > My journey
Entry: a quiet row at the top of the Train menu and on the Plan and Coach sheet: "My journey" with the line "See how you are growing". It opens a full screen:
1. **Header line**: coach line in words ("You have trained 5 weeks in a row. Your bench press is up 8% in 8 weeks.").
2. **Next milestone** card (one hero: shows the next step and how far).
3. **Strength**: one row per main lift (up to 5): name, estimated one-rep max, change over 8 weeks as words ("up 8%", "holding steady"), tiny line chart with an accessible summary. Warm-ups are never counted.
4. **Muscles**: weekly sets per muscle against the target range, with a word per muscle (Building / In range / A lot / Room to add). Existing muscle map and muscle balance cards sit under it.
5. **Records**: the existing PR timeline.
6. **Consistency**: weeks trained, current run in weeks with kind wording, last 8 weeks as bars.
7. **Body weight**: trend over 8 weeks in words and a small line. Only shown if the person logs weight. Never leads with a negative number.
8. **Milestones**: reached ones as a calm list.
9. **Coach**: rule-based line always. The existing Gym roadmap card (with AI when allowed) sits at the end.

### 3.4 Settings > Daily health consultant > Morning brief
- Switch "Morning brief" (off by default). Turning it on asks for notification permission (only then).
- "Earliest time to notify me" (default 06:30).
- Switch "Any time I wake up (shift work)": ignores the earliest time.
- Switch "Quiet hours" with From and Until (default 22:00 to 06:30). Off by default.
- Honest line: "Paya only reads your sleep to find out when you woke up. Your band's app must sync to Apple Health first, so the brief can come a little after you wake."
- If notifications are blocked in iPhone Settings: amber line "Notifications are off for Paya. The brief still shows on Home." and a button "Open iPhone Settings".

## 4. Copy deck (English, then Azerbaijani draft; AZ is marked needs_review)

| Key (English) | Azerbaijani draft |
|---|---|
| Morning brief | Səhər xülasəsi |
| MORNING BRIEF | SƏHƏR XÜLASƏSİ |
| Your morning brief is ready. | Səhər xülasəniz hazırdır. |
| Good morning | Sabahınız xeyir |
| Welcome back | Xoş gördük |
| You slept %@. | %@ yatdınız. |
| Open your brief | Xülasəni aç |
| From %@ · synced %@ | %@ · sinxron: %@ |
| How you slept | Necə yatdınız |
| In bed %@ to %@ | Yataqda %@ – %@ |
| About %@ more than your usual | Adi vaxtınızdan təxminən %@ çox |
| About the same as your usual | Adi vaxtınıza yaxın |
| A little shorter than your usual, about %@ | Adi vaxtınızdan bir az qısa, təxminən %@ |
| Paya is learning your usual sleep. A few more nights and it can compare. | Paya adi yuxunuzu öyrənir. Bir neçə gecə sonra müqayisə edə biləcək. |
| No stage detail from this device. | Bu cihazdan mərhələ təfsilatı yoxdur. |
| %@ in %@ | %2$@ üçün %1$@ |
| How today is likely to feel | Bu gün özünüzü necə hiss edəcəksiniz |
| Good to push | Güc göstərmək üçün yaxşı gün |
| Your sleep and body signals look good against your own normal. A strong day for a harder session. | Yuxu və bədən siqnallarınız öz normanıza görə yaxşı görünür. Daha ağır məşq üçün güclü gündür. |
| A steady day | Sabit gün |
| Nothing stands out. Train and eat as planned. | Diqqət çəkən bir şey yoxdur. Planlaşdırdığınız kimi məşq edin və yeyin. |
| Take it a bit easier | Bir az yüngül keçin |
| Your body may want a gentler day. A lighter session or a walk is a good win. | Bədəniniz daha sakit gün istəyə bilər. Yüngül məşq və ya gəzinti yaxşı nəticədir. |
| Getting to know you | Sizi tanıyırıq |
| A few more nights of sleep data and Paya can say how today may feel. | Yuxu məlumatı bir neçə gecə də toplandıqda Paya bu günün necə olacağını deyə biləcək. |
| Do this today | Bu gün bunu edin |
| Coming up today | Bu gün nə var |
| Today: %@ | Bu gün: %@ |
| No session planned today. A walk or some mobility is a great use of the day. | Bu gün məşq planlaşdırılmayıb. Gəzinti və ya mobillik günü yaxşı keçirmək üçündür. |
| Lighter week: stay a few reps from failure today. | Yüngül həftə: bu gün gücün son həddinə çatmayın. |
| You look ready. Try to beat last time by one rep on your first main lift. | Hazır görünürsünüz. İlk əsas hərəkətdə ötən dəfədən bir təkrar çox etməyə çalışın. |
| Train as planned. Warm up well and stop each set one rep before failure. | Planlaşdırdığınız kimi məşq edin. Yaxşı qızının və hər setdə son təkrardan bir əvvəl dayanın. |
| Train light today: lighter weights, skip the hardest sets. Paya may lower your suggested weights a little. | Bu gün yüngül məşq edin: yüngül çəkilər, ən ağır setləri keçin. Paya təklif olunan çəkiləri bir az azalda bilər. |
| Open today's plan | Bugünkü plana bax |
| Food focus | Qida diqqəti |
| Your experts | Ekspertləriniz |
| How do you feel? | Özünüzü necə hiss edirsiniz? |
| Great | Əla |
| Okay | Normal |
| Tired | Yorğun |
| Saved. Thank you. | Yadda saxlandı. Təşəkkürlər. |
| More detail | Daha ətraflı |
| Your sleep has not arrived yet | Yuxu məlumatınız hələ gəlməyib |
| Open your band's app so it can sync to Apple Health. Then check again. | Bilərziyin tətbiqini açın ki, Apple Health ilə sinxron olsun. Sonra yenidən yoxlayın. |
| Your sleep is still arriving | Yuxu məlumatınız hələ gəlir |
| Give it a few minutes. Your band may still be sending the night. | Bir neçə dəqiqə gözləyin. Bilərzik gecəni hələ göndərə bilər. |
| A short rest | Qısa istirahət |
| Your night's sleep has not arrived. This was a short rest of %@. | Gecə yuxunuz gəlməyib. Bu, %@ qısa istirahət idi. |
| Check again | Yenidən yoxla |
| Connect your wristband | Bilərziyi qoşun |
| Earliest time to notify me | Bildiriş üçün ən erkən vaxt |
| Any time I wake up (shift work) | Nə vaxt oyansam (növbəli iş) |
| Quiet hours | Sakit saatlar |
| From | Başlanğıc |
| Until | Bitmə |
| Paya only reads your sleep to find out when you woke up. Your band's app must sync to Apple Health first, so the brief can come a little after you wake. | Paya yuxunuzu yalnız nə vaxt oyandığınızı bilmək üçün oxuyur. Bilərziyin tətbiqi əvvəlcə Apple Health ilə sinxron olmalıdır, ona görə xülasə oyandıqdan bir az sonra gələ bilər. |
| Notifications are off for Paya. The brief still shows on Home. | Paya üçün bildirişlər söndürülüb. Xülasə yenə Ana səhifədə görünür. |
| Open iPhone Settings | iPhone Ayarlarını aç |
| A short note when your sleep reaches Apple Health. Off by default. | Yuxunuz Apple Health-ə çatanda qısa qeyd. Susmaya görə söndürülüb. |
| Open Morning Brief | Səhər xülasəsini aç |

Journey copy is in section 7 and in the string file.

Lock screen text has NO numbers: title "Paya", body "Your morning brief is ready."

## 5. States

| State | Home | Brief screen | Notification |
|---|---|---|---|
| Switch off | Nothing new. Normal consultant card if it is on. | Not reachable from Home. | None. Pending one removed. |
| No data yet (nothing in the last 20 h) | No hero. | Opened by hand: "Your sleep has not arrived yet", Check again, Connect your wristband. | None |
| Still writing (last sample under 30 min ago) | No hero. | "Your sleep is still arriving". | None yet (waits for the next delivery) |
| Half a night (under 3 h asleep and woke under 2 h ago) | No hero. | Same as above. | None yet |
| Nap only (no sleep of 90 min or more) | No hero. | "A short rest" and the rest as usual. | None |
| Ready, unseen | Hero | Full | One, if the rules allow |
| Ready, seen | Normal consultant card, menu has "Open Morning Brief" | Full | None |
| Stale (woke over 20 h ago) | No hero | Full from the last night, labelled with the day | None (over 8 h) |
| Shift worker | Same. Title says "Welcome back" after noon | Same | "Any time" switch |
| No wristband | Brief works from iPhone sleep if it exists | "From your iPhone. A wristband adds stages." + Connect row | Same |
| AI off | Same | Panel is rule-based. Status "Rule-based (private, offline)" | Same |
| AI allowance used | Same | Calm box: "You used all AI messages this month" (existing text). Rule-based panel stays. | Same |
| Offline | Same (all built on the phone) | AI shows the real reason, panel stays rule-based | Same |
| Guest (no account) | Same | AI shows "AI needs a free Paya account" with Sign in. Brief is complete without it. | Same |
| Notifications blocked | Hero still shows | Same | None. Settings says why. |

## 6. Frequency rules (exact)
1. At most ONE brief notification per wake. Never within 18 hours of the last one.
2. Never before the earliest time (unless "Any time" is on). If the moment is earlier, it is delayed to the earliest time, but never more than 8 hours after waking.
3. Never inside quiet hours (if on). It is delayed to the end of quiet hours (same 8 hour limit).
4. No notification if the person already opened Paya while the brief was ready, or already opened the brief ("seen").
5. No notification for a nap-only day, or when the data is still settling.
6. A scheduled notification is removed the moment the app becomes active with a ready brief, or the brief is seen, or the switch is turned off.
7. Level: Active. No sound. No badge. Not Time Sensitive. Thread: `morning_brief`.
8. Permission is asked only when the Morning brief switch is turned on. Never at launch.
9. "Seen" and "notified" are remembered by the wake moment (not by a date name), so time zone changes cannot cause a repeat.

## 7. My journey: rules and words
- Strength: best estimated one-rep max per week (working sets only, warm-ups excluded, uses the shared load logic, so per-hand, assisted and bodyweight moves are right). Change = last 4 weeks against the 4 weeks before. Words: "up %lld%%", "holding steady", "a little lower (a good time to check sleep and food)" is NOT used. We say "holding steady" for -1% to +1% and "a bit lower, which can happen in a lighter week" for lower.
- Muscles: average weekly working sets over 4 weeks against the range in `VolumeLandmarkEngine`. Words: "Room to add", "Building", "In range", "A lot".
- Consistency: a week counts when at least one gym session happened (the same `GymWeek` definition). Run in weeks counts back from this week. If this week has no session yet, last week still counts (the week is not over). A single missed week PAUSES the run and shows "Welcome back. Your run restarts this week." Never "streak lost".
- Body weight: the average of the last 7 days against the average 4 weeks ago. The goal decides the words: for "build" any change is shown as "steady" or "up"; for "lean" as "down" or "steady". It never shows a bare negative number first.
- Milestones: sessions (1, 10, 25, 50, 100, 250), weeks in a row (2, 4, 8, 12, 26, 52), PR count (1, 5, 10, 25), and "first time you lifted X kg" is NOT built (needs per-lift thresholds). The next milestone shows the nearest one not reached.
- Coach line: rule-based, first match wins: PR this month, a lift that is up, a run of weeks, a muscle with room to add, a kind start line.

## 8. Multi-profile
- Every switch, time, "seen" and "notified" mark is saved per profile (same pattern as the consultant switches).
- Apple Health belongs to the phone, not to the profile. The brief for the active profile reads the same sleep. If two people share one phone and one Apple Health, both would see the same sleep. This is a known limit; the brief is only built for the ACTIVE profile and only if its own switch is on.
- A profile switch reloads the switches and re-runs the check. Pending notifications are cleared and rebuilt for the new profile.

## 9. What is not built and why (be honest)
- Apply / Keep my plan buttons: no plan-change logic exists for today (the app already lowers suggested weights by itself), so the brief gives advice and a button to open the plan.
- A custom notification sound or Time Sensitive: wrong for a morning note (Apple says do not).
- Wake detection from an alarm or unlock: iOS does not allow it.
- Live Activity: a brief is not "in progress".
