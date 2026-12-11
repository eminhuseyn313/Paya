# Paya App Store visual strategy

Honesty note: nothing here was compiled or seen on a device. The template renders PLACEHOLDER panels until the owner drops real captures. Competitor facts come from memory of public listings and docs/design/11_market_benchmark.md; recheck on the App Store before copying any claim. No competitor names go on the images.

## 1. Positioning, audience
**Line:** "Train hard. Recover smart. One calm app." (Subtitle in metadata today: "Train Smart. Recover Smarter." Keep.)
**Audience:** gym-goers 22-40 who lift, wear an Apple Watch, and want to know when to push or rest, without paying a monthly fee. Strong secondary audience in Azerbaijan and Turkey (local foods, local languages: few rivals localise).
**Differentiators we can show:** recovery-led Home, fast set logging, AI meal estimate, Watch workout, one-time Pro, data on device.

## 2. The 10-screenshot story
Headline max 6 words (EN in captions/en.json; AZ and TR in az.json, tr.json). Colour = tab token.

| # | id | Headline | Subhead | Real screen | Why it converts |
|---|---|---|---|---|---|
| 1 | 01_home | Know when to push. | Recovery, sleep and effort in one calm glance. | Home with 3 rings + coach line | The promise in 4 words. Rings are the first thing people recognise from Fitness/Whoop/Oura. |
| 2 | 02_train | Log a set in seconds. | Big buttons, a rest timer, last time's numbers. | Live session, set 3 focused | Proves the core job (lifters compare loggers first). |
| 3 | 03_nutrition | Snap it. Type it. Say it. | AI estimates calories and macros. You stay in control. | AI meal result | Biggest friction in nutrition apps; rhythm headline. "Estimates" is honest. |
| 4 | 04_watch | Your wrist runs the workout. | Sets, rest and heart rate on Apple Watch. | Watch workout | Watch owners are the best-converting segment. |
| 5 | 05_sleep | Sleep, scored simply. | Sleep debt and what it means for today. | Sleep detail | Shows depth, links sleep to training. |
| 6 | 06_progress | Watch every PR land. | Strength trends, records, weekly streaks. | Progress | Motivation and retention proof. Lead with the positive. |
| 7 | 07_health | Your body, in context. | Heart rate, HRV, cycle from Apple Health. | Health | Breadth; Apple Health integration builds trust. |
| 8 | 08_coach | Ask Paya anything. | Answers built from your own data. | Ask Paya answer | Only if the AI works for ordinary users. Verify the key/Pro rule first. |
| 9 | 09_lockscreen | Rest timer on your Lock Screen. | Live Activity and widgets. | Lock Screen | Shows platform polish. Verify the Live Activity and widget actually ship. |
| 10 | 10_privacy | One purchase. No subscription. | Free to start. Pro is one-time. No ads, no tracking. | Pro screen | Closes on the strongest price objection. Do not print a price here (it varies by country; the store shows it). |

First 3 matter most: on search results only slides 1-3 show. They answer: what is it (1), does it do my job (2), why is it different (3).
Rules: one idea per slide, one hero element on the screen, no red or negative numbers on the picture, text 13pt-equivalent or bigger once scaled to a phone.

## 3. Product page rules (verify in App Store Connect; Apple changes these)
- **iPhone 6.9" (primary):** 1320x2868 portrait (also accepted 1290x2796, 1260x2736). **6.5":** 1284x2778 or 1242x2688, needed only if no 6.9" set is given. Up to 10 shots, PNG or JPEG, RGB, no transparency, no rounded-corner masks. The renderer outputs 1320x2868 RGB PNG (checked).
- **iPad:** the Xcode project builds the main app for iPhone AND iPad (TARGETED_DEVICE_FAMILY = "1,2"). So 13" iPad screenshots (2064x2752 or 2048x2732) are required. Either (a) capture on an iPad and run `render.js --ipad` (captures/ipad/<id>.png), or (b) set the app to iPhone-only before release. Decide before submitting. Owner decision.
- **Apple Watch:** one set, up to 10, e.g. 422x514 (Ultra 3), 416x496 (Series 11), 396x484 (Series 9), 368x448, 312x390. Plain watch screens, no device frame. Not yet templated.
- **App preview video (optional):** 15-30 s, up to 3 per size, portrait 886x1920 for iPhone (check the current size table), H.264 or ProRes 422, 30 fps max, under 500 MB, only footage of the app (no people, no price, no "best" claims). First 3 seconds decide: it auto-plays muted.
- **Storyboard (30 s):** 0-3 s Home rings fill, caption "Know when to push" / 3-9 s log two sets, rest timer / 9-15 s snap a meal, macros appear / 15-21 s Watch workout / 21-26 s Progress PR / 26-30 s Paya icon + "Free to start". Record on device (Control Centre screen recording), cut in iMovie.
- Localise: App Store Connect lets each language have its own set. English, Azerbaijani (Azerbaijan storefront), Turkish. Check the Azerbaijani listing is an allowed localisation for your storefront setup.

## 4. Benchmark of top listings (pattern level, from memory; verify)
- Whoop / Oura / Gentler Streak / Bevel: dark or soft canvas, one big ring or score per slide, short promise headline, little UI clutter. Lesson: one hero metric per slide.
- Strong / Hevy: real workout screen, lots of white space, headline on the job ("Log fast"). Lesson: show the logger, plainly.
- Strava: bright social proof and maps. Not our fit; avoid people photos and fake social.
- Finch: character art, warm colour. Lesson: personality helps; Paya has none yet, consider a ring-based mascot only if brand wants it.
- Common to winners: 4-6 word headlines, 1 colour per slide, device frame optional, first slide = benefit not feature.
Gap Paya can own: recovery + lifting + food in one place, localised AZ/TR, one-time price.

## 5. Colour and type system
- Canvas #0A0E1A. Slide glow = tab token: Train #FF6B3D, Nutrition #FFB547, Health #8B7BF7, Progress #4AE68A, Recovery/Home #3DD6C8, Vitals #FF5A8A (watch).
- Text: white headline 118 px bold (~SF Pro Display Heavy), subhead 50 px at 78% white (the same secondary value the app uses). Pill chips use dark text on colour (canvas #0A0E1A), as the app does.
- Font: system font stack (SF on Mac). Linux preview uses Inter. Rendering on the owner's Mac gives SF; check Azerbaijani letters (ə, ı, ş, ğ) look right.
- Device frame is pure CSS (rounded body, Dynamic Island, side buttons). It is a generic phone, not a copy of Apple artwork.

## 6. App icon
See icon_check.md. Files pass all technical checks. Critique: strong teal ring and white pulse on navy; but the ring+heartbeat symbol is generic. Test an orange variant and a monogram variant with Product Page Optimization before changing.

## 7. Do and don't
Do: show real screens only; label AI results as estimates; keep subheads factual; mark features that need Pro; match the language of the UI to the headline.
Don't: medical claims ("diagnose", "prevent", "treat", "detect illness", "safe range"); promise results ("lose 5 kg"); name competitors; show ratings, reviews, awards or download counts that do not exist (the contact sheet has none); show a price or "free forever"; fabricate data that looks like a user; use Apple trademarks as a logo; add a notch or buttons that differ from a real phone; let any PLACEHOLDER image leave this folder.
Open claims to verify before upload: "no tracking, no ads" (match privacy policy and App Privacy label), "AI" availability, Live Activity/widgets, "cycle" support (docs say only a training-adjust engine exists, no logging).

## 8. Files
slides.json (order, colours, which screen), captions/{en,az,tr}.json (copy), generate.html (template), render.js (Playwright), sheet.html (listing preview), captures/ (owner drops real PNGs), out/ (rendered). Run via tools/make_store_images.command.
