# Paya design plan (from the owner's reference screens)

Reference style: dark canvas, soft teal/colour glow, ONE big score ring per card, tinted cards
(green = stress/low, orange = strain, purple = sleep), small caps section labels, a "Virtual Coach"
chip with a one-line tip, heat-map goal grids, an "Ask your health anything" chat, a watch glance.
We borrow the PATTERNS only (no copied assets or names).

## New shared parts (build once, use everywhere)
1. ScoreRing: big % ring + label (Recovery, Readiness, Sleep, Strain, Week goal)
2. MetricCard: tinted background by metric colour, caps title, ring or big number, 2-3 side stats
3. CoachChip: "Virtual Coach" pill + one-sentence advice (uses existing AI coach)
4. HabitGrid: 6-month heat-map for each goal (workouts/week, protein, sleep, steps) + streak + best
5. Glow background per tab (we have the Pulse tokens already)

## Journey by journey
- Home: Readiness ring hero + Body-battery style bar, 3 MetricCards (Strain, Sleep, Stress), CoachChip,
  "Today's workout" card. One next action.
- Train: day card (done), week strip (done), muscle map (done), + "Strain today" ring + live HR zone
  card during workout + finish summary screen (PRs, volume vs last time, muscles hit) with Share.
- Nutrition: calorie + protein rings, meal timeline (done), budget protein (done), coach tip.
- Health: Sleep screen (score ring, coach, tonight's bedtime, sleep debt, stages), Stress screen
  (day chart, breakdown), Recovery (HRV, resting HR trends).
- Progress: week goal ring (done), PR hero (done), + HabitGrid goals page with streaks.
- Ask anything: AI chat over your last 7 days (exists as AI coach; give it a proper chat screen).
- Watch: glance with Sleep / Recovery / Strain rows + live rep coach (done).
- Onboarding + App Store screenshots in the same style.

## Proposals beyond the ask (owner to approve)
A. Strain score for training (0-100 from sets, HR, volume) with a recommended range per day.
B. Smart "Today" decision: Train hard / Train light / Rest, with the reason in one line.
C. Workout finish screen with a shareable card.
D. Goal HabitGrid for any habit.
E. Home-screen widget + Lock Screen widget for Readiness and today's workout.
