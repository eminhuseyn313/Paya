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
