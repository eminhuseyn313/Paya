# Emin's steps (only you can do these)

Everything else is in the code. Do them in this order.

1. **Build** — Xcode: Stop. Double-click "1 Update Paya". In Xcode: Cmd+R. (Shift+Cmd+K only if Xcode shows strange errors.)
   If signing shows a red error about NFC or HealthKit: Signing & Capabilities → tick "Near Field Communication Tag Reading" and HealthKit "Background Delivery".
2. **Database** — double-click "4 Copy Database Setup" → Cmd+V in the Supabase page → RUN. (Gym Duo photos table, crew status, group challenges tables Dec 26.)
3. **Pro for you two** — double-click "6 Give Pro to Testers" → Cmd+V → RUN. Everyone signed up so far gets Pro, you get admin. Needed because the paywall is back on.
4. **AI server** — double-click "3 Setup AI Server". It asks the USDA key and Apple Sign-in keys, then puts the coach online. AI cards stay empty until this runs.
5. **Mənim şəklim** — after step 2: Gym Duo → sharing → turn on "Mənim şəklim".
6. **Facebook App ID** — developers.facebook.com → My Apps → Create app → copy the App ID → send it to Claude. Until then the Instagram Stories button stays hidden (Share and Copy work).
7. **App Store products** (only before the public release) — App Store Connect → Paya → Subscriptions → group "Paya Pro":
   - com.paya.pro.monthly — 4.99
   - com.paya.pro.yearly — 29.99, 7-day free trial
   - In-App Purchases → Non-consumable: com.paya.pro.lifetime — 79.99
8. **Your wife's phone** — she runs an old build. When you say "go", double-click "2 Send to TestFlight"; she updates from TestFlight.
9. **Apple push key** (optional, server dose reminders) — developer.apple.com → Keys → + → Apple Push Notifications. Not needed: phone reminders already work.
10. **Fitbit HRV** (optional) — Google Cloud project + Google Health API + iOS sign-in client. Only if you use a Fitbit.
11. **Screenshots** — send them after the test list.
