# Adaptive remote config (change cards and texts without an app update)

File: `docs/adaptive-config.json` (public on the Paya site). The app downloads it at most every 12 hours.
It contains NO user data and the app sends none. If the download fails, the app keeps the last copy or its built-in defaults.

- `version`: raise it on every change (older copies are ignored).
- `disabledSlots`: switch a Today card off for everyone. Names: checkInPrompt, workoutButton, remainingToday, statusRows, teaching, quickLog, weeklyCheckIn, dataInvite, weekStrip, weekFirst, tip. The daily call and the wind-down can never be switched off.
- `copy`: replace a built-in sentence. Key = the English source sentence, value = `{ "en": "...", "az": "...", "tr": "...", "ru": "..." }`.
- `lessons`: replace the daily lessons for beginners: `[{ "title": {"az":"..","en":".."}, "text": {...} }]`.
- `tips`: one tip card for a goal / level / date range: `{ "id": "t1", "text": {"az":"..","en":".."}, "goals": ["cut"], "levels": ["beginner"], "from": "2026-12-25T00:00:00Z", "to": "2027-01-05T00:00:00Z" }`. Goals: strength, muscle, cut, healthy. Levels: beginner, intermediate, advanced. The person can dismiss a tip for good.
- `lateWorkoutMin`: how many of the last 8 workouts must start after 19:00 before Paya moves the reminder.
