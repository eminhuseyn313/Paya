# Owner screenshots (build 46-47 device, 20 screens, Progress / Health / Diet plan) - issues seen
Progress:
 S1 Body weight chart: x-axis dates overlap and collide ("2 avg 9 avg 16 avg..."); y-axis starts at 0 (0-100) so the line is flat; "Cemi +72.0 kg" and "Bu hefte +72.00 kg" look like a data/unit error (first entry tiny, then 80 kg) and show an orange up-arrow.
 S2 Strength standards: "+22 kg to Advanced", "+27 kg to Novice" English inside Azerbaijani; level names Orta/Baslangic OK.
 S3 Strength progress: red chip "-4.8kg" with red down arrow (negative, red).
 S4 Body map: muscle labels (TRAPS, DELTS...) are microscopic and unreadable; legend uses red "Heddinden artiq"; map is huge, push content far down.
 S5 Recovery focus: wall of text (6+ lines), dense; "Dayanmis hereketler" repeats long identical sentences per exercise.
 S6 Month recap: calendar breaks after row 2: days 14-31 render as "14 15 16 ... ... 27 ..." (ellipsis, no circles, uneven spacing) - layout bug.
 S7 Streak ("Ardicilliq" 37 ring + red/coral bars): red/coral for consistency = negative feel; English "Target: 3/week", "Avg: 2/week"; dates "19.10".
 S8 Collapsible section headers use heavy maroon/pink tint on the green-themed Progress tab: colour clash; same maroon on Health.
 S9 "12 of 17 badges earned", "Next: Senturion" English/mixed.
 S10 Cardio card: long explanatory paragraph in small grey; carousel next card cut off at the edge.
 S11 Overview: sentence starts lowercase "son 12 hefte erzinde..." ; 4W/12W/6M/Hamisi mixed.
Health:
 H1 English strings: "Flare-risk and forecast figures are statistical estimates...", "4 reminders/day, 10:00-19:00...", "One reminder at 8:30 AM...", "A nudge at 15:00 if you're under 40%...", "of 30m goal".
 H2 "Tehlukesiz mesq araligınız" ("safe training range") - banned wording.
 H3 Maroon/pink tint everywhere; cards inside cards (nested containers) make it heavy.
 H4 Toilet card with large emoji, "0 / 0" tiles - fine but takes space; Notes box has near-invisible placeholder.
 H5 Sleep slider card: thumb is big white pill; "7.0h" violet.
Diet plan:
 D1 English labels in red: "Increases inflammation", "Spikes blood sugar", "Promotes inflammation" (red text on dark).
 D2 Top macro card is a narrow centred card (not full width); caps label "MEHDUDIYYETSIZ . EZELE QUR" tiny, hard to read.
 D3 Macro pills "29P 68C 21F" cryptic letters (P/C/F) and coloured; green/blue/amber with small text.
Cross-cutting: many English strings leak into the Azerbaijani UI; floating tab bar overlaps last content (needs bottom inset); heavy tint overuse.

---
## Batch 2 (owner, 20 more screenshots: Health, Nutrition, Train)
Health
- HE1: Hero ring shows 88 with "Çiçəklənir" (Thriving) but the Flare Forecast card below says HRV is heading to a flare zone. Two messages fight. One decision per screen.
- HE2: English leaks: "from 2 signals", "FLARE FORECAST", "+1 more signal — tap to expand".
- HE3: Vitals tiles: titles cut ("İstirahət...", "Ürək bər..."), "8 gün ə..." cut. SpO2 tile empty with a white bar. Tiles different heights (staggered grid).
- HE4: "adidən -10 ms" (below normal) shown as amber down arrow. Lead with neutral wording.
- HE5: Empty state: giant empty ring, two big blue/amber cards (Yuxu, Stress) of different colours, instructions in a wall. Needs one hero action.
- HE6: Floating tab bar covers content (all screens). Needs bottom inset.
Nutrition
- N1: English leaks: "Average of the 1 day with micronutrient data...", "160g protein left", "150g cooked · 35g protein", "Early estimate · 2-day avg: 183 kcal", "10 nutrients running low", "0/4 today", "Daily, any time", "avg 110 g · 1/7 days near target", "Copy yesterday's 4 meals", "Next meal: about 20-32 g...", "What's in water", "Pure hydration", "of 2.5L", "2500ml remaining", "0 entries", drink names (Coffee, Espresso, Black Tea, Green Tea).
- N2: D vitamini 625% shown as a full green bar. Over 100% needs a cap and a note.
- N3: Red 0% on every nutrient in "Qida balansı" (red on wellness). Red dots too. 
- N4: Calorie balance: "2121 yandırılıb" in big red; "-2001" / "-2624" blue bars with negative numbers; day labels are 6 7 1 2 3 4 5 (numbers, not weekday names) in the week chart.
- N5: Maroon-pink collapsible headers (Kalori və qida maddələri, Əlavə qidalar) clash with the amber Nutrition theme.
- N6: Calorie ring "0 / 3100" and protein ring different sizes, labels far from rings ("Zülal", "Kalori" misaligned), "Daha çox" button cut at the right edge.
- N7: Analysis chart: y-axis 0-4000 with tiny bars, dashed red target line, legend with red line. Weekday letters "Ş. B. B.e. Ç.a." cryptic.
- N8: Edit template sheet: title truncated "Yemək şablonunu sa...".
- N9: Search food screen: duplicate "Əlavə 0g P · 0 kcal" rows (junk entries), "Yemək 65g P · 0 kcal". "1 fillet", "3 tbsp", "1 bowl" English.
- N10: Meal "4 yumurta... 0 kcal" shows 0 kcal for logged protein meals (calories missing).
Train
- T1: "Alovlanma" (flare) warning button in the header on every Train screen; top bar "Məşq" title tiny; ... button.
- T2: Red "-15%" with alert icon, "Yüngül gün" card is maroon and alarming; "Alovlanma riski artır" is a risk word.
- T3: Body figure tiny (labels unreadable), muscle list truncated "Kvadrisepslər · Omba...".
- T4: Exercise names English: "Bulgarian Split Squat", "Push-Up — Weighted or Deficit".
- T5: History: "0 kg" for Apple Fitness runs, kg in blue/green/orange per day letter A/B/C (the A/B/C jargon is back). Mixed date formats ("22 noy, B."). Wrapped title "Bütün bədən II gün" over 3 lines.
- T6: Popover "Alovlanma günü" low contrast text.
- T7: Mixed amber/orange/purple buttons. Hero Start button is orange but Nutrition hero is amber, Quick option purple.
Owner instruction: after reviewing all screens, review https://github.com/ryanbr/noop and implement its useful features.
