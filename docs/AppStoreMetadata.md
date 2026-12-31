# Paya — App Store Metadata

Use this when filling out App Store Connect.

---

## App Name
Paya — Fitness Tracker

## Subtitle (30 chars max)
Train Smart. Recover Smarter.

## Category
Primary: Health & Fitness
Secondary: Lifestyle

## Price
Free (with In-App Purchases: Paya Pro Yearly $29.99 with 7-day free trial, Paya Pro Monthly $4.99, Paya Pro Lifetime $79.99 — US base prices; regional prices set in App Store Connect. Verify before release.)

## Privacy Policy URL
https://eminhuseyn313.github.io/Paya/privacy.html

## Terms of Service URL
https://eminhuseyn313.github.io/Paya/terms.html

## Support URL
mailto:eminhuseyn313@gmail.com

---

## Description (4000 chars max)

Paya is a science-backed fitness companion that brings together workout tracking, nutrition logging, health analytics, and AI coaching — all in one app.

Paya has a generous free tier: logging, Apple Watch, HealthKit sync and safety alerts stay free. Paya Pro adds the AI coach, deep analytics and the full weekly report. Choose yearly (7-day free trial), monthly, or pay once for lifetime.

TRAIN WITH PURPOSE
• Log workouts with exercise library (250+ exercises with demo images)
• Track sets, reps, weight, RPE, and rest times
• Science-based program generation (PPL, Upper/Lower, Full Body)
• Progressive overload tracking and plateau detection
• Estimated 1RM calculations (Epley, Brzycki formulas)
• ACWR (acute:chronic workload ratio) monitoring
• Volume alerts for overtraining or detraining
• Live heart rate via Bluetooth HR monitors

EAT WITH CLARITY
• AI-powered food estimation — type, speak, or photograph a meal
• Barcode scanning via OpenFoodFacts
• Full macro + micronutrient tracking (14 nutrients)
• Personalized calorie targets based on your goal and activity
• Chrono-nutrition insights — meal timing optimization
• Regional food databases (Azerbaijani, Turkish, Russian cuisines)
• Supports any cuisine and language

RECOVER WITH DATA
• Apple Health integration (sleep, steps, heart rate, HRV, blood glucose, menstrual cycle, wrist temperature)
• Readiness score based on HRV, RHR, and sleep quality
• Sleep debt tracking with recovery recommendations
• Cycle-aware training adjustments for menstrual cycle phases
• Blood glucose trend insights and glycemic response tracking
• Symptom and flare-day logging for chronic conditions
• Flare forecasting engine with 24-48h predictive alerts

UNDERSTAND YOUR BODY
• Correlation engine linking sleep, nutrition, and performance
• Body recomposition tracking (weight + strength trends)
• Progress photos with timeline view
• AI-powered coaching digest and daily narrative briefing
• Trend journal with personal health narrative
• Blood pressure, medication, and supplement tracking
• Closed-loop experiments to test lifestyle changes

APPLE WATCH
• Readiness glance with circular score ring
• Live workout tracking with heart rate
• Water logging
• Guided breathwork (4s-in/6s-out with HRV measurement)
• Quick morning check-in from your wrist
• Complications for readiness score

PRIVACY FIRST
• All data stored locally on your device by default
• Optional cloud backup with account creation (Supabase, AWS-hosted)
• No analytics, no ads, no tracking
• API keys stored in iOS Keychain
• Optional AI features require your own API key
• Sign In with Apple supported
• Use the app without an account — your choice

PAYA PRO (optional: yearly with 7-day free trial, monthly, or lifetime)
• AI coach (60 messages a month; 5 free)
• Deep analytics and correlations
• Full weekly report and Month Wrapped
• Doctor Report PDF
• Progress photos

Subscriptions renew automatically unless cancelled at least 24 hours before the period ends. Payment is charged to your Apple ID. Manage or cancel in Settings > Apple ID > Subscriptions.
Terms of Use: https://eminhuseyn313.github.io/Paya/terms.html
Privacy Policy: https://eminhuseyn313.github.io/Paya/privacy.html
<!-- QA Dec 31: .html, same as the in-app links -->

---

## Keywords (100 chars max, comma-separated)

fitness,workout,tracker,nutrition,calories,protein,health,gym,strength,training,recovery,AI,coaching

---

## Promotional Text (170 chars, can be updated without review)

Science-backed workout tracking, AI nutrition analysis, and recovery insights — free to start, with optional Paya Pro. Your data is never sold.

---

## App Store Review Notes

Paste this in the "Notes for Review" field in App Store Connect:

```
AUTHENTICATION
The app supports Sign In with Apple, email/password, and local-only
guest mode (no account required). You can test any path:

  Option A — Sign In with Apple: tap "Continue with Apple" on the
  auth screen.

  Option B — Guest mode: tap "Try it without an account" on the
  auth screen. All features work locally; cloud sync, Gym Duo and
  group challenges are disabled.

  Option C — Email: use these demo credentials:
    Email: <demo account email>        <- owner: replace
    Password: <demo account password>  <- owner: replace

After signing in, complete the short onboarding (under a minute
with any values).

TESTING IN-APP PURCHASE
The app uses StoreKit 2: auto-renewing subscriptions Paya Pro Yearly
(com.paya.pro.yearly, 7-day free trial) and Paya Pro Monthly
(com.paya.pro.monthly) in the group "Paya Pro", plus a non-consumable
Paya Pro Lifetime (com.paya.pro.lifetime).
Paywall: Settings > Paya Pro > Upgrade to Paya Pro. Restore purchases,
Terms and Privacy are on the paywall; Restore and Manage subscription
are also in Settings > Paya Pro.
In sandbox, test purchase and restore using a sandbox Apple ID.

AI FEATURES
On-device Apple Intelligence writes AI text on the phone where the
device supports it; nothing leaves the phone for that.
Optional cloud AI features (AI weekly brief, session advisor, program
review, Gym roadmap, AI health brief, AI food import from text or a
recipe link, Daily health consultant) use Google Gemini through
Paya's own Supabase server function, which holds the Gemini key. The
app contains no AI key. Before anything is sent, a dialog names
Google Gemini and says what is sent; nothing is sent until the user
taps Allow. "Allow External AI" in Settings turns it off. Meal photos
and spoken food are handled on the phone and are not sent to Google
in this version. Free tier: 5 cloud AI messages a month; Pro: 60.

GYM DUO AND GROUP CHALLENGES
Optional, needs an account. People join only with an invite code.
Members see each person's chosen display name, the activity each
person chooses to share and an optional small photo. Every person
can be blocked and reported in the app; reports are reviewed by the
developer. The Terms of Use forbid objectionable content.

HEALTH DATA
The app reads HealthKit data: steps, heart rate, HRV, sleep, weight,
blood glucose, menstrual flow, and wrist temperature — to provide
recovery scoring, cycle-aware training, and glucose trend insights.
The app writes completed workouts and body weight to HealthKit.
HealthKit data is never sold or shared with third parties (except when the
user explicitly uses AI features with consent enabled).

CLOUD SYNC
Account holders' data syncs to Supabase (AWS-hosted). Supabase Row
Level Security ensures each user can only access their own data.
Guest mode users have no cloud data at all.

HEALTH DISCLAIMER
A health disclaimer is shown during onboarding and in Settings.
The app is a fitness tracker, not a medical device. Blood glucose
insights, menstrual cycle adjustments, and HRV analysis are for
informational purposes only.

BLUETOOTH
The app connects to Bluetooth heart rate monitors during workouts.
Background Bluetooth is declared for live HR during active sessions.

LOCATION
Location is used to fetch weather/UV/air quality data from Open-Meteo
(open-source, no tracking). Optional background air quality alerts
require Always location permission (off by default, user must opt in).

```
<!-- QA Dec 31: "PROMO CODES" note removed: promo codes never grant Pro in release builds (PurchaseManager S-16). -->

---

## Screenshot Requirements

You need screenshots for these device sizes:
1. **iPhone 16 Pro Max** (6.9") — 1320 × 2868 px — REQUIRED
2. **iPhone 16 Pro** (6.3") — 1206 × 2622 px — or use 6.9" scaled
3. **iPad Pro 13"** (if supporting iPad) — 2064 × 2752 px

Recommended screenshot sequence (5-8 screenshots):
1. Dashboard / Readiness score — "Your morning at a glance"
2. Workout logging — "Track every set with science"
3. Nutrition / food photo — "Snap a photo, get the macros"
4. Analytics / correlations — "See what moves the needle"
5. Apple Watch — "Recovery insights on your wrist"
6. Progress photos / body recomp — "Track real progress"
7. AI coaching digest — "Coaching that knows your data"
8. Paywall — "One price. Forever."

---

## Age Rating Questionnaire

- Unrestricted Web Access: No
- Gambling / Contests: No
- Medical/Treatment Information: No (fitness tracking only)
- Profanity or Crude Humor: No
- Alcohol, Tobacco, or Drug Use: No
- Simulated Gambling: No
- Horror/Fear Themes: No
- Sexual Content: No (body photos are user's own progress photos)
- Graphic Violence: No

**Result: 4+ rating**

---

## App Privacy (Nutrition Labels)

In App Store Connect → App Privacy:

**Data Used to Track You: None**

**Data types collected:**
- Health & Fitness → used for App Functionality → linked to identity (if account created)
- Fitness → used for App Functionality → linked to identity (if account created)
- Body → used for App Functionality → linked to identity (if account created)
- Photos → used for App Functionality → linked to identity (Gym Duo "My photo", optional, uploaded; progress and meal photos stay on the phone)
- Precise Location → used for App Functionality → not linked to identity (sent to Open-Meteo, not stored)
- Name → used for App Functionality → linked to identity (if account created)
- Email Address → used for App Functionality → linked to identity (if account created via email)
- User ID → used for App Functionality → linked to identity (Supabase auth)

Note: Guest mode users have no linked data at all — but the nutrition
label must reflect the maximum data collection when an account exists.
