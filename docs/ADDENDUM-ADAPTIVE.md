## 10. Addendum: adaptive layer (20 Dec 2026)

Build on top of sections 1–9. Canvas pages 'Adaptiv: qaydalar' and 'Adaptiv: 3 istifadəçi' show it: https://claude.ai/artifact/BjhCp6wfKaM8iZoZKXMisT

### 10.1 Parts to build
| Part | Spec |
|---|---|
| ProfileStore | Goal, experience, schedule, equipment, condition tracking, data sources, food logging level. Filled by setup, editable in Profil. |
| BehaviourLog | On-device events: card shown/opened/dismissed, quick-log taps, workout start/finish times, logging times. 90-day window. |
| LearnedRule | {observation, evidence count, change, created, undone}. Shown in 'Paya səni necə tanıyır'; max one new visible rule a week. |
| AdaptiveComposer | Input: profile, DailySummary, TodayCall, time, behaviour. Output: ordered slot list for Bu gün, each with a 'why' string. Pure function, unit-tested with the 3 personas. |
| Copy variants | String Catalog keys with beginner / intermediate / advanced variants for the call, set targets and progress lines. |
| Setup flow | 6 screens, every one skippable; writes ProfileStore; ends on the plan summary. |
| Debug persona switch | Settings › Developer: switch between Emin, Nigar and Murad fixtures, to test each layout on one phone. |

### 10.2 First-run setup (6 screens, each skippable, progress bar, 'Keç' top right)
1. Goal: Güclənmək / Əzələ yığmaq / Arıqlamaq / Sağlam və aktiv qalmaq.
2. Experience: Yeni başlayıram / 1–3 il / 3 ildən çox.
3. Days (7 day chips) and minutes (30/45/60/90); shows resulting split.
4. Where: Zalda / Evdə dambbellarla / Evdə avadanlıqsız; pain or flare: Yoxdur / Var, izləmək istəyirəm.
5. Data: Apple Health toggle, Fitbit toggle, food logging Hər gün / Bəzən / Xeyr; privacy line.
6. Plan summary (program, targets, how today's call works) and 'Paya öyrənir' bar; button Başla.

### 10.3 Profile signals
| Signal | Source | Changes |
|---|---|---|
| Goal | First-run screen 1; editable in Profil | Which 3 status rows show; targets; how the daily call is worded |
| Experience | Screen 2; Paya may suggest a level-up after 8 steady weeks (asks, never assumes) | Workout size, exercise choice, how much is explained, which numbers show |
| Days and minutes | Screen 3 | Program split, session length, reminder days |
| Where and equipment | Screen 4 | Exercise choice |
| Pain / flare tracking | Screen 4, opt-in | Flare reasons in today's call; pain input on Sağlamlıq; hidden if off |
| Data sources | Screen 5 and Cihazlar | Which cards exist at all; what the daily call can use |
| Food logging level | Screen 5 (Hər gün / Bəzən / Xeyr) | Daily = targets and weekly check-in; Bəzən = protein only; Xeyr = no food cards |
| Time and weekday | Clock | Order of cards on Bu gün |
| Today's state | TodayCall | Verdict and Light/Full workout |
| Behaviour | On-device event log: opens, taps, dismissals, completions, logging times | Card order, quick-log order, reminder times |

### 10.4 Bu gün slots (AdaptiveComposer output, in this order)
| Slot | Rule | Emin | Nigar | Murad |
|---|---|---|---|---|
| 1 · Today's call | Always first. Uses only connected data; without a watch it uses days since last workout, check-in and load. | Yüngül gün: flare risk + heavy yesterday | Məşq günü: 3 days since last session, good check-in | Normal gün: sleep fine, cut mode keeps weights |
| 2 · Three status rows | Chosen by goal from data the user actually has. | Sleep, protein, steps | None yet → 'İlk 4 həftən' progress | Calories left, protein, weight trend |
| 3 · Teaching card | Beginners only, first 8 weeks, one per day, about today's exercises. | Hidden | 'Bu gün öyrən · 1 dəq' | Hidden |
| 4 · Quick log | Ordered by use in the last 14 days; unused for 14 days moves under 'Daha çox'. | Yemək, Su, Çəki, Hiss | Hiss, Çəki, Daha çox | Yemək, Çəki, Su, Hiss |
| 5 · Weekly check-in | Goal is cut or gain and food logged ≥ 4 days; shows on the check-in day. | Hidden (weekly sheet instead) | Hidden | Target 2 150 → 2 100 kcal |
| 6 · Data invite | A missing source that would improve the call. Max once a week; stops after 2 dismissals. | None | Connect a watch | None |
| 7 · Week strip | Always last; counts the user's own plan. | 3 / 3 məşq | 0 / 2 məşq | 2 / 4 məşq |

### 10.5 Time of day
| Time | Part | Leads with |
|---|---|---|
| 05:00–11:00 | Morning | Check-in prompt if not done; today's call; workout button |
| 11:00–17:00 | Day | Today's call; what's left today (protein, steps); workout button if not trained |
| 17:00–22:00 | Evening | If trained: what's left to eat; if not: short or light option; Sunday: Həftən first |
| 22:00–05:00 | Night | One wind-down line and tomorrow's plan; nothing new to act on |

### 10.6 Copy by experience (String Catalog variants)
| Line | Beginner | 1–3 years | 3+ years |
|---|---|---|---|
| Today's call | Bu gün yüngül məşq et. Bədənin dünəndən yorğundur. | Yüngül gün: çəkilər 20% az. | Yüngül gün: yük adi həftənin 2 qatı, alovlanma riski yüksək. |
| Set target | 2 × 10 · son 2 təkrar çətin olsun | 3 × 8 · 60 kg | 3 × 6 · 80 kg · 2 təkrar ehtiyatla |
| Progress | Bu ay 8 məşq etdin. | Bench bu ay +5 kg. | Bench təxmini maks.: 105 → 110 kg. |
| Missed day | Növbəti məşq sabahdır. | Plan bir gün sürüşdü. | Həftə: 2 / 3. Bazar günü əlavə et? |

### 10.7 Lifecycle
| When | What happens |
|---|---|
| Day 0 | 6-question setup, every screen skippable; plan and targets from answers. |
| Days 1–7 | 'Paya öyrənir' badge; only cards with real data; no patterns; defaults from setup. |
| Weeks 2–4 | Own baselines ready; vitals compared to your normal; food targets recalibrate weekly. |
| Month 2+ | Kəşflər unlock when a finding passes the bar; program progression; Paya may suggest a new experience level. |

### 10.8 Learning rules
1. Infer a habit only after it repeats (for example 6 of the last 8 workouts).
2. Change at most one visible thing a week, and say so in one line on Bu gün and in 'Paya səni necə tanıyır'.
3. Every adaptive card has a one-line 'Niyə bunu görürəm'.
4. Every learned change can be undone; 'Hamısını sıfırla' resets all.
5. Never adapt away safety: flare and pain reasons, stale-data warnings and the outlier check always show.
6. No guilt: missed days are grey, never red; a broken streak is not announced.
7. Learning happens on the phone. AI sees only what the preview shows, and only when the user turns it on.
8. With missing data, show less, not empty cards: no 'Data toplanır' walls.

### 10.9 Məşq by profile
- Beginner: 4–5 machine/basic exercises, 2 sets, weight given as 'start with X kg', video tag on each row, one 'how to choose weight' card.
- Cutting (goal Arıqlamaq): keep heavy-set weights, −1 set on accessories, card 'Kəsir rejimi' with one sentence.
- Advanced (Emin): as section 3.5, Light/Full from today's call.

### 10.10 'Paya səni necə tanıyır' (Profil sheet)
List of LearnedRules: observation, evidence ('Son 8 məşqin 6-sı 19:00-dan sonra'), the change in orange, 'Geri qaytar'. Below: goal, experience, flare tracking rows (editable). Button 'Hamısını sıfırla'.

### 10.11 Test with the debug persona switch
1. Nigar at 08:10: Bu gün shows Məşq günü, first-4-weeks card, lesson, 3 quick-log tiles, watch invite; no food cards.
2. Murad at 13:30: calories, protein and weight rows; weekly target card; quick log starts with Yemək.
3. Emin at 21:02: matches section 3.1.
4. Dismiss the watch invite twice: it never returns.
5. Undo a learned rule: the old order comes back at once.
