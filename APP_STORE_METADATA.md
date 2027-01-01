# Paya — App Store Connect Metadata

Everything you need to fill in App Store Connect for submission.

---

## App Information

- **App Name:** Paya: Workout & Health Tracker  (30 characters; the words help search. If App Store Connect already holds the name "Paya", change it in App Information.)
- **Subtitle:** Training, nutrition & recovery  (30 characters)
- **Bundle ID:** Paya.Paya
- **SKU:** paya-fitness-2026
- **Primary Language:** English (U.S.)
- **Category:** Health & Fitness
- **Secondary Category:** Lifestyle
- **Content Rights:** Yes, it contains third-party content, and I have the rights. (Exercise photos come from Wikimedia Commons under CC licenses, credited in the app; the free-exercise-db pictures are public domain. Check the license of the talktofit 3D exercise clips before you tick this.)
- **Age Rating:** answer the questionnaire in the Age Rating section below

---

## Pricing

- **Price:** Free (Freemium)
- **In-App Purchases (subscription group "Paya Pro"):**
  - `com.paya.pro.yearly` — Paya Pro Yearly — auto-renewing, 1 year, 7-day free trial (intro offer). US base $29.99. Level 1.
  - `com.paya.pro.monthly` — Paya Pro Monthly — auto-renewing, 1 month, no trial. US base $4.99. Level 2.
  - `com.paya.pro.lifetime` — Paya Pro Lifetime — Non-Consumable. US base $79.99.
  - Family Sharing OFF for all three. Billing Grace Period ON. Set regional prices by hand (Azerbaijan, Turkey, CIS cheaper). Verify every price in App Store Connect.
  - Each product needs a review screenshot of the paywall showing the real price.
  - Terms of Use (EULA) and Privacy Policy links must be in the app and in the metadata.
- **Availability:** All territories

---

## Version Information

- **Version:** 1.0
- **Build:** pick the newest TestFlight build (the one made on Jan 1, 2027 or later). Older builds lack the go-live fixes.
- **Copyright:** 2027 Emin Huseynzade
- **Export compliance:** nothing to answer. The app already says it uses only standard encryption (ITSAppUsesNonExemptEncryption = NO).

---

## App Description

**Description (4000 chars max):**

Paya brings your training, nutrition and recovery into one calm place — and it starts working the moment you open it.

TRAIN
• Log sets, reps and weight with a fast, gym-friendly screen and a smart rest timer
• Your own training programs and an exercise library with muscle-map pictures
• Progressive overload suggestions in real gym increments (2.5 / 5 kg)
• Volume, personal records and history at a glance
• Apple Watch companion: log sets from your wrist, live heart rate

EAT
• Log meals with calories, protein, carbs and fat
• Barcode scanner and food search
• Macro targets that adapt to training and rest days
• Water and supplement tracking

RECOVER
• Apple Health sleep, heart rate, HRV and steps feed a readiness score — with the reason shown
• Body weight and measurement trends, progress photos
• Optional symptom, soreness and medication-reminder tracking

YOURS
• Works without an account. Create one to back up and restore on a new phone
• Sign in with Apple supported
• No ads, no tracking, no analytics SDKs
• Delete your account and cloud data any time from Settings

Paya is a wellness and fitness tool, not a medical device, and does not provide medical advice.

Paya Pro is optional. Logging, Apple Watch, HealthKit sync and safety alerts are free, with 5 AI coach messages a month. Paya Pro (yearly with a 7-day free trial, monthly, or one-time lifetime) adds the AI coach (60 messages a month), deep analytics, the full weekly report, Doctor Report PDF and progress photos.

Subscriptions renew automatically unless cancelled at least 24 hours before the period ends. Payment is charged to your Apple ID. Manage or cancel any time in Settings > Apple ID > Subscriptions.

Terms of Use: https://eminhuseyn313.github.io/Paya/terms.html
Privacy Policy: https://eminhuseyn313.github.io/Paya/privacy.html
<!-- QA Dec 31: same .html addresses as the in-app links and the URL table below -->

---

**Keywords (100 chars max, comma-separated):**

```
gym,fitness,strength,weightlifting,macros,calories,protein,readiness,HRV,sleep,log,planner,AI,watch
```

(Words already in the name and subtitle are indexed by Apple, so they are not repeated here.)

---

**Promotional Text (170 chars, can be updated without review):**

```
Log workouts fast, track macros and see a readiness score from your Apple Watch data. Free to start, with optional Paya Pro for the AI coach.
```

---

**What's New (for v1.0.0):**

```
Welcome to Paya!

• Fast workout logging with smart rest timer and progressive overload
• Nutrition logging with barcode scanner and macro targets
• Apple Health + Apple Watch readiness and recovery insights
• Sign in with Apple, cloud backup and restore
• Optional Paya Pro: yearly with 7-day free trial, monthly, or lifetime
```

---

## App Review Information

**Sign-in required:** Yes (optional account). The app is fully usable without an account via "Continue without an account"; an account enables cloud backup/restore.

**Demo account** (make it first: in the app, tap sign up with email, use a mailbox you own, confirm it from the email, finish onboarding and log one workout so the reviewer sees data):
- Username: `review@<your-domain>`  ← replace
- Password: `<generated password>`  ← replace

**Review Notes:**

```
Paya is a fitness, nutrition and wellness tracker. It is not a medical device.

1. ACCOUNT: Use the demo account above, or tap "Try it without an account" on the first screen. Sign in with Apple is also offered. Delete Account is in Settings → Account (permanent; removes cloud data).

2. HEALTHKIT: Reads sleep, steps, active energy, heart rate, HRV, resting HR, respiratory rate, blood oxygen, VO2 max, wrist temperature, weight, body fat, blood glucose, menstrual flow and mindful minutes to compute a readiness score and trends. Writes body weight and workouts. Background delivery is used only for step-milestone notifications. The app works without Health access (manual logging).

3. IN-APP PURCHASES: Auto-renewing subscriptions Paya Pro Yearly (com.paya.pro.yearly, 7-day free trial) and Paya Pro Monthly (com.paya.pro.monthly) in the group "Paya Pro", plus a non-consumable Paya Pro Lifetime (com.paya.pro.lifetime). Free tier includes full workout and nutrition tracking and 5 AI coach messages a month. Paywall: Settings > Paya Pro > Upgrade to Paya Pro. "Restore purchases", Terms and Privacy are on the paywall; Restore and Manage subscription are also in Settings > Paya Pro. Use a sandbox account to test.

4. BLUETOOTH: Optional, for BLE heart-rate straps during workouts (central role).

5. CAMERA/PHOTOS: Barcode and nutrition-label scanning; progress photos stored on-device.

6. LOCATION: When-in-use only for local weather/UV/air-quality context. An optional, off-by-default "air quality alerts" setting uses Always location to notify when air quality is poor.

7. NETWORK: Supabase (account, backup, Gym Duo and group challenges), Open-Meteo (weather/air quality), OpenFoodFacts and USDA (food data; USDA through Paya's server), OpenStreetMap (place names), GitHub raw and Wikimedia Commons (exercise images), Hugging Face (public exercise list), Nager.Date (public holidays). No analytics, advertising or tracking SDKs.

8. AI: AI text is written on the phone by Apple Intelligence where the device supports it (nothing leaves the phone). Optional cloud AI features (AI weekly brief, session advisor, program review, Gym roadmap, AI health brief, AI food import from text or a recipe link, Daily health consultant) use Google Gemini. Before anything is sent, a consent dialog names Google Gemini and explains what is sent; nothing is sent until the user taps Allow, and "Allow External AI" in Settings turns it off. Requests go through Paya's own Supabase server function, which holds the Gemini key; the app contains no AI key. Health and training data goes only as rounded totals (no name, email or dates); the food import sends the meal text or recipe link the user typed. Meal photos and spoken food are handled on the phone (Apple Vision, Apple speech recognition) and are not sent to Google in this version. The free tier includes 5 cloud AI messages a month; Paya Pro includes 60.

9. GYM DUO / GROUP CHALLENGES (user-to-user, optional, needs an account): people join only with an invite code. Members see the display name each person chooses and the activity each person chooses to share, plus an optional small profile photo. Each person can be blocked and reported in the app; reports are reviewed by the developer. The Terms of Use forbid objectionable content.

10. HEALTH CLAIMS: Scores, forecasts and flare-risk figures are informational estimates and are labelled as not medical advice in onboarding, Settings and on the screens that show them.
```

**Contact:** eminhuseyn313@gmail.com

---

## App Privacy (Nutrition Labels)

Declare in App Store Connect → App Privacy. Paya does not track users. Everything below is **Linked to You** (it syncs to an account), used for **App Functionality** only, **not used for tracking**:

| Data Type (Apple category) | Notes |
|---|---|
| Contact Info → Email Address | account |
| Identifiers → User ID | account id |
| Health & Fitness → Health, Fitness | HealthKit-derived + logs |
| Body → (weight, height, measurements) under Health & Fitness/Sensitive Info | profile and trends |
| Sensitive Info → health conditions entered by the user | symptoms, medications |
| Photos or Videos | Gym Duo "My photo" (optional, uploaded and shown to crew/challenge mates); progress and meal photos stay on-device |
| Location → Precise & Coarse | weather/air quality (sent to Open-Meteo, not stored) |
| User Content → Other User Content | notes, logs, Gym Duo / challenge activity shared with members, reports |
| Contact Info → Name | the display name chosen for Gym Duo / challenges, profile name |
| Purchases → Purchase History | Pro status via StoreKit |

Audio is NOT collected in this version: voice logging uses Apple speech recognition on the phone, and the Gemini voice path is switched off (GeminiSwitch.enabled = false). If that switch is ever turned on, declare Audio Data. <!-- QA Dec 31 -->

---

## Screenshots Needed

Paya is iPhone only, so no iPad screenshots.

- **iPhone 6.9"**: 1320 × 2868 (or 1290 × 2796). Required. Apple shrinks these for smaller iPhones.
- **Apple Watch**: 422 × 514. Required because the app has a Watch app.
- 3 to 10 per size. Make them with "7 Make App Store Images" (style A, AZ + EN) from fresh screenshots of the new build.

Order (first 3 matter most, they show in search):
1. Home: readiness score with its reason
2. Workout: logging a set with the rest timer
3. Nutrition: a day's meals and macros
4. Recovery: sleep, heart rate and HRV
5. Progress: body weight and strength records
6. Gym Duo: training with a friend
7. Paya Pro: what Pro adds (real prices)

Also needed: one paywall screenshot per in-app purchase, for the review (App Store Connect → each product → Review Information).

---

## Age Rating (App Store Connect questionnaire)

- Violence, sexual content, nudity, profanity, horror, gambling, alcohol/tobacco/drugs: None
- Medical or treatment information: Infrequent/Mild (health scores and symptom logging, labelled as not medical advice)
- Unrestricted web access: No
- User-generated content: Yes (Gym Duo and challenges: display name, optional photo and shared activity; block and report are in the app)
- Messaging or chat: No
- Advertising: No
- Age assurance / parental controls: No

Apple works out the rating from these answers. It may be higher than 4+ because of user-generated content, which is fine.

---

## URLs Required

These pages are served by GitHub Pages from the `docs/` folder on the `main` branch. The Dec 31 privacy and terms updates are on the work branch and go live once they are on `main`:

| Field | URL |
|-------|-----|
| Privacy Policy | https://eminhuseyn313.github.io/Paya/privacy.html |
| Terms of Use | https://eminhuseyn313.github.io/Paya/terms.html |
| Support URL | https://eminhuseyn313.github.io/Paya/support.html |
| Marketing URL | https://eminhuseyn313.github.io/Paya/ (optional) |

The same URLs must be reachable from the in-app Settings → Privacy Policy / Terms rows (currently in-app text; keep it in sync with website/privacy.html and docs/privacy.html, which must stay identical).
