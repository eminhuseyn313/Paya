# Copy sweep (20 Dec 2026, round 37)

Scope reality: the app has ~8 400 catalog strings and hundreds of views. I swept by search (rules below), not screen by screen on a device. Nothing compiled; parse-checked only.

## Rules used
1 One language per screen · 2 customer words, no statistics · 3 no contradictions, one source per number · 4 no placeholder cards · 5 no impossible numbers · 6 chevron = it opens something · 7 badges mean something · 8 compact Home.

## Changed (before → after)
| Where | Before | After |
|---|---|---|
| Week sheet · volume | "31.8 t" | "31 800 kq" (VolumeText, also finish banner, weekly stats, muscle chart, month story, live workout) |
| Week sheet · workouts sub | "Hər biri bir dəfə sayılır" + "Hazır" chip at 14/14 | "Plan: bu həftə N", no chip |
| Week sheet rows | chevron, nothing happened | open history / protein week / sleep nights; chevron only when tappable (PStatusRow) |
| Delayed-effect text | "(r=0.41, 28 days)" | "… Worth watching — based on N days." |
| 12 engine sentences (Condition insights) | "(rho 0.4, n = 28, q = 0.01)", "(d = …)", "(dz …)", "(95% CI …)" | statistics removed in all languages |
| Condition / Lifestyle cards | n=, rho, caveat, citation lines; "Data toplanır" cards | findings only; one row "Hazırlanır · N araşdırma"; sources behind "Necə işləyir və mənbələr" |
| Flare detail sheet | "Score 10/100 —" and "this is pattern-spotting from your own data. Estimate, not medical." in English | both through the catalog: "Bal 10/100 —", "… öz məlumatlarına əsaslanır. Təxmindir, tibbi məsləhət deyil." |
| Check-in | "0 tagged" | hidden at 0; "N seçildi" |
| Check-in | greeting + emoji | "Bu gün özünü necə hiss edirsən?" |
| Home | "More for today", Virtual Coach, flare card, "Bugünkü rəy", health entry | removed (code deleted) |
| Plural English | "3 sessions this month", "2 signals", "N patterns · N triggers", "+2 more patterns", "Next dose in 2 days", "N sunny hours", "N hours above 70dB", "N sessions" | catalog strings (AZ/TR/RU) |
| Streak | "9 həftə" vs "1 həftəlik seriya" | one rule everywhere (WeekStreak) |
| Lift gain "+318 kq bu ay" | typo counted | skipped by outlier guard |
| Finish estimate | clock "0:13" | duration "~1 s 10 dəq" |
| Sheets | "Hazır" left | "Bağla" top right (13 sheets) |
| Food names | English | AZ / TR / RU, original in detail |

## Not done / unverified
- Other interpolated strings with English plurals (~40 left, e.g. exercise detail, PR wall, glucose card, digestive card detail).
- "Placeholder" cards (need-N-days cards) were not individually reviewed.
- Impossible numbers: ~100 volume sums still read raw sets; the typo is fixed once with the fix card.
- Wording quality (product-writer pass on every sentence) was NOT done: this sweep removed jargon and English, it did not rewrite all copy.
- The 20k steps card came from the old coach card on Home (removed); the step source for other cards was not re-audited.
