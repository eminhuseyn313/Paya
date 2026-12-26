# Paya redesign: build brief (20 Dec 2026)

For Paya main development. Branch base: feature/health-tracking-and-ux-falxux. Build everything below in one pass, phases in order, then Emin tests with section 7.

Goal for every screen: each insight understandable by a customer at a glance, and compact.

## 0. Build order
1. **0 · Data** Dedupe workouts and meals; one DailySummary store; one TodayCall service; outlier guard on sets; String Catalog.
2. **1 · System** Tokens and the 8 components; replace every card style.
3. **2 · Bu gün** Home, Niyə belə, check-in, Həftən.
4. **3 · Məşq** Bu gün with Light/Full switch, Proqram, Tarixçə.
5. **4 · Qida** Summary, timeline, duplicate prompt, supplements.
6. **5 · Sağlamlıq** Sleep, vitals, body input, 5 rows, Cihazlar və xatırlatmalar.
7. **6 · İrəliləyiş** İcmal, Qüvvə, Yük, Kəşflər.
8. **7 · Clean-up** Delete old screens and routes; run the 6-task test.

## 1. Data fixes first (QA bug list)
| # | Pri | Bug | Where | Cause / fix |
|---|---|---|---|---|
| 1 | P1 | Duplicate workouts in the store | Calendar shows 13 ×6, 15 ×3, 17 ×2, 19 ×2, 20 ×3; month says 21 workouts over 10 active days | Import/sync saves the same session again. Dedupe by start time + routine, then recount everything |
| 2 | P1 | Workout counts disagree | 3/3 (Home, Məşq), 4 days (Həftəniz qısaca), 11 (weekly review, Yorğunluq), 17 (Məşq yükü), 38 and 79 (İrəliləyiş) | Follows from duplicates plus different time windows with no label |
| 3 | P1 | Duplicate meals | Egg scrambled 5 eggs and sausage at 15:04 and again at 21:04 | Same entry saved twice; add a duplicate prompt within 12 h |
| 4 | P1 | Protein and calories differ by screen | Home tile 41 g / 775 kcal; AI card 155 g; Qida 194 g / 2,351 kcal | Home tile sums only the 15:00 meals (454+165+96+60 = 775). One DailySummary for all |
| 5 | P1 | Steps differ | AI card 20k; Apple Health and Sağlamlıq 9,646 | AI card reads another day or source |
| 6 | P1 | Sleep differs | 100 score, 7h 47m, 7.5 saat, 7.8 saat; weekly avg 6.5 h while weekly goals say 7/7 nights 7+ | Different rounding and sources; weekly goal check uses another field |
| 7 | P1 | Five verdicts disagree | Sabit gün · İstirahət · Yumşaq gün · Asan gün (13% az) · Alovlanma yoxdur · 'Bu gün məşq planlaşdırılmayıb' while Məşq offers Full body A | Several engines; keep one TodayCall service |
| 8 | P1 | Impossible record | Rope Straight-Arm Pulldown 353 kg × 12 (≈494 kg) on 10 dek | Typo (35.3?) accepted; it also drives 'güc 27% artıb' and the 260 spike in Performans indeksi. Add an outlier guard |
| 9 | P1 | Today's plan is 24 exercises / 76 sets / ~190 min | Məşq tab | Generator merges A+B+C or duplicates; cap 8 exercises |
| 10 | P2 | Conflicting records | Cable Lateral Raise 25 kg × 12, 'Qüvvə rekordu 35.0 kg', 'Həcm rekordu 780 kg' | Three record types shown without labels; show best set only |
| 11 | P2 | Training load inflated | 'Dünən adi səviyyənin 328%-i', ratio 2.01, +66% vs 109% for the same week | Duplicates; recompute after dedupe |
| 12 | P2 | Fatigue contradicts itself | 'Yüksək 72/100' next to 'Yorğunluq sabitdir' | Copy picks the wrong branch |
| 13 | P2 | Load banner contradicts | 'Sabit məşq' banner over a 'Böyük sıçrayış' card | Banner reads 12 weeks, card reads 7 days |
| 14 | P2 | Stale device data message wrong | Vəziyyət təhlili: no device data for 2 days; Fitbit synced 21 h ago, iPhone 21 min ago | Check uses a different source flag |
| 15 | P2 | Wrong device named | 'Apple Watch · dəyiş' as sleep source; you wear Fitbit | Label hard-coded |
| 16 | P2 | Əlaqələr card 0/0 vs sheet 11 | İrəliləyiş › Qanunauyğunluqlar | Card reads before analysis finishes and never refreshes |
| 17 | P2 | Infinite spinners | Əlaqə qur, Zal beyni, Zal əlavələri | No timeout or empty state |
| 18 | P2 | Morning check-in greets 'Axşamın xeyir' at 21:03 | Səhər yoxlaması | Title fixed, greeting by clock |
| 19 | P2 | Meal sections don't match meal type | 'Günorta' holds 'Nahar'; 'Gecə' holds 'Nahar · 21:04' | Section by time, type by user pick |
| 20 | P2 | Vitamin counted as a meal | D3/K2 inside '13 yemək' | Supplements need their own list |
| 21 | P2 | Weekly review counts | '2 / 4 qeyd olunan gün' next to '7 gündən 4 gündə' | Two definitions |
| 22 | P2 | Roadmap numbers differ | 'Artan əsas hərəkətlər 3/8' vs '4/8' | Two cached versions |
| 23 | P2 | 'Bu gün bunu edin' says 'Gələn həftə...' | Həftəniz qısaca | Wrong template slot |
| 24 | P2 | Workout end time reads as duration | 'Təxminən 0:13 saatda bitəcək' (it means 00:13 tonight) | Show '~3 s 10 dəq' or a clock time with 'saat 00:13' |
| 25 | P3 | Week dots show dates on some days | Məşq week: day 1 shows 14, day 3 shows 16 | Unchecked state renders the date |
| 26 | P3 | Chart labels overlap | 8 həftəlik trend y-axis, Həftəlik ritm x-axis, intensity labels 'Bu...' | Fixed font size in narrow width |
| 27 | P3 | Nəbz bərpası header overlaps bars | İrəliləyiş › Puls | Header in chart frame |
| 28 | P3 | Popover overlaps card | Niyə belə over Yuxu balı | Use a sheet |
| 29 | P3 | Sheet close button moves | Hazır left (Apple Health, Əlaqələr) or right (others) | Mixed toolbar placement |
| 30 | P3 | AM/PM in Azerbaijani UI | 'Saat 8:30 AM' | Use 24-hour locale format |
| 31 | P3 | Generic sentence repeated | Same 'güclü qanunauyğunluqdur...' line under every pattern and 3× in 'Bu həftə nə sınamalı' | Template not filled per pattern |
| 32 | P3 | Meaningless pairs shown | Ətraf səs-küy × Barometrik təzyiq; Su qəbulu → Oynaq ağrısı | No filter for actionable pairs |
| 33 | P3 | English strings | Wrecked, Tight, Empty, Wired, Awful, Rough, OK, 4 items, 6 sets, 8 min, sets, See all 76, patterns discovered, 3 Strong, 17 sessions this week, Total, 8-week avg, steady, bpm, Felt, Avg TRIMP, 9w, Pick any two of 34 metrics, food names | Hard-coded strings; move to String Catalog |
| 34 | P3 | Notification badge 63 | Home bell | Old alerts never cleared |
| 35 | P1 | Calorie target differs | 3 100 kcal on Home and Qida rings; 2 815 on Kalori balansı (749 vs 464 left) | Two target fields; keep one in the profile |
| 36 | P1 | Food totals include the duplicates | 2 351 kcal / 194 g shown; without the repeated eggs and sausage it is 1 732 kcal / 154 g (the AI card's 155 g) | Dedupe meals before totals (bug 3) |
| 37 | P2 | Health screen gives its own verdict | Yuxu balı card: 'Plana uyğun məşq edin' under the İstirahət card; 'Bu günün hekayəsi' adds a flare forecast | Card copy reads its own engine; use TodayCall only |
| 38 | P2 | Three recovery scores | Bərpa 73 (coach card), Çiçəklənir 79 (Sağlamlıq), Bərpa ring with no number (Home) | Pick one recovery score, shown in Niyə belə only |
| 39 | P2 | Whey counted twice | Logged as food 'Əlavə · 21:04' and unchecked in the supplements list (1/4) | Supplement log should tick the checklist, not add a meal |
| 40 | P3 | Share card sheet English | 'Style A / Style B', week letters M T W T Y S S | String Catalog; AZ day letters |

Required services: `DailySummary` (one per day: sleep, steps, kcal, protein, water, workouts, all screens read it), `TodayCall` (one verdict from flare risk, load vs 4-week normal, sleep vs 7-day normal, recovery; returns status, headline, ≤2 reasons, adjusted workout), `SetOutlierGuard` (flag a set > 2× the exercise's previous best or > 300 kg on cable/isolation moves; flagged sets excluded from records, trends and load until confirmed), de-duplication for workouts (same routine, start within 10 min) and meals (same food and amount within 12 h, ask the user).

## 2. Design system
### Colors
| Role | Hex | Use |
|---|---|---|
| Background | #0E1117 | Screen |
| Surface | #171B23 | Every card |
| Surface 2 | #1F2430 | Buttons, tiles, inputs |
| Text | #F2F4F7 | Titles, numbers |
| Text 2 | #A3AAB8 | Secondary lines |
| Action | #FF7A45 | One primary button per screen, selected state |
| Good | #4ADE80 | Status only |
| Caution | #FBBF24 | Status only, and the one tinted card |
| Alert | #F87171 | Status only |
| Sleep | #A594F9 | Icons only |
| Food | #F5B544 | Icons only |
| Health | #2DD4BF | Icons only |

### Type (SF Pro, Dynamic Type)
| Style | Size/line, weight | Use |
|---|---|---|
| Large title | 30 / 36 bold | Tab titles |
| Title | 21 / 27 semibold | Card headline, verdict |
| Headline | 16 / 21 semibold | Row titles |
| Body | 15 / 20 regular | Sentences |
| Caption | 13 / 18 regular, Text 2 | Sub-lines, sources |
| Label | 12 / 16 semibold caps | Card labels |
| Number | 26–40 bold, tabular | Key numbers |

### Components (SwiftUI)
| Component | Spec |
|---|---|
| PCard | Surface card, 16 padding, 20 radius; variant .caution for the one tinted verdict card |
| PStatusRow | Icon tile, title, sub-line, trailing chip or chevron |
| PChip | Text status chip: good / caution / alert / neutral |
| PPrimaryButton / PSecondaryButton | 52 pt orange; 46 pt surface-2 |
| PSegment | Native segmented picker styled to tokens |
| PMetricTile | Label, big number, unit, comparison line |
| PBar | 6 pt progress bar with own-normal marker |
| PSheet | Grabber, title, Bağla, scroll content |

### Rules
1. One verdict per day, shown once (Bu gün). Other screens show its effect, never a second verdict.
2. Every number has one source and shows its age when older than 6 hours.
3. One primary (orange) button per screen.
4. A card holds one idea: label, number or headline, at most one sentence.
5. Status = text chip + color, never color alone.
6. No citations, n=, r=, ratios or model names on screen; they live in 'Necə işləyir'.
7. Anything still collecting data is hidden; one row says how many are coming.
8. All copy in Azerbaijani except exercise names; 24-hour time; spaces in thousands (9 646).
9. Spacing: 16 screen edge, 16 card padding, 12 between cards, radius 20 cards / 16 buttons / 12 tiles.
10. Sheets: grabber, centered title, 'Bağla' top right.

## 3. Screens, exactly as mocked

All screens: dark theme, tokens and components from section 2. Copy is Azerbaijani except exercise names. Canvas: https://claude.ai/artifact/BjhCp6wfKaM8iZoZKXMisT (each page shows before → after).

### 3.1 Bu gün (tab 1, replaces Əsas)
Top to bottom, nothing else:
1. Header: avatar initial, greeting by clock (Sabahın xeyir 05–12, Günortan xeyir 12–18, Axşamın xeyir 18–05) + first name. Right: `Soruş` pill (opens coach chat sheet; merges Virtual məşqçi, Paya-dan soruş, expert questions, Sağlamlıq məsləhəti) and bell with a dot (no count).
2. Today's call card (PCard .caution only when call ≠ normal): label "BU GÜN", status chip (Normal gün / Yüngül gün / İstirahət günü / Ağır gün), one headline sentence, max 2 reason lines with icons, primary button that starts the matching workout ("Yüngül məşqə başla · 20 dəq"; on rest: "Gəzintiyə çıx · 20 dəq"), link "Niyə belə?" → 3.2. This is the ONLY place a daily verdict appears in the app.
3. Status rows card (PStatusRow ×3): Yuxu "7 s 47 dəq yuxu" / comparison to this week's average; Zülal "194 / 160 q zülal" / "749 kkal qalıb"; Addım "9 646 addım" / "Adi günün: 12 900". Trailing chip good/caution. All values from DailySummary.
4. "Qeyd et" quick-log row: 4 tiles Yemək (food search sheet), Su (+250 ml, long-press for amount), Çəki (weight sheet), Hiss (check-in 3.3).
5. "Bu həftə" card: right side "3 / 3 məşq · 5 aktiv gün" (plan workouts vs any logged activity), 7 dots with AZ day letters B.e Ç.a Ç C.a C Ş B (done = green check, today = orange ring, empty = grey; never a date), divider, row "Həftənin icmalı" → 3.4.
Removed from Home: 3 rings, Sabit gün card, separate Bu gün card, plan line, Bugünkü rəy, flare card, 4 metric tiles, "Bu gün üçün daha çox" and everything inside it (homes in section 5).

### 3.2 Niyə belə? (sheet from today's call)
Title "Bu gün yüngül gün", one sentence "Paya 4 siqnala baxdı. İkisi yüngül gün deyir, ikisi normaldır." Card with 4 rows: Alovlanma riski, Dünənki yük (plain multiple, e.g. "adi səviyyənin təxminən 3 qatı", never %), Yuxu, Bərpa (number + word). Card "Planın necə dəyişir": sentence + the exact light exercises with sets × reps · weight (-20%). Buttons: "Yüngül variantı başla" (primary), "Tam planla davam et" (secondary). One footnote line "Təxmindir, tibbi məsləhət deyil."

### 3.3 Check-in (sheet)
Title by clock (Səhər/Günorta/Axşam yoxlaması). Headline "Bu gün özünü necə hiss edirsən?" + "10 saniyə · bu günün planını dəqiqləşdirir". 4 cards (Bədən, Enerji, Yuxu, Stress), each 5 text buttons, worst → best, no emoji:
Bədən: Çox ağrılı, Ağrılı, Gərgin, Yaxşı, Təzə · Enerji: Tükənib, Aşağı, Adi, Yaxşı, Çox yüksək · Yuxu: Çox pis, Pis, Normal, Yaxşı, Əla (shows "Saat: 7 s 47 dəq" from the sleep source) · Stress: Çox yüksək, Yüksək, Adi, Az, Yoxdur. Button "Yadda saxla". Asked at most once a day (one gentle prompt on Bu gün if not done by 11:00; never a notification badge).

### 3.4 Həftən (sheet; replaces Həftənin icmalı, Həftəniz qısaca, Mənim həftəm, Trend jurnalı)
Label "HƏFTƏN · 14–20 DEK", one headline ("Güclü məşq həftəsi"). 5 PStatusRows: workouts vs plan, tonnage + change, protein days, average sleep vs 7 h, flare days. Card "Gələn həftə üçün bir addım": one action + one reason line + "Hər axşam xatırlat". Button "Həftəni paylaş" (share card).

### 3.5 Məşq › Bu gün
Large title "Məşq", PSegment Bu gün | Proqram | Tarixçə. Workout card: name + "Son dəfə 3 gün əvvəl", caution chip only when today's call is not normal; PSegment "Yüngül · 20 dəq | Tam · 60 dəq" (default follows today's call); chips: exercises, sets, muscle groups; exercise rows (number, name, "2 × 10 · 20 kg · Son: 25 kg × 12", chevron to exercise detail); warm-up row "Qızınma · 8 dəq" with toggle (merges Sürətli mobillik, Qızınma, Ağıllı qızınma). Primary "Başla · yüngül variant". Row "Tam planı gör · 6 hərəkət · 21 set · təxminən 60 dəq".
Rules: a session has max 8 exercises; duration shown as "~60 dəq", never as a clock end time. Removed: "Alovlanma günü" pill (now Sağlamlıq), "Asan gün 13% az" banner, Plan və Məşqçi and Mənim yolum rows at the bottom.
Live workout (not redesigned here): keep last weight/reps prefilled, one tap completes a set and starts rest timer with -15/+15 s (Hevy pattern), header shows "Hərəkət 3 / 6" and sets done, not list position.

### 3.6 Məşq › Proqram (replaces Plan və Məşqçi sheet)
Card "Proqramın · həftədə 3 gün": A Çömbəlmə günü, B Dartma günü, C Tək tərəfli gün (one-line muscle summary each, chevron to edit). Card "Son 4 həftə": 2 numbers ("2.5 məşq / həftə", "3 / 8 əsas hərəkət artır"). Card "Növbəti 2 həftə üçün 3 addım": full-sentence actions with + to add to plan ("Bel üçün həftədə +2 set", never "2 set əlavə edin: Bel"). Row "Hərəkət kitabxanası" → library (muscle cards A + body map B, as picked on Dec 19).

### 3.7 Qida
Title "Qida" + date, PSegment Bu gün | Şablonlar | Təhlil. Summary card: Kalori big number "2 351 / 3 100 kkal", "749 qalıb", bar; Zülal bar; Su bar with "+250 ml". Primary "Yemək əlavə et" (search, photo, voice in the sheet). 2 recent chips (from Yenidən qeyd et). Duplicate card (caution) when the same food+amount is logged twice within 12 h: "Təkrarı sil" / "İkisi də doğrudur". Timeline: groups by clock hour ("15:00 · 775 kkal · Z 41 q"), rows name + amount + kcal + protein; no Səhər/Nahar/Şam sections. Supplements in their own "Əlavələr" row, never counted as meals. Week protein bars (7 days). Food names in Azerbaijani (translate catalog names; keep the original in detail view).

### 3.8 Sağlamlıq
Large title. Card "Dünən gecə": sleep big number, chip, one line comparison + source name. Vitals 2×2 PMetricTile: İstirahət nəbzi (vur/dəq), Ürək ritmi dəyişkənliyi (ms), Addım, Hərəkətlə yandırılan; each shows comparison to own normal or "Normalını öyrənir · 5/7 gün". Card "Bədənin bu gün": Oynaq ağrısı slider 0–10, flare state with "Başladı" button (moved from Məşq header). Nav card rows: Yuxu (stages, smart alarm), Bədən ölçüləri (weight, measurements, photos, blood pressure, toilet, notes), Vəziyyət jurnalı (flare, symptoms, medication), Xatırlatmalar, Cihazlar (source + age, caution chip if > 12 h).
Removed from this tab: Bu gün/İstirahət card, Niyə belə popover, expert questions, Zal yol xəritəsi, Həftəniz qısaca row, share row, research disclaimers.

### 3.9 Cihazlar və xatırlatmalar (sheet)
Card Cihazlar: one row per device with what it feeds and age (Fitbit Air: yuxu, nəbz, nəfəs · 21 saat əvvəl · Gecikir; iPhone: addım · 21 dəq əvvəl; Apple Health: birləşdirir). "İndi sinxronla". Card "Hansı rəqəm haradan gəlir": per-metric source picker (Yuxu → Fitbit, Addım → iPhone). Card Xatırlatmalar with toggles (Göz fasiləsi, Səhər işığı 08:30, Su 15:00, Məşqdə diqqət rejimi). Row "Nəbz kəməri qoş" with one line before the Bluetooth system prompt. Times 24-hour.

### 3.10 İrəliləyiş (PSegment İcmal | Qüvvə | Yük | Kəşflər)
İcmal: month card ("10 məşq günü", 3 stats: rekord, ton qaldırılıb, çəki dəyişməsi; calendar grid of the month with workout days filled; "Ayın hekayəsini paylaş"). Rows: newest record; streak ("9 həftə ardıcıl"; "Ardıcıl 4 gün məşq").
Qüvvə: outlier card first when any set fails the guard (see bug 8) with "35.3 kg et" / "Sil"; "Ən yaxşı setlər" (best set per exercise + estimated max, "Hamısı · 76"); "Yerində sayan · 3" one line each with a next step; "Bu həftə əzələ setləri" bars with Çox / Yaxşı / Az, range note "Yaxşı: 10–20". No "sets", MEV, or record-type jargon.
Yük: one sentence + chip + one action ("Bu həftə yük 2 qat artıb… Gələn həftəni yüngül planla" / "Yüngül həftə planla"); 8-week bar chart of weekly tonnage with dashed average line, labels every 2nd week; Yorğunluq one row; Nəbz bərpası one card with 8 bars; felt-vs-measured one row. TRIMP, A/B/K, ratios, "sessions" stay out of the UI.
Kəşflər: one intro line; only findings that pass the statistician's bar (|r| ≥ 0.5, ≥ 14 data points, one side is something the user controls), each as: chip (Güclü / Orta / Yaxşı xəbər), one-sentence finding, "Nə edim:" one sentence, "N məşqə/günə əsasən". One row "Hazırlanır · 14 araşdırma" with the closest one. Card "Öz təcrübən" with 3 chips + "Yeni təcrübə". Link "Necə işləyir və mənbələr" (citations, method, build-your-own scatter live here only).

## 4. Information architecture
- **Bu gün** (What do I do today?): Today's call (one card), Sleep, protein, steps rows, Quick log: meal, water, weight, feeling, Week strip, Həftən sheet, Soruş (coach)
- **Məşq** (Train): Bu gün: workout with Light/Full switch, Proqram: A/B/C days, roadmap, 3 next steps, warm-up, library, Tarixçə: past sessions, Live workout
- **Qida** (Eat): Bu gün: calories, protein, water, timeline, Şablonlar: templates and quick meals, Təhlil: weekly analysis, diet plan
- **Sağlamlıq** (Body): Last night's sleep, Vitals vs your normal, Pain and flare input, Yuxu, Bədən ölçüləri, Vəziyyət jurnalı, Xatırlatmalar, Cihazlar
- **İrəliləyiş** (Am I improving?): İcmal: month, calendar, records, streak, Qüvvə: best sets, stalled lifts, muscle sets, Yük: weekly load, fatigue, HR recovery, Kəşflər: confident patterns, experiments

## 5. Feature inventory (one home each)
| Feature | Lives now | New home | Action |
|---|---|---|---|
| Today's call (verdict) | Home rings card, Bu gün card, AI card, plan line, flare card, Health card, Məşq banner | Bu gün top card + Niyə belə sheet | Merge 7 → 1 |
| Bərpa / Yuxu / Səy rings | Home | Values move to status rows | Cut rings |
| Bugünkü rəy (AI day review) | Home | Reasons inside today's call | Merge |
| Flare warning card | Home | Reason inside today's call | Merge |
| Virtual coach, Paya-dan soruş, expert questions, Sağlamlıq məsləhəti | Home, Sağlamlıq | 'Soruş' in Bu gün header | Merge 4 → 1 |
| Bədən stressi (estimate) | Home › daha çox | Sağlamlıq vitals after 7 days | Hide until ready |
| Weekly summaries: Həftənin icmalı, Həftəniz qısaca, Mənim həftəm, Trend jurnalı | Home, Sağlamlıq | Bu gün › Həftən sheet | Merge 4 → 1 |
| Check-in: Gününə başla, Özünü necə hiss etdiyini yaz | Home, Sağlamlıq | Quick log 'Hiss' + one prompt a day | Merge 2 → 1 |
| Yuxu və həyat tərzi sheet | Home › daha çox | İrəliləyiş › Kəşflər | Move |
| Share cards (Paylaşım kartları) | 4 tabs | Month card, Həftən, after workout | Move |
| Meal, water, weight quick entry | Home tiles and button | Bu gün quick log row | Keep |
| Week strip | Home, Məşq | Bu gün only | Merge |
| Today's workout | Məşq | Məşq › Bu gün | Keep, max 8 exercises |
| Qısa variant, Asan gün | Məşq | Light/Full switch on workout card | Merge |
| Plan və Məşqçi sheet | Məşq bottom | Məşq › Proqram | Move |
| Warm-ups: Sürətli mobillik, Qızınma, Ağıllı qızınma | Plan sheet | One warm-up toggle | Merge 3 → 1 |
| Zal yol xəritəsi (roadmap) | Plan sheet, Sağlamlıq | Məşq › Proqram | Merge |
| Mənim yolum | Məşq bottom | İrəliləyiş › İcmal | Move |
| Tarixçə (history) | Məşq | Məşq › Tarixçə | Keep |
| Exercise library (muscle cards + body map) | Məşq | Proqram › Kitabxana | Keep |
| Alovlanma günü button | Məşq header | Sağlamlıq › Bədənin bu gün | Move |
| Food log | Qida | Qida › Bu gün timeline | Rebuild as timeline |
| Şablonlar, Sürətli yeməklər, Yenidən qeyd et | Qida | Qida › Şablonlar + 2 recent chips | Merge |
| Təhlillər, Enerji balansı | Qida | Qida › Təhlil | Keep |
| İçkilər | Qida | Water bar in Qida summary | Merge |
| Pəhriz planı | Sağlamlıq › Qida planı | Qida › Təhlil | Move |
| Apple Health sheet, Bilərziyiniz, Fitbit row, Nəbz ölçən | Sağlamlıq (3 sheets) | Sağlamlıq › Cihazlar | Merge 4 → 1 |
| Yuxu mərhələləri, Ağıllı zəngli saat | Sağlamlıq › Yuxu | Sağlamlıq › Yuxu | Keep |
| Hərəkət: steps, burned, weekly goals, mindful minutes, outdoor time | Sağlamlıq › Hərəkət | Vitals + Xatırlatmalar | Merge |
| Sağlamlıq fəaliyyətləri (eye, light, water, focus) | Sağlamlıq sheet | Sağlamlıq › Xatırlatmalar | Move |
| Qan təzyiqi, Tualet, Qeydlər | Sağlamlıq › Bədən | Sağlamlıq › Bədən ölçüləri | Keep |
| Weight, measurements, photos (Bədən) | İrəliləyiş › Bədən | Sağlamlıq › Bədən ölçüləri | Move |
| Vəziyyət təhlili, simptom log | Sağlamlıq | Log: Vəziyyət jurnalı · patterns: Kəşflər | Split |
| Yeni təcrübə (experiments) | Vəziyyət təhlili | İrəliləyiş › Kəşflər | Move |
| Sənin ayın, Ayın hekayəsi | İrəliləyiş | İrəliləyiş › İcmal | Keep |
| Vərdişlər heatmap, Davamlılıq və kuboklar | İrəliləyiş | Streak rows on İcmal | Merge |
| Rekordlar, Qüvvə, Dayanmış hərəkətlər, Həftəlik həcm, body map | İrəliləyiş (3 places) | İrəliləyiş › Qüvvə | Merge |
| Məşq yükü, Yorğunluq, Intensivlik, Puls, Apple Watch, Məşq qeydləri | İrəliləyiş › Məşq yükü + 5 accordions | İrəliləyiş › Yük | Merge, drop TRIMP and A/B/K from UI |
| Zal beyni, Zal əlavələri, Əlaqələr, Özün qur | İrəliləyiş › Qanunauyğunluqlar | İrəliləyiş › Kəşflər | Merge 4 → 1 |
| Notifications (63 unread) | Home bell | Bell with dot; group by day | Keep, clean up |
| Bu günün hekayəsi, Həyati göstəricilər, Çiçəklənir score, Yuxu balı advice | Sağlamlıq top | Today's call reasons + Sağlamlıq vitals | Merge |
| Kalori balansı, Qida balansı (nutrients) | Qida accordions | Qida summary + Qida › Təhlil | Merge |
| Əlavə qidalar checklist (supplements) | Qida accordion + meals list | Qida › Əlavələr row | Merge 2 → 1 |

## 6. Routes to fix
| Route | Problem | Fix |
|---|---|---|
| Əlaqə qur (build your own) | Opens a sheet that spins forever. | Load the scatter or show 'Bu cüt üçün hələ 8 gün lazımdır'. Lives under Kəşflər › Necə işləyir. |
| Zal beyni, Zal əlavələri cards | Stay on 'axtarılır...' on İrəliləyiş even when results exist. | Read the cached result; spinner max 2 s, then last result with its date. |
| Əlaqələr card | Says '0 days tracked · 0 patterns' while the sheet shows 11 patterns over 151 days. | Card and sheet read the same store. |
| Bu gün üçün daha çox | Toggle hides 6 unrelated features. | Removed. Each item has a home (inventory). |
| Paylaşım kartları row | Repeated on 4 tabs. | Share on month card, Həftən and after a workout. |
| Zal yol xəritəsi | Opens from Plan sheet and is embedded on Sağlamlıq. | Only Məşq › Proqram. |
| Niyə? (Home) and Niyə belə (Sağlamlıq) | Two different explanations; popover covers the Yuxu card. | One Niyə belə sheet from the verdict card. |
| Nəbz ölçən | Fires the Bluetooth permission without a screen first. | Cihazlar › Nəbz kəməri qoş, with one line before the system prompt. |
| Mənim yolum | Buried at the bottom of Məşq. | İrəliləyiş › İcmal. |
| Fitbit row | On Sağlamlıq main list. | Cihazlar. |
| Sheet close button | 'Hazır' left on some sheets, right on others; 'Bağla' on others. | 'Bağla' always top right. |
| Weekly summaries | 4 entries open 4 different summaries. | All open Həftən. |

## 7. Test script for Emin
| Task | Where | Target |
|---|---|---|
| Should I train hard today? | Answer from Bu gün without scrolling | Under 5 s |
| Log the lunch you ate, then remove the duplicate eggs | Qida, duplicate prompt | Under 30 s |
| Start today's light workout and log the first set | Bu gün button → live workout | 3 taps |
| Find your best Machine Chest Press | İrəliləyiş › Qüvvə | Under 10 s |
| Did Fitbit sync today? | Sağlamlıq › Cihazlar | Under 10 s |
| Find one thing to change next week | Bu gün › Həftən | Under 10 s |

## 8. Strings
Move every user-facing string into a String Catalog (az first; tr and ru later). Remove all English listed in bug 33. Exercise names stay English. Numbers: space as thousands separator (9 646), 24-hour time, units: kq/kg as today, vur/dəq, dəq, saat.

## 9. Panel decisions
| Conflict | Decision |
|---|---|
| Scientists want every signal shown; UX writer wants one line. | One verdict card with 2 reasons. All 4 signals live in the Niyə belə sheet. |
| Product wants Paya to feel smart; statistician hides weak patterns. | Show only strong findings with a 'Nə edim' line. Studies in progress sit behind one row with a count. |
| UX writer wants everything in Azerbaijani; coach wants gym-standard exercise names. | Exercise names stay English (they match gyms and the library). Everything else is Azerbaijani. |
| Marketing wants share buttons everywhere; architect wants one home. | Share lives on the month card, the weekly sheet and after a workout. The 4 'Paylaşım kartları' rows go. |
| Physio wants pain input on Home; designer wants Home compact. | Pain and flare are entered on Sağlamlıq; Home only shows the verdict that reads them, plus 'Hiss' in quick log. |
| Brand wants orange everywhere; color specialist needs a caution color. | Orange only for actions. Amber only for caution. They never sit on the same element. |
| Coach button: Whoop puts it in the tab bar; we keep 5 tabs. | 'Soruş' sits in the Bu gün header and in Niyə belə. No sixth tab. |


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
