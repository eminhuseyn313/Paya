# QA — 25 Dec

Code is not compiled here (no Swift compiler). Everything below is "coded", not "seen on a phone".

## 1. Şöşü's photo does not show on Emin's phone

### How the photo travels
1. Her phone: `myCrewPicture()` (CrewViews.swift) takes her latest front progress photo, or her body picture ("Bədən şəklim") when "Gym Duo-da göstər" is on. That is why **her own phone** shows her.
2. Upload: `CrewPhotoStore.sync()` (CrewPhoto.swift) sends one head-and-shoulders crop to table `crew_photos` (base64 text, not a storage bucket). It runs only when **"Mənim şəklim"** is on (Gym Duo → "What Emin sees"). Default is **off**.
3. Download: Emin's phone `CrewPhotoStore.fetch()` reads `crew_photos` for crew-mates. RLS `crew_shares_with()` lets crew-mates read each other (correct).
4. No photo → the tile shows the initial "Ş".

### Root cause (code bug, fixed)
`CrewPhotoStore.portrait()` drew a 300 x 400 **point** picture with `UIGraphicsImageRenderer`'s default scale. On a 3x iPhone that is **900 x 1200 pixels**. As JPEG 0.7 + base64 that is about 200,000–350,000 characters. The table has `check (char_length(photo_jpeg) <= 110000)`. So the database refused **every** upload (HTTP 400). The app only wrote "photo upload failed" to the debug log — nobody saw it. Result: even with "Mənim şəklim" on, nothing ever reached the server, on either phone (her screenshot also shows Emin as "E").

### Other problems found
| Problem | Kind | Fix |
|---|---|---|
| "Mənim şəklim" is off by default and hidden 3 taps deep | UX | New chip on your own tile in the duel card: **"Yalnız sən görürsən"** → opens the switch in one tap. Disappears when sharing is on. |
| Change check used `String.hashValue`, which is random per app launch → re-upload every launch | Code bug | SHA-256 of the picture |
| Upload failure was invisible | UX | Sharing sheet says "Şəklin göndərilmədi…" in red; also says "add a photo first" when there is no picture |
| Partner photo fetched only when the Home card first appears | Code | Also refreshed every 2 min with crew status (Wave4Crew loop) |
| Table may not exist if the Dec 24 setup was not run | Database | `supabase/fix_crew_photos_25dec.sql` |
| Body picture is local-only? | Checked | It is used as the source; the crop of it is what gets sent. No separate upload needed. |

Own tile stays sharp: only the uploaded copy is 300 x 400 pixels; your own phone still draws at screen scale.

### What changed (files)
- `Paya/CrewPhoto.swift` — `portrait(_:pixelScale:)`, `smallBase64()` (quality 0.7 → 0.3 until ≤ 100,000 chars), SHA-256 hash, `lastUploadFailed`.
- `Paya/CrewViews.swift` — "Yalnız sən görürsən" chip on the duel card; hints in the sharing sheet.
- `Paya/Wave4Crew.swift` — partner photos refresh in the 2-minute loop.
- `supabase/fix_crew_photos_25dec.sql` — new, **not run**.

### Needs people / settings
1. Run `supabase/fix_crew_photos_25dec.sql` once (makes sure the table exists, raises the limit to 400,000 so even the current build's big pictures fit, then lists who has a photo).
2. Install the new build on **both** phones.
3. On **Şöşü's** phone: Home → Gym Duo card → tap "Yalnız sən görürsən" (or Gym Duo → "What Emin sees") → "Mənim şəklim" on → Saxla. Same on Emin's phone so she sees him.
4. Open Home on both phones once. Her photo shows on Emin's phone within 2 minutes.

## 2. "Məşq yaşın 4 ay" — is it right?

### Old formula
Number of different weeks (Monday start) with at least one completed gym session in Paya (`GymWeek.isGym`: Paya sessions + Apple Fitness sessions labelled "Strength"). Months = weeks ÷ 4.345, rounded down. Gaps are not subtracted; they simply don't count.

### Why 4 months is not honest for Emin
- Apple Health workouts are imported only for the **last 14 days** (`ExternalWorkoutImporter.importRecent(daysBack: 14)`), so a year of Watch strength workouts before Paya counted as nothing.
- The onboarding answer ("1–3 years consistent", "3+ years") was ignored.
- There was no way to say "I started lifting a year ago".
So 4 months = "weeks logged in Paya", not "how long you have trained". If Emin has trained ~1 year, his true value is ~12 months (minus weeks with no training).

### New formula (TrainingAgeCard.swift, `TrainingAge.best`)
training weeks = max of:
1. Paya gym weeks ∪ Apple Health strength-workout weeks (Traditional + Functional Strength, from other apps / Watch, last 3 years; Paya's own saved workouts excluded; a week counts once),
2. onboarding answer: 1–3 years → 52 weeks (12 mo), 3+ years → 156 weeks (36 mo), new → 0,
3. "Məşqə başladığım tarix" (new, tap the card) → weeks since that date.

Tapping the card opens a small sheet: Paya weeks, extra Apple Health weeks, onboarding answer, and the start-date switch. The biggest number is used. Long breaks still don't count in (1).

### The gain line
"+3–5% güc artımı ayda" is the band for < 6 months (novice). Bands: < 6 mo +3–5%, 6–12 +2–3%, 12–24 +1–2%, 24+ +0.5–1%. They follow the same computed age, so they now move with it (Emin at ~12 months will see +1–2% and level "Intermediate"). Sensible rule-of-thumb values for monthly strength gain.

Kept: Dec 25 spacing work (`place(_:)` evenly spaced milestones, label offset clamp, face crop).

### What Emin can do
Open İrəliləyiş → tap "Məşq yaşın" → switch on "Məşqə başladığım tarix" → pick the month he started → Saxla. If his Watch logged strength workouts in the past year, they count by themselves.

## 3. AI — remote vs on-device

Apple's on-device model (FoundationModels, iOS 26) does not support Azerbaijani. In Azerbaijani Paya now **does not ask it** (it used to try and could write broken text); every card keeps its own built-in Azerbaijani text and the AI button says plainly: "Apple Intelligence hələ Azərbaycan dilində yazmır. Paya-nın öz qeydləri göstərilir."

| Feature | Screen | Before | Can move on-device? | Change made |
|---|---|---|---|---|
| Daily consultant (daily + follow-up answers) | Daily coach card | On-device | — | Azerbaijani: model skipped, built-in answer stays, no error box; daily failure text says "language not supported" |
| Weekly review | Daily coach → weekly review | On-device (AIQuota → OnDeviceCoach) | — | Clear language message in az |
| Gym roadmap | Gym roadmap card | On-device, but **always failed** (plain-text prompt, card needs JSON) | Yes | Added the roadmap JSON prompt to `OnDeviceCoach.generic` |
| Program review / Checkup | Məşq → Proqram | On-device or rules (CheckupDigest) | — | Removed the wrong "Share with Google Gemini?" dialog |
| Health brief "Your week, connected" | AI health brief card | On-device | — | Removed Gemini dialog; real reason shown |
| Session advisor "For your goal" | Məşq | On-device | — | Removed Gemini dialog; real reason shown |
| Ask Paya (free questions) | Ask Paya | `AIService.generate(requiresReasoning: true)` → **Claude first** if own key | Yes | Phone first always; Claude only as last fallback with the person's own key + consent; az → built-in hint |
| Training coach, Lifestyle plan, Symptom diet, Personal health narrative, Weekly digest | Məşq coach / Plan / Insights / Inbox | **Claude first** (requiresReasoning) if own key, else on-device | Yes | Phone first always (same AIService change); failures show the real on-device reason |
| Dashboard weekly insight, Supplement advice, Next-meal suggestion | Əsas / Sağlamlıq / Qidalanma | On-device first, Claude fallback | — | Same AIService change (az skips model) |
| Quick Add food sentence | Qidalanma → Quick Add | Rules + on-device rewriter | — | None needed |
| Recipe / menu link import | Qidalanma → AI import | **Remote** (Supabase `coach` function) | **No** — must open and read a web page | Kept remote (on purpose) |
| Describe food (text + voice) | Qidalanma → Describe | **Remote** Gemini, only with the person's own Gemini key | Text: the free on-device Quick Add already does it (button on that screen). Voice: Apple Speech has no Azerbaijani | Kept as an optional own-key extra |
| Food photo estimate | Qidalanma → Photo | **Remote** Gemini, own key only | **No** — Apple's on-device model can't read pictures | Kept as an optional own-key extra |
| Body picture wizard "AI ilə şəklin" | Bədən şəklim | Opens Gemini/ChatGPT app by hand (share sheet) | — not an API call | None |
| AI connection test | Settings | Pings `coach` function | — diagnostics only | None |

Also fixed: `AICoachFailure.describe` now shows the real on-device reason ("Turn on Apple Intelligence…", "doesn't write this language yet") instead of "AI is not available right now".

Files: `OnDeviceCoach.swift`, `AIQuota.swift`, `AIService.swift`, `AIConsent.swift` (new `onDevice:` option), `AIHealthBrief.swift`, `SessionAdvisorCard.swift`, `ProgramAIReview.swift`, `AskPayaView.swift`, `AskPayaEngine.swift`, `DailyCoachCard.swift`, `ConsultantAIUI.swift`.
