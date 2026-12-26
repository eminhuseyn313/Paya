# Notifications that fit what you're doing (Backlog NC, Dec 26)

Emin's picks: claude.ai/artifact/MC4fkvY7Gw2CWGMtgkP2WY. Code: Paya/NotificationContext.swift, Paya/NotificationEvents.swift.
NOT COMPILED here (no Swift compiler). Nothing removed.

## What iOS allows
A planned notification can't look at the phone when it fires. Paya re-checks planned ones every time it wakes
(app open, new steps / sleep / workout in Apple Health, hourly background refresh). One due in the next 15 min while
you sleep, train or drive moves 15 min later. Between wakes nothing is re-checked.

## The 30 picks
- X1 A shared check: asleep, in a workout (Paya, Watch, or 10+ min run/ride the phone feels), driving → waits. Medicine waits only for sleep and driving.
- X2 A held: when the reason ends, held medicine all comes, then ONE other (the most important). Held over 6 h is dropped.
- X3 A daily 6: medicine, rest-timer cues and the alarm not counted; a less important planned one gives way.
- 1 A Qalx və gəz: plans only 15 min ahead, 1 nudge; phone motion + Watch stand hour + workouts count as moving. Walking/driving/workout/sleep = no nudge.
- 2 A steps 5k/10k/15k: waits during a walk or workout.
- 3 A Zaldasan: not if a workout started or done today (any app). Arriving also takes back today's training reminder.
- 4 B dirty air: only while walking/running outside; otherwise held up to 6 h.
- 5 A Bu gün: məşq: planned day by day (4 days); not on a day you trained (any app), are training, or reached the gym.
- 6 A fuel: not if food logged in the 2 h before it, or you trained.
- 7 A rest over: phone silent when the Watch app is open (Watch taps already).
- 8 A Still resting: Watch sends "set started" after 2 moving reps; phone drops the nudge.
- 9 A refuel: taken back once 10+ g protein is logged after the workout.
- 10 A yüngül gün: only on a training day, 1 h before your usual workout start.
- 11 A recovery: its line is inside the morning notification (it was inbox-only before, no push).
- 12 A morning: "Bu gün" + Morning Brief + consultant feedback → one "Sabahın xeyir" 10 min after you wake (usual wake + 60 min until Health has today's sleep; consultant time / 08:00 without sleep data). Each part's own switch still decides.
- 13 A week: one Sunday 18:30 "Həftən hazırdır"; weekly digest and consultant week stay in the app.
- 14 A month: the 1st, 20 min after you wake (usual wake + 60 min until known).
- 15 A supplements: training day → 30 min after the workout (20:00 until it happens); rest day → after-workout ones don't count.
- 16 A water: after a workout or 10+ min walk if under 40 %; the 15:00 one only on days with neither.
- 17 A protein: 30 min before your usual dinner (food log), 18:30 until known.
- 18 A weigh-in: 15 min after you wake; a weight in Apple Health from any scale/app counts.
- 19 A eye breaks: taken back while walking, training or driving; eye-drop times unchanged.
- 20 A morning light: 30 min after you wake; not if the Watch counted 5+ min of daylight.
- 21 A dose: a time inside your usual sleep moves to your wake time; never dropped; driving moves it 15 min.
- 22 A old medicine reminder: same morning time as doses (wake + 15), follow-up 30 min later.
- 23 A refill: 19:30 instead of 10:00. Paya doesn't know where home is, so "at home" = evening.
- 24 B important ×3: repeats inside your sleep come at wake (+10/20/30 min).
- 25 B illness: as soon as found, held during sleep.
- 26 A breathing (Watch): not after 300+ steps, a workout or driving in the last 30 min.
- 27 A alarm: today's rings dropped once you're up (Health wake or walking since the window start). Planned day by day, 3 days.

## New permission
Apple Health asks once more for "Stand hours" (Watch).

## Test (after build)
1. Turn on "Qalx və gəz". Sit 60+ min, then walk 5 min with the phone: no nudge while walking.
2. Do a Paya workout on a training day: no "Bu gün: …" that evening; supplements nudge ~30 min after.
3. Next morning: one "Sabahın xeyir", not three.
4. Sunday 18:30: one "Həftən hazırdır".
5. Start a workout 30 min before a planned reminder: it comes after you finish, alone.
