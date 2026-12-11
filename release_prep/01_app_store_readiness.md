# Paya: App Store readiness (audit dated 2026-12-11)
Read-only audit. Code was NOT compiled. Apple rules checked: Guidelines 1.4.1, 3.1, 4.2, 4.8, 5.1.1(v), 5.1.2(i) (Nov 2025: must disclose and get permission before sharing personal data with third-party AI), 5.1.3; Xcode 26 / iOS 26 SDK mandatory since 28 Apr 2026; new age-rating questionnaire (13+/16+/18+); EU DSA trader status.

## (a) Checklist
| # | Item | Status | Evidence |
|---|---|---|---|
| 1 | App privacy manifest (main app) is valid and correct | **FAIL** | `Paya/PrivacyInfo.xcprivacy`: Email, UserID, CoarseLocation, OtherUserContent dicts are nested INSIDE the Health "Purposes" array; Fitness/Body/PreciseLocation/Name sit outside the array. Parses as a plist but wrong. Apple reads only a broken Health entry. |
| 2 | Manifest lists all collected data | **FAIL** | Missing: Photos/Videos (progress + meal photos), Audio (voice, if sent), Sensitive Info/medications, Other health (sleep, symptoms), Usage data none. Declares CoarseLocation AND PreciseLocation. |
| 3 | Required-reason APIs | PASS (partly UNKNOWN) | UserDefaults CA92.1 declared in all 4 manifests. Grep hits for file timestamps/uptime: `ImageCache.swift`, `DailyRoutineCard.swift`, `LifestyleReminderScheduler.swift`, `WeatherService.swift`. Check each for `creationDate`/`modificationDate` (add `NSPrivacyAccessedAPICategoryFileTimestamp`, reason C617.1 or 3B52.1) and `systemUptime`/disk space. Widgets share an app group: reason CA92.1 is fine. |
| 4 | Health usage strings | PASS | `Paya/Info.plist` + pbxproj lines 663-664 (Watch: 750-751). Say "wellness, not medical advice". Cause a mismatch risk, see #5. |
| 5 | Duplicate/conflicting Info.plist strings | **FAIL (minor)** | `GENERATE_INFOPLIST_FILE = YES` plus `INFOPLIST_FILE = Paya/Info.plist` (pbxproj 655-656). Camera, Health, Speech strings differ between the two (e.g. Info.plist Speech says text goes to Gemini, pbxproj says audio goes to Apple). Delete one copy. |
| 6 | Other purpose strings (camera, mic, speech, BT, location, motion, calendar, photos) | PASS | All present in `Paya/Info.plist`. No NSPhotoLibraryAddUsage needed unless saving to Photos. |
| 7 | Always-location | WARN | `NSLocationAlwaysAndWhenInUseUsageDescription` + `AirQualityLocationMonitor.swift:58-60` (significant-change). Optional, off by default, good. Reviewer may ask why; covered in review notes. No `location` background mode needed. |
| 8 | Background modes | PASS | iOS: `bluetooth-central` (used for BLE HR strap). Watch: `workout-processing`, `smart-alarm` (`PayaWatch Watch App/Info.plist`, `SmartAlarmSession.swift`). Both justified. Health background-delivery entitlement present: keep, HealthKit observers must be used. |
| 9 | Entitlements | PASS | HealthKit, Sign in with Apple, time-sensitive notifications, app group (`Paya.entitlements`). Family Controls deliberately off. Confirm every capability is enabled on App IDs in the developer portal (UNKNOWN). Time-sensitive: used for what? Review may ask; remove if not needed. |
| 10 | HealthKit not used for ads, not sold | PASS | Privacy policy: not sold, no tracking. |
| 11 | Account deletion (5.1.1(v)) | PASS | `SettingsView.swift:655-870`, `SupabaseClient.swift:264` calls Edge Function `delete-account`. UNKNOWN: confirm function is deployed and works for Apple-sign-in users (Apple token revocation is required for Sign in with Apple accounts: revoke via Apple REST API). |
| 12 | Sign in with Apple | PASS | `AuthGateView.swift:71` (4.8). Email login also exists. "Continue without account" exists: good for review. |
| 13 | Restore purchases | PASS | `PaywallView.swift:237`, `PurchaseManager.swift:206` |
| 14 | Paywall text | **FAIL** | "Your data is never sold or shared" (PaywallView ~line 130) conflicts with AI sharing (Gemini/Anthropic), Supabase, Open-Meteo. Reword to "never sold". One-time $14.99 purchase, so subscription auto-renew text (3.1.2) not needed. Make sure price shows from `product.displayPrice`. |
| 15 | Privacy / Terms links in app | WARN | Paywall uses `.../Paya/privacy` and `/terms` (no `.html`, PaywallView 257, 264). GitHub Pages serves both, but docs list `.html`. Use one form everywhere. Also add link in Settings (UNKNOWN). |
| 16 | Privacy policy text matches app | **FAIL** | `website/privacy.html:42` says AI features and voice logging "are not included in the current version". The app has them. Reviewer will read it. Rewrite, then sync `docs/privacy.html` (docs/ and website/ differ). |
| 17 | Support URL / contact | WARN | `website/support.html` uses personal Gmail. OK for review, but a role address on the Remiton domain looks better. Must be a live page. |
| 18 | Medical disclaimers | PASS | `MedicalDisclaimerFooter.swift`, used in Health, Medications, AskPaya. Add disclaimer on first onboarding screen too (UNKNOWN). Medication reminders and flare-risk are the 1.4.1 risk areas. |
| 19 | AI consent (5.1.2(i)) | PASS (verify) | `SettingsView.swift:357` toggle `hasConsentedToExternalAI` and consent dialog before coach. Verify: consent must name the provider (Google Gemini), say what is sent (meal photos, text, voice transcript, health context) and appear BEFORE first send, not only buried in Settings. Camera/speech strings already name Gemini: good. |
| 20 | Hard-coded secrets | WARN | Supabase URL in `SupabaseClient.swift:22` and anon key via xcconfig: fine (anon key is public by design, RLS must be on). Gemini key is server-side: good. Settings still offers user Claude/Gemini/USDA keys: fine, but then a reviewer can't use AI without keys; the Edge Function path must work. |
| 21 | Debug-only code | PASS | Promo code is `#if DEBUG`. `MockAppleAuthService.swift` must not be reachable in Release (UNKNOWN, grep it). |
| 22 | Bundle IDs | PASS | `Paya.Paya`, `.watchkitapp`, `.watchkitapp.complications`, `.PayaWidgets`. Unusual (not reverse-DNS) but legal. Cannot change after first upload. |
| 23 | Version / build | PASS | 1.0 (51) all targets match. Next uploads need a higher build. |
| 24 | App icon | PASS (UNKNOWN) | iOS: 1024 light, dark, tinted (`AppIcon.appiconset`). Watch: 1024 only: fine for Xcode 15+. Must be opaque RGB, no alpha, no rounded corners: files are RGB, good. Check Dark/Tinted look right. |
| 25 | Launch screen | PASS | `UILaunchScreen_Generation = YES` |
| 26 | Orientation | WARN | All four orientations on iPhone. If UI is portrait-only, restrict. |
| 27 | iPad support | **WARN** | `TARGETED_DEVICE_FAMILY = "1,2"` (pbxproj 686). iPad needs 13" screenshots and a layout that works; reviewers test on iPad. Choose iPhone-only (`1`) unless tested. |
| 28 | Mac / Vision | UNKNOWN | No Catalyst/visionOS flags. Default "iPhone app on Apple silicon Mac / Vision Pro" is likely ON. HealthKit does not exist on Mac. Untick in App Store Connect Pricing and Availability. |
| 29 | Minimum OS | **WARN** | `IPHONEOS_DEPLOYMENT_TARGET = 26.5` (pbxproj 571). Only iPhone users on iOS 26.5+ can install. As of Dec 2026 that is a fraction of users, and TestFlight testers on 26.0-26.4 cannot install. Also your Watch target is watchOS 10.0 (inconsistent). Confirm intent; recommended 18.0 or 26.0 (verify code compiles; `@Observable`, Live Activities need 17+). |
| 30 | Export compliance | PASS | `ITSAppUsesNonExemptEncryption = NO` in plist and pbxproj. HTTPS only. |
| 31 | Xcode/SDK | UNKNOWN | Must build with Xcode 26+ (rule since 28 Apr 2026). Almost surely true given target 26.5. |
| 32 | Live Activity, widgets, complications | PASS | `NSSupportsLiveActivities = true`. Complications/widgets plists are plain. Watch app has no own `CFBundleShortVersionString` in plist: build setting covers it. |
| 33 | Demo account | UNKNOWN | "Continue without account" works. For cloud sync/AI/Pro, create a real test user in Supabase and a Pro grant via `user_roles` (reviewer cannot buy Pro without sandbox, which works anyway). |
| 34 | DSA trader status (EU) | UNKNOWN | Owner must declare trader/non-trader in App Store Connect. Company (REMITON LTD) = trader: needs address, phone, email shown publicly in EU. Without it the app is not distributed in the EU. |
| 35 | Stray build output in repo | WARN | `build2/`, `build3/`, `Untitled.swift`, `GenerateIcons.swift.rtf` committed. Not shipped, but clean up. |

## (b) Fixes
### Code / file changes (developer)
1. `Paya/PrivacyInfo.xcprivacy`: rewrite. One top-level `NSPrivacyCollectedDataTypes` array, each type its own dict (see (c) label table). Remove nesting error. Pick Coarse OR Precise location (you send coordinates to Open-Meteo; declare Coarse if rounded, else Precise). Add Photos, Health, Fitness, Other User Content, Sensitive Info, Name, Email, User ID. Keep `NSPrivacyTracking=false`.
2. Required-reason APIs: grep `creationDate|contentModificationDate|attributesOfItem|systemUptime|volumeAvailableCapacity|ProcessInfo.*systemUptime` in `ImageCache.swift`, `DailyRoutineCard.swift`, `LifestyleReminderScheduler.swift`, `WeatherService.swift`; add matching categories to the manifest.
3. `Paya.xcodeproj/project.pbxproj` 655-672 vs `Paya/Info.plist`: keep one source for usage strings. Keep the Info.plist copies and delete the `INFOPLIST_KEY_NS*Usage` lines (or the reverse).
4. `PaywallView.swift` (~line 130 "never sold or shared"): change to "Your data is never sold." Update privacy link to `.html` form (lines 257, 264). Add Terms/Privacy links to Settings and login screen.
5. `website/privacy.html:42` and `docs/privacy.html`: remove "not included in current version"; describe AI, voice, camera, Supabase, Open-Meteo, data retention, deletion; list contact. Publish both copies identical.
6. `TARGETED_DEVICE_FAMILY` (pbxproj 686): set to `1` unless iPad tested.
7. `IPHONEOS_DEPLOYMENT_TARGET` (pbxproj 571): lower to 18.0 or 26.0 if the owner wants reach.
8. Account deletion: add Apple token revocation to the `delete-account` Edge Function (`supabase/functions/delete-account`) for Sign in with Apple users.
9. AI consent sheet: ensure it is shown at first use of coach/food-photo/voice-to-AI, names Google Gemini (and Anthropic if used), lists what is sent, and has Allow / Not now.
10. Confirm `MockAppleAuthService` is compiled out of Release.

### Owner clicks (App Store Connect / portal)
- Create the app record (bundle id `Paya.Paya`); create IAP `com.paya.pro.lifetime` ($14.99, non-consumable), with review screenshot + localization (EN, AZ, TR).
- Agreements, Tax, Banking: accept Paid Apps agreement, add bank/tax.
- Declare DSA trader status. Fill App Privacy answers, age rating, export compliance, content rights.
- Untick Mac and Vision Pro availability.
- Enter Privacy Policy URL, Support URL, review notes, demo account.
- Complete the new age rating questionnaire (otherwise submission is blocked).
- Add a Supabase test user for review (set password, put in Review Notes).
- Add screenshots: 6.9" iPhone (required), Watch (required if the watch app is included; 1 set), 13" iPad only if iPad is on.

## (c) App Store Connect pack
**Name options (<=30):** `Paya: Train, Eat, Recover` (25) / `Paya Fitness & Health` (21) / `Paya Training Log` (17). Recommended: `Paya: Train, Eat, Recover`.
**Subtitle (<=30):** `Lifting, nutrition, recovery` (28)
**Promotional text (<=170):** `Log workouts on iPhone and Apple Watch, track meals and macros, and see a daily readiness score from Apple Health. One calm place for training and recovery.` (about 160)
**Keywords (<=100):** `workout,gym,lifting,strength,macros,calorie,nutrition,HRV,sleep,recovery,readiness,tracker,heart rate` (about 100: re-count when pasting)
**Categories:** Primary Health & Fitness; Secondary Lifestyle (or Sports).
**Copyright:** `2026 REMITON LTD`
**What's New (1.0):** `Welcome to Paya. Log workouts, meals and recovery in one place, with Apple Watch support, widgets and a daily readiness score.`
**URLs:** Support `https://eminhuseyn313.github.io/Paya/support.html`; Privacy `.../privacy.html`; Terms `.../terms.html`; Marketing `https://eminhuseyn313.github.io/Paya/`. (Better: custom domain once bought.)

**Description (EN):**
```
Paya brings your training, nutrition and recovery into one calm place.

TRAIN
- Log sets, reps and weight on a fast gym-friendly screen with a smart rest timer
- Build your own programs and use the exercise library with muscle maps
- Overload suggestions in real gym increments
- Volume, personal records and history at a glance
- Apple Watch app: log sets from your wrist and see live heart rate

EAT
- Log meals with calories, protein, carbs and fat
- Barcode scanner and food search
- Daily targets that adapt to training and rest days
- Water and supplement tracking

RECOVER
- Apple Health sleep, heart rate, HRV and steps feed a daily readiness score, with the reason shown
- Body weight and measurement trends, progress photos
- Optional symptom, soreness and medication reminders

ASK PAYA (optional)
- An AI coach answers training and nutrition questions. It is off until you allow it, and it works only with the information you choose to share.
- On-device suggestions work without any AI service.

YOURS
- Works without an account. Sign in with Apple or email only if you want cloud backup.
- Delete your account and cloud data any time in Settings.
- Widgets, Live Activity and Apple Watch complications.
- English, Azerbaijani and Turkish.

PAYA PRO: one-time purchase, no subscription. Unlock AI coaching, advanced analytics, unlimited history and more.

Paya provides wellness and fitness information only. It is not a medical device and does not diagnose, treat or prevent any condition. Talk to a doctor before changing your training, diet or medication.
```
(Keep final text consistent with real features; remove anything not shipped.)

**Age rating (new questionnaire):** Violence: none. Sexual content: none. Profanity: none. Horror: none. Alcohol/tobacco/drugs references: none. Gambling: none. Contests: none. Unrestricted web access: No. User-generated content / chat: No. Medical or wellness topics: **Yes, wellness/health information** (answer "infrequent/mild"; not medical diagnosis). Health or wellness topics: Yes. Parental controls / age assurance: No. Expected result 4+ or 9+/12+ depending on the medical answer; accept what Apple computes. Do not choose "Made for Kids".

**App Privacy labels** (all "linked to user" only when signed in; "Used for tracking": No for everything; purpose: App Functionality unless noted):
| Data type | Collected | Notes |
|---|---|---|
| Health (sleep, HRV, HR, SpO2, temp, symptoms) | Yes | Cloud backup + AI if allowed |
| Fitness (workouts, exercise) | Yes | |
| Body (weight, measurements) | Yes | under Health & Fitness |
| Contact Info: Name, Email | Yes | Account |
| Identifiers: User ID | Yes | Supabase user id |
| Location: Coarse (Precise if not rounded) | Yes | Weather/air quality (Open-Meteo); not stored by Paya. If never stored/sent to your server and only sent to a third party for a request, still declare. |
| Photos or Videos | Yes if progress photos/meal photos leave device (meal photo to Gemini): declare |
| Audio data | Only if dictation audio is sent to your server/AI. Apple speech: on Apple. Declare if you proxy it. |
| Sensitive Info (medications) | Yes if backed up |
| Other User Content (food logs, notes) | Yes | |
| Purchases | Apple handles; not collected by you |
| Usage / Diagnostics / Advertising | No (confirm no analytics/crash SDK) |
Third-party AI (Gemini) is a "third-party partner": mention in the privacy policy. Data not used for tracking, not sold.

**Export compliance:** Uses encryption: Yes (HTTPS only) but exempt: standard OS encryption only, no proprietary algorithms. `ITSAppUsesNonExemptEncryption=NO` is already set, so no per-build question. Not available in France: not applicable (exempt).

**Review notes (paste):**
```
Paya is a fitness and wellness tracker (not a medical device). 
NO ACCOUNT NEEDED: tap "Continue without account" on the first screen to see all core features.
OPTIONAL ACCOUNT (cloud backup, AI coach): email <DEMO_EMAIL> / password <DEMO_PASSWORD>, or use Sign in with Apple. This user has Paya Pro enabled.
HEALTHKIT: tap "Allow" for Health access. Without an Apple Watch or health data the app still works: Settings > Health > use manual entry; sleep, weight, steps can be added in the Health app on the device (Health > Browse > Add Data). Apple Watch app is optional: it shows readiness and logs sets; no watch is required to review the iPhone app.
AI COACH: optional. Off by default. The first time you use it a consent screen asks to share your question and limited context with Google Gemini through our Supabase Edge Function (our server; the API key is never in the app). Accept to test; decline and the app falls back to on-device suggestions.
SUPABASE: used for sign-in, cloud backup and the Edge Function. Account deletion: Settings > Account > Delete Account (deletes cloud data immediately).
LOCATION: used only for weather/air quality. "Always" location is optional (air-quality alerts, off by default).
BLUETOOTH: only for an external heart rate strap; not required.
PURCHASE: "Paya Pro - Lifetime" is a one-time non-consumable. Restore Purchase is on the paywall.
CONTACT: <NAME>, <PHONE>, <EMAIL>
```

## (d) Top 10 rejection risks
1. **5.1.2(i) AI sharing without clear consent.** Fix: pre-use consent naming Gemini, what is sent, Allow/Not now; mention in privacy policy.
2. **Privacy policy mismatch (privacy.html:42) / App Privacy labels vs manifest.** Fix: rewrite policy, rewrite manifest, match labels.
3. **Broken privacy manifest** (ITMS-91xxx warnings or review flag). Fix item 1 and 2 in (b).
4. **1.4.1 / 5.1.3 health claims.** Medication reminders, flare-risk and readiness need visible "not medical advice". No "diagnose/detect". Keep Info.plist and description wording wellness-only.
5. **5.1.1(v) account deletion incomplete** (Apple identity not revoked). Fix item 8.
6. **2.1 App completeness / reviewer cannot test** (no demo, HealthKit empty, AI offline, Edge Function down or not deployed). Fix: demo user, review notes, deploy and test `coach` and `delete-account` functions before submit.
7. **Paywall inaccuracy** ("never sold or shared", 3.1.1/2.3). Missing price/IAP not approved in same submission. Fix: reword; attach IAP to version.
8. **5.1.1 permissions overreach**: Always location, Calendar, Motion, Bluetooth, Speech. Each string must match a visible feature; ask just-in-time. Remove calendar/motion if weak.
9. **Minimum functionality / crashes at 26.5 only; iPad layout broken (4.2, 2.1).** Fix: iPhone only, test on a clean device; lower deployment target.
10. **Metadata / Guideline 2.3**: screenshots with features not in build, "AI" claims, personal Gmail only, DSA trader missing (EU removal), no real support page. Fix: use real screenshots, working URLs.

## (e) Timeline for a solo founder
1. Day 0: apply (b) code fixes; deploy Edge Functions; add demo user. Bump build; archive with Xcode 26+ ("2 Send to TestFlight" only after the owner says go).
2. Day 0-1: App Store Connect: create app, IAP, agreements, DSA, privacy answers, age rating, URLs.
3. Day 1: internal TestFlight (instant, up to 100 users). Test on a real iPhone + Watch: sign-in, delete account, purchase with sandbox, restore, HealthKit denied/empty states, AI declined.
4. Day 2-4: external TestFlight group: first build needs Beta App Review (about 1 day). Add test information and the same review notes. 5-20 friends, 1 week; fix crashes.
5. Day 7-10: final build. Add screenshots (6.9" iPhone + Watch), description, What's New. Attach IAP and the build. Submit for review (usually 24-48 h).
6. If rejected: read the message, fix, reply in Resolution Center (do not argue); resubmit same day.
7. On approval choose: manual release, then **Phased release over 7 days** (auto-updates only; new installs unaffected). Watch crashes in Xcode Organizer and Supabase logs. Pause phase if a bad bug shows.
8. Week 2: reply to reviews, plan 1.0.1.

Sources: Apple App Review Guidelines news (Nov 2025 AI rule): https://developer.apple.com/news/?id=ey6d8onl ; SDK minimums: https://developer.apple.com/news/upcoming-requirements/
