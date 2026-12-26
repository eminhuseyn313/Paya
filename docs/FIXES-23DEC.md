# Paya · fixes from Emin's 50 phone screenshots (23 Dec, build of 5d56a02)

Rule for every fix: nothing is removed, hidden or merged. Done = Emin's own screenshot.

## 1. Home "Həftə" shows 0 (root cause)
- Həftə counts only sets logged in Paya this week (Mon 21 Dec onward, `HomeBodyHero.weekSets`).
- This week has no Paya gym session with sets. The only gym workout is Apple Fitness "Qüvvə" on 22 Dec (22 min). It is imported with no exercises or sets, so every muscle is 0. Walks fill the rest of Tarixçə.
- The same Apple Fitness workout counts as a workout in "1/3", streak and "Son məşq: Bu gün", so Home says "trained" and "0 sets" at once.
- Bərpa 100 everywhere is the same cause: the last logged sets are 8+ days old. "Bu gün" lights nothing because today's only session is a walk.
Fix (recommended):
- When a gym workout has no sets (Apple Fitness strength), show one line on the body card: "Qüvvə · 22 dəq · setlər yazılmayıb" with a button "Hərəkətləri əlavə et" that opens that session to add exercises. Once added, the body map, Bərpa and Bu gün fill in.
- Həftə: show the last 7 days, not Monday to today, so Monday–Wednesday is never empty when last week had training. Label "Son 7 gün".
- Walks never count as a workout in "məşq" totals (see 3).

## 2. One readiness call (TodayCall) everywhere
Today Home and Sağlamlıq say 40 "Bərpa günü", but:
- Bərpa sheet: 78 "Yaxşı · Plan üzrə məşq et".
- Məşq: default "Yüngül (təxminən 10% az)", chip "İstirahət · 2 səbəb" next to "1 səbəb", button "Başla: Full body B".
- Home button "Başla: Full body B" under a rest verdict.
- Bərpa sheet "Bu günün hekayəsi": "normal məşq günü". Günün sonu: "Sabah: məşq planlaşdırılıb".
- Home tiles Alovlanma "Yüksəlmiş", Sağlamlıq "Alovlanma yoxdur", pain 0/10.
Fix: every screen reads TodayCall. Under 50 the button is "15 dəq gəzinti" and Məşq opens on Bərpa. The Bərpa sheet shows the cap that set 40 (for example "Alovlanma riski yüksək → ən çox 40") as its first reason. Home Alovlanma/Stress tiles show the same level as Sağlamlıq, with a number.

## 3. Numbers that disagree
- Sleep: 7 s 52 dəq (Sağlamlıq), 7.9 saat (Bərpa), 6.5 saat (Ekspertlər), 9.0 saat (notification), avg 6 s 48 "7 saatdan az" vs "7+ saat 7/7". One sleep source, one format "7 s 52 dəq".
- Steps: 4 530 today vs Ekspertlər "24.5k addım" vs "Orta 14.0k". Ekspertlər must show today.
- Workouts: Ümumi 92, 12H 25, Mənim yolum 43/50, Mən 59, Dec "34 məşq", Həftən "10/10 məşq · plan 3" vs 1/3. Gym workouts only, one count.
- Streak: "1 həftə", "ardıcıl 7 gün" (Vərdişlər), Davamlılıq 85 / "Orta həftədə 5". Vərdişlər must use gym days.
- Həftən sheet: "0 kq qaldırılan", "Zülal hədəfi 0 / 1 gündə".
- Roadmap: "3 / 8" (Məşq Proqram) vs "4 / 8" (Ekspertlər).
- Records: Home "+23 kq Face Pulls" vs Face Pulls last 50 kg × 13; Mənim yolum Butterfly 92.5 kg vs record 75 kq × 10 (label it 1TM or use the record); DB Front Raise 32.5 kg × 6 looks like a wrong entry, add it to the "Bu çəki düzdür?" check.

## 4. Language and units
- English left: Məşq məşqçisi card (whole text + "Rebuild program with Ayaqlar focus"), "4 items", "Favorite: Wed · Peak: 18-20", trend journal "Stress load is trending up…", "moderate", "high flare risk today", food names (Beef steak, cooked · 1¼ serving; Chicken wing…; "eggs"; "protein"; Cottage Cheese), "Hamısına bax" ok.
- kg/kq, g/q, kcal/kkal mixed (Məşq list, Mənim yolum, records, Həyat tərzi planı). Use kq, q, kkal.
- Decimals with comma (82,0 kq), thousands with space (3 230).

## 5. Layout
- Tab bar covers the last content on Home (rings, Bərpa proqnozu), Məşq Proqram, Qidalanma, İrəliləyiş. Add bottom inset equal to the tab bar.
- Mən tile "Paya səni necə t…" is cut: two lines or "Paya səni tanıyır".
- Ürək / Tənəffüs / Oksigen show no values (should be "58 /dəq · 15 /dəq · 97%").
- Duplicate "20-20-20 fasiləsi" notifications.
- Supplements: D3 5 000 IU in Əlavə qidalar vs plan 1 000–2 000 IU.

## 6. Screens not redesigned yet: rebuild each one fully to its approved mock
Emin (23 Dec): "Some screenshot shows we did not implement redesign fully." These are not small fixes. Rebuild every screen below to its mock, element for element, keeping every feature. All mocks are in the prototype "Paya · bütün ekranlar bir yerdə" (https://claude.ai/artifact/VLFBJNvfw4QSLSxabJUDxv) and in PAYA-FULL-BRIEF-FINAL.md.

Built to the new design (keep): Home H3 top, Məşq C main tab, Qidalanma E2 top, Sağlamlıq E top, İrəliləyiş C3 İcmal, Mən Bento hub.

| Screen in the app (old look today) | Approved mock to rebuild to | Brief section |
|---|---|---|
| Bərpa sheet (78 Yaxşı) | Kart pəncərələri A · Halqa → Bərpa | Kart pəncərələri A |
| Həftən sheet (10/10 məşq) | Kart pəncərələri A · Halqa → Bu həftə | Kart pəncərələri A |
| Niyə sheet (not screenshotted) | Kart pəncərələri A · Halqa → Hazırlıq · Niyə N? | Kart pəncərələri A |
| Günün sonu card, Daha çox menu | Əsas H3 list rows (Günün sonu, Niyə bunlar, Daha çox) | Əsas H3, Əsas B rows 19–20 |
| Bildirişlər | Mən B · Bento → Bildirişlər | Mən from code |
| Parametrlər and its inner pages (Profil, Cihazlar, Xatırlatmalar, Bildirişlər, Dil, Məlumat, Haqqında) | Mən B · Bento → Ayarlar (7 sections), Profil, Cihazlar | Mən from code |
| Paya səni necə tanıyır | Mən B · Bento → Profil › Paya səni necə tanıyır | Mən from code |
| Mənim yolum | Mən B · Bento → Mənim yolum | Mən from code |
| Məşq məşqçisi (English text) | Məşq alətləri → Məşq məşqçisi | 21 dek çatışmayan ekranlar |
| Məşq › Proqram tab | Məşq C · Siyahı → Proqram tab (row 14), Zal yol xəritəsi | Məşq C, Mən from code |
| Məşq › Tarixçə | Məşq C · Siyahı → Tarixçə (row 15): gym workouts first, walks marked | Məşq C |
| Əlavə qidalar, Kalori balansı, Qida balansı, Həftə zülal | Qidalanma E2 rows 14–15 and their sheets | Qidalanma E2 |
| Həyat tərzi planı | Qida › Daha çox → Həyat tərzi planı | 21 dek çatışmayan ekranlar |
| Sağlamlıq › Hərəkət, Bədən, Vəziyyət jurnalı, Ekspertlər, Cihazlar və xatırlatmalar sheets | Sağlamlıq E row 9 sheets | Sağlamlıq E |
| Sağlamlıq fəaliyyətləri | Cihazlar və xatırlatmalar sheet | Sağlamlıq E, Mən from code |
| Trend gündəliyi | Bu həftə sheet → Trend jurnalı | Kart pəncərələri A |
| İrəliləyiş › Davamlılıq və kuboklar, Necə məşq edirsən, Sənin ayın | İrəliləyiş C3 rows 12–14 | İrəliləyiş C3 |
| Home lower part (rings, Bərpa proqnozu under the tab bar) | Əsas H3 (five rings, Bu həftə card, tiles) | Əsas H3 |

Not in the screenshots yet, so not checked: Canlı məşq, Hərəkət page, Yemək əlavə et, Paylaş S1, Qüvvə / Yük / Kəşflər tabs.
Code screens with no approved mock: none found (all code screens are in the prototype, plus the new HomeMuscleSheet, MeHubView, ShareCardsSheet, TrainMuscleSheet).

## 7. Product ideas (proposals only)
- Apple Fitness strength without sets: ask once after the workout "Hansı hərəkətləri etdin?" with the planned day prefilled.
- "Harada olduğunuz" now exists in the roadmap but as a long sentence. Proposal: "3 / 8 · 3 gün/həftə".
