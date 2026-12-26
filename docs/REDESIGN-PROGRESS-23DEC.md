# İrəliləyiş · rows 12–14 rebuilt to the approved mock (FIXES-23DEC §6)

Mock: docs/mocks/ir.html (C3 · Tarixçə; sheets `trophies`, `types`, `when`, month card). Not compiled here.

| Mock | Code | What changed | Kept from the old screen |
|---|---|---|---|
| 12 Sənin ayın | MonthWrappedCard (WrappedAndMacros.swift) | "Sənin ayın · dekabr", big count + change vs last month, Paylaş chip, 3 numbers (aktiv gün · rekord · qaldırılıb), Monday calendar with rounded squares (orange = trained, today outlined) | month arrows, program-day filter chips + Digər, ×2 on double days, Ayın hekayəsi (MonthStoryView), drop never shown as a negative |
| 13 Nə vaxt məşq edirsən | TrainingWhenCard (ProgressC3Rows.swift), sheet `.when` | new card: bars by weekday and by hour, chips for busiest day and peak hours; sheet adds Ən çox gün and Pik vaxt | old "Best training time" card (TrainingTimeAnalysisCard) moved from İcmal into this sheet and stays in Necə məşq edirsən |
| 14 Rows | c3Rows (PulseProgressView.swift) | one grouped list like the mock; Necə məşq edirsən shows the chosen type | all three rows |
| Davamlılıq və kuboklar | sheet `.consistency` | 3 trophy tiles: week streak · most gym days in a row · records this month | ConsistencyScoreCard, TrophyCaseCard, WorkoutMilestonesCard below |
| Necə məşq edirsən | sheet `.howYouTrain` | workout-type list (Hamısı, each program day, Digər) with a check and a count; the choice filters İcmal: workouts/kg tiles, weekly volume, Sənin ayın calendar, Nə vaxt məşq edirsən. A chip under the range picker shows the filter and clears it | TrainingTimeAnalysisCard, ExercisePreferenceCard, TrainingSplitCard, TrainingFrequencyCard below |

Not changed: week streak (always all workouts, same as Home), Bədən sheet with VO2MaxCard + FitnessAgeCard.
Proposal only (not done, waits for Emin): drop the hint "Süzmək üçün növə toxun" under the month card, since the chips explain themselves (minimal text rule). The hint is still in the code.
New strings are in ProgressC3L10n (az, tr, ru), not in Localizable.xcstrings.
