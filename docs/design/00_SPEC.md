# Paya redesign spec (merged from 01 benchmark, 02 UX audit, 03 product)

Rules (CLAUDE.md): one hero action per screen, text >= 13pt, targets >= 44pt, never lead with a negative number,
no jargon (no "Session A/B/C", no "Strain / Aim 40-60" without plain words), short simple wording. Code is NOT compiled here:
write conservative SwiftUI (<=10 children per ViewBuilder, exhaustive switches, declare @Environment(\.modelContext) on each struct that uses it).

Design language = PulseKit.swift (pulseCard, PulseCapsLabel, PulseScoreRing, PulseVitalTile, PulseTabGlow). Reuse it. One radius (24), colour = metric.

## Cross-tab fixes
1. All text >= 13pt (replace .pulse(size: 8..12) in your files). 2. All tap targets >= 44pt. 3. Rename jargon: Readiness/Recovery -> "Recovery";
Strain -> "Effort" with plain line "Aim for X-Y today"; no Session A/B/C. 4. Shorter scrolls: collapse or delete repeated blocks. 5. Empty states that say the next step.

## HOME (PulseDashboard.swift)
Order: greeting; HERO "Today" card = TodayRingsHero + ONE decision line; ONE primary action button directly under it
(Start <day name> / Resume / Log food if rest day); Coach card (cites a number or hidden; plus an "Ask Paya" button -> AskPayaView);
streak/week card (weekly streak, rest days allowed); tinted vital tiles (2x2); Stress card; "More" collapsed. Remove duplicated blocks
(vitals orbs, driver strip, health journey banner, watch pill, duplicate focus/insight in More). First open: rings show "No data yet" with ONE next step button.

## TRAIN (PulseTrainView.swift, TrainTodayParts.swift, LiveDock.swift)
Remove duplicate day picker OR week strip (keep week strip tappable as the picker). Hero = day card + big Start. Hide "Volume vs last" mid-workout unless positive.
In-workout (Hevy/Strong): rest timer auto-starts after a set with -15/+15 buttons, weight/reps prefilled from last time, Pause/Finish/counter >= 44pt.
Finish payoff screen: PRs first, then volume vs last time (never lead negative), muscles hit, share. Text >= 13pt.

## NUTRITION (PulseNutritionView.swift) and HEALTH (PulseHealthView.swift)
Nutrition: protein ring hero, one "Log food" primary button, recents + "Repeat yesterday", first-meal guidance when empty, energy/macros card kept.
Health: hero action = tonight's sleep / "Log how you feel"; order Sleep, Stress, Recovery; the 6 collapsibles stay collapsed with plain titles
(no "Volume & periodization", "Fatigue & recovery", "Conditions & risk" jargon); no repeat of Home's cards.

## PROGRESS (PulseProgressView.swift)
Cut to 3 panes (Overview, Strength, Body) with More menu for the rest. Overview = week goal ring + latest PR hero + Month recap + habit grid.
Merge the five PR cards into one list, five load cards into one plain "Training load" meter. Hide condition cards unless enabled.
Text >= 13pt, targets >= 44pt. "Month Wrapped" gets a story-style recap card with Share.
