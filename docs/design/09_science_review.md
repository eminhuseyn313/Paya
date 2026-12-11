# 09 Science and honesty review (code read, not run; no screens seen yet)

Scope: Sleep score, Effort (Strain), Stress, Recovery (Readiness), Training load (ACWR). Not medical advice. Uncertainty is stated where it exists.

## Top findings (fix first)
1. **HRV is SDNN, not rMSSD.** `HealthKitManager` reads `heartRateVariabilitySDNN`. Apple Watch gives sparse, mostly-at-rest samples. SDNN is fine for "vs your own normal", not for absolute "good/bad" or comparing with Whoop/Oura (rMSSD, overnight). Never show an HRV number with a colour judging it alone. (Shaffer & Ginsberg 2017; Task Force 1996.)
2. **Baseline is too thin.** `BiometricStore.baseline` accepts 3 samples over 14 days. Stress and z-scores swing wildly at n=3-6. Literature on HRV-guided training uses 7+ days (Plews 2013, Buchheit 2014 use 7-day rolling means, because single-day HRV is noisy, CV often 10-20%).
3. **Stress is not stress.** It is autonomic strain (HRV down, RHR up). Caffeine, alcohol, illness, hard training and poor sleep move it just as much. "High stress" colour-coded orange reads as a psychological claim.
4. **ACWR "danger / 2-4x injury risk" text is overclaimed.** Gabbett 2016 reported association (spike >1.5 with higher injury rates in team sport). Impellizzeri et al. 2020 and Lolli et al. 2019 criticise ACWR (mathematical coupling, weak causality). Windt & Gabbett 2019 is the uncoupled variant, but still not causal. 

## 1. Sleep score
Current (`SleepScoreCard`, `TodayRingsHero`; the two copies must be merged into one function): 60 x min(1, hours/8) + 20 x min(1, deep%/15%) + 20 x min(1, REM%/22%). Without stages: duration only.

**Evidence in brief:** NSF/AASM say 7-9 h (8 h = 100% is arbitrary; ReadinessEngine already uses 7-9 h, so align). Deep ~13-23%, REM ~20-25% (Ohayon 2004), deep falls with age. Apple Watch 4-stage accuracy is only moderate vs polysomnography (Chinoy 2021), so stage penalties must be small.

**Corrected definition:**
- Duration 80%: 7.0-9.0 h = 100%; below 7 h scales linearly (6 h = 75, 5 h = 50, floor 0); above 9 h tapers 10 points per hour (not a punishment for athletes in heavy training).
- Stages 20% total (no consistency term yet), only if both stages present AND total >= 4 h: deep 10% (full marks at >= 13% of sleep time, partial credit linear to 0 at 5%), REM 10% (full at >= 18%, zero at 8%). Wide "normal" ranges; no age claim.
- Never show 100% for a score from duration alone: cap at 90 and caption "Based on sleep time only".
- Display: whole number out of 100 (drop the "%" sign on the score; it is not a percentage of anything).

**Bands and colours:** 85-100 "Great" positive green; 70-84 "Good" teal (recovery); 50-69 "Fair" amber; under 50 "Short" blue-violet (hydration/ai). Do not use red for sleep (no harm claim). Avoid the current 80/60 cut-offs with a 3-colour mix that makes a 7.5 h night "amber".
**Label:** "Sleep score" ; caption "7h 20m". Footnote: "Estimate from Apple Watch sleep stages. Stages are approximate. Not medical."
**Tips (fix wording):** score >=85 "Slept well. Train as planned." (remove "ready for a hard session"; sleep alone does not license hard training). Under 50: "Short night. Consider a lighter session and an earlier night." Never "lighter training" as an instruction, only "consider".

## 2. Effort (Strain) and the "Aim for X-Y" range
Current: sets x3 (cap 60) + active energy / 14-day mean x25 (cap 40). Range from Recovery: >=70 -> 55-85; 45-69 -> 35-65; <45 -> 10-35.

- Active energy vs 14-day mean: a rest week then one hobby walk inflates the score; first 14 days default 600 kcal is a made-up baseline.
- Range keyed ONLY to recovery ignores 7-day load. ACWR/monotony would be the safe brake (Foster 1998 monotony/strain).

**Corrected definition:**
- Rename "Effort (estimate)". Scale 0-100 stays, defined as "share of your usual daily training load" (today's load / your 28-day average day on training days x 50, capped 100). Needs 7 days of data; before that show "Building your baseline" and no range.
- Range, safe version: Recovery >=67 "Normal day: 40-70"; 34-66 "Easy-moderate: 25-55"; under 34 "Light: 0-30". Cap top at 70 always. Add rule: if ACWR > 1.3, drop one band.
- Show range as words first: "Aim for moderate". Numbers secondary.
- Colours: use one neutral energy orange for the ring regardless of value (high effort is not "bad"; low is not "good"). Only the guidance chip is coloured. Inside the range = green; above range = amber with "Above today's plan"; never red.
- Label text: "Effort so far" / "Aim for 40-70" / footnote "Paya's own estimate from sets and activity. Not a medical measure."
- Decision titles: "Train hard / light / Rest day" -> "Push day / Steady day / Easy day". Never instruct rest; say "Easy day suggested". A user with symptoms should be told to use judgment.

## 3. Stress
Current: 40 - 18 zHRV + 12 zRHR (clamped 0-100); <35 Low, <65 Medium, else High; green/amber/orange.
Validity: single-day SDNN CV 10-20%; one z of 1 moves score 18 points, so day-to-day noise alone changes the band. RHR z with tiny SD (RHR varies 2-3 bpm) explodes z. Baseline n=3 is nearly meaningless. 

**Corrected:**
- Rename "Body stress (estimate)" or "Strain on your body". Do not claim "stress".
- Require >= 7 valid HRV days in the last 14 before showing any number; before that "Needs 7 days of watch data (4 so far)".
- Use 7-day rolling baseline mean and SD with SD floor (HRV: >= 5% of mean; RHR: >= 2 bpm). Clamp z to +-2.5. Use 3-day smoothing (today + 2 prior) for the displayed value.
- Bands (score as now): 0-34 "Calm" teal; 35-64 "Normal" neutral/amber-soft; 65-100 "Elevated" amber (not orange-red). No red. Wording avoids "High stress".
- Footnote: "Compares today's heart rate variability and resting heart rate with your own recent normal. Sleep, illness, alcohol and hard training also change it. An estimate, not a medical measure."
- Single-day high: do not add advice beyond "Take it easy, breathe, sleep well". No diagnosis words (anxiety, burnout, overtraining).

## 4. Recovery (Readiness) bands
Own-baseline z-score method is sound; weights are guesses (file says so). Show ring dashed with "Early estimate" when baseline < 7 days.
**Bands (keep 4 bands; fix words):** 80-100 "Primed" -> "Ready" green (positive 4AE68A); 60-79 "Steady" -> "Good" teal; 40-59 "Go easier" -> "Take it easier" amber; 0-39 "Recovery day" -> "Low recovery" soft red-orange. Not pure red (DC2626 means danger/medical). Avoid "Recover" as an order.
Short label: "Recovery 72 - Good". Footnote: "Estimate from your heart rate variability, resting heart rate, sleep and how you feel, compared with your own normal."

## 5. Training load (ACWR)
Gabbett 2016: 0.8-1.3 lowest injury risk in team sport; >1.5 about 2-4x risk in some cohorts. Counter-evidence: Impellizzeri 2020, Lolli 2019, Wang 2020 (limited predictive value). Data is cricket/rugby/AFL, not recreational lifters. Needs 28 days; app requires 3 weeks. Reasonable.

**Bands (display):** under 0.8 "Light" blue; 0.8-1.3 "Steady" green (call it "Steady", not "sweet spot" or "optimal"); 1.3-1.5 "Building fast" amber; over 1.5 "Big jump" amber-orange. Remove "danger" and red. Lower red threshold <0.5 (currently critical red for undertraining) is wrong: low load is not a risk; show blue.
Text: "Your last 7 days vs your 4-week average. About 0.8-1.3 is a steady build for most people. Big jumps are linked to more injuries in studies of team sports; it is not a prediction for you." Replace "Reduce this week's volume by 30-40% immediately" with "Consider a lighter week."

## Medical-claim softening (global)
- Banned: "danger", "safe", "injury risk 2-4x", "optimal", "high stress", "diagnose", "overtraining", "burnout", "immediately".
- Allowed: "estimate", "compared with your normal", "may", "consider", "linked to".
- Every score card: one-line footnote "Estimate, not medical." at 13pt, textSecondary (white 70%) not tertiary, because the disclaimer must be readable.
- Never lead with a negative number; show "Sleep 5h 40m" with a neutral caption, not "-1h 20m debt".
- Colour: no red for any wellness metric except an explicit user-entered symptom. Never use colour alone (add word + icon; Pulse.ai 4.5:1 text contrast is borderline on tint, use white text and colour only the ring/dot).

## Colour tokens
Green 4AE68A good; teal 3DD6C8 recovery/calm; amber FFB547 take care; blue 4A9BFF low; violet 8B7BF7 sleep ring; orange FF6B3D effort ring. Red FF5A5A only for errors/symptoms.

## Key references (from memory; verify before quoting in-app)
Watson 2015 AASM/SRS; Hirshkowitz 2015 NSF; Ohayon 2004 sleep stages; Chinoy 2021 wearable validation; Foster 2001 session-RPE; Banister 1991 TRIMP; Gabbett 2016 and Windt & Gabbett 2019 ACWR; Impellizzeri 2020 and Lolli 2019 ACWR critiques; Plews 2013 and Buchheit 2014 HRV monitoring; Shaffer & Ginsberg 2017 HRV metrics; Manresa-Rocamora 2021 HRV-guided training.

Safety of range: top 85 on a go day is near-max and the scale is arbitrary; HRV-guided trials show benefit mainly from fewer hard days when suppressed, not more when high. Weights in Stress are invented; HRV is a proxy of parasympathetic activity, not mental stress.
