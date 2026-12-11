# UI improvement backlog (from expert reviews + NOOP research)
Status: [x] done, [~] in progress (build 49/50), [ ] to do

## A. From owner screenshots (docs/design/12_screenshot_issues.md)
- [~] Progress S1-S11: calendar grid bug, weight chart axes and +72 kg, body map, red chips, English leaks
- [~] Health H1-H5, HE1-HE6: one decision per screen (hero vs flare), equal tiles, empty state hero
- [~] Nutrition/Diet D1-D3, N1-N10: 625% cap, no red on 0%, weekday labels, junk rows
- [~] Train T1-T7: calm adjustment card, history rows, A/B/C jargon, one hero colour
- [~] Tab bar covers content: bottom inset on every scroll screen
- [~] English leaking into Azerbaijani: audit + fix (tools/loc_audit.py)

## B. From expert panel (docs/design/06-11)
- [x] 13pt text floor, text-on-tint colours, no red for wellness (sweeps P2-P5)
- [ ] Dynamic Type AX2 check on every screen (needs simulator)
- [ ] "At most one amber per screen" rule enforcement
- [ ] Remove dead code: TodayRingsHero, StrainCard, RecentMealsCard, CelebrationParticles
- [ ] Add "Estimate, not medical." to HomeTodayHero and HealthTiles
- [ ] Wire ACWR into Home effort plan word
- [ ] Streak "life status" (travel/sick/rest) so streaks do not punish
- [ ] Period/cycle logging, recipe builder, Control Center widget, TipKit tips

## C. From NOOP research (docs/design/15_noop_research.md; ideas only, no code copied)
- [x] Variety this week card (Foster monotony)
- [~] Watch: silent haptic Intervals timer
- [~] Watch: Breathwork pre/post HRV result
- [~] Activity Cost: what each workout type costs next-day Recovery
- [ ] Sleep stages chart + browse past nights
- [ ] Smart alarm (light-sleep window)
- [ ] Inactivity nudge (off by default, quiet hours)
- [ ] Nutrition CSV import
- [ ] Progress range PDF report
- [ ] Step calibration
