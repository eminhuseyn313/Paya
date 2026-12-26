# Paya security and privacy audit (read-only code review)

Date: 2026-12-11. Scope: iOS app, watchOS app, widgets, `supabase/` folder, git history (139 commits, all branches). Method: code and config reading plus git history search. Nothing was run or deployed. No Supabase project or external service was touched.

WARNING: `docs/` is served by GitHub Pages (see `.gitignore` note) and `docs/release/` is NOT ignored. Add `docs/release/` to `.gitignore` before the owner's "1 Update Paya" step, or this file (and the fix list) goes public.

## 1. Executive summary

**Verdict: SHIP WITH CONDITIONS.** No hard-coded service secret was found. The client design is sound: tokens are in the Keychain, there are no ATS exceptions, no http URLs, no web views, no Swift packages, no analytics SDKs, StoreKit 2 results are checked for `.verified`, and the Pro bypass lists are DEBUG-only.

Five things must be fixed or proven first:

1. **Row-level security cannot be verified.** The repo has no table or RLS SQL. The anon key ships in the app. If any table lacks RLS, all users' health data is readable by anyone.
2. **Auth deep link logs in on an unverified token and can wipe local data** (S-02).
3. **The AI coach is live in the UI** (it is not behind `FeatureFlags.externalAI`), sends health averages to Google Gemini via our server, and contradicts the published privacy policy (S-04). The coach function also has no per-user limit (S-03).
4. **Account deletion is incomplete**: no Sign in with Apple token revoke (App Review 5.1.1(v)), and "Clear All Data" skips many health tables (S-05).
5. **Privacy manifest** lacks the file-timestamp reason code (S-11).

## 2. Findings

Severity: C = Critical, H = High, M = Medium, L = Low. "Unverified" means the repo cannot prove it either way.

| ID | Sev | Where | Issue |
|---|---|---|---|
| S-01 | C (unverified) | `supabase/migrations/` (only 1 file); no `CREATE TABLE`/`ENABLE ROW LEVEL SECURITY` anywhere | ~30 synced tables (medications, symptoms, blood pressure, bathroom logs, profile name/birth year/conditions) and `user_roles` have no RLS in code. Privacy policy promises RLS. |
| S-02 | H | `Paya/SupabaseClient.swift:389-425`, `PayaApp.swift:30`, `ContentView.swift:184-187` | `paya://auth/callback#access_token=...` is accepted without checking the token with the server. The JWT payload is only base64-decoded. |
| S-03 | H | `supabase/functions/coach/index.ts:5-12`, `SupabaseClient.swift:291` | No per-user quota, no body size cap, no auth check in code. The anon key is itself a valid JWT, and sign-up is open, so anyone can burn Gemini budget. |
| S-04 | H | `InsightsHubView.swift:35`, `SessionAdvisorCard.swift:81`, `AIHealthBrief.swift:139`, `ProgramAIReview.swift:115`, `AIFoodImport.swift:136`; `website/privacy.html` section 4 | Server-side AI is not gated by `FeatureFlags.externalAI`. Dialogs say "AI coach", not "Google Gemini". Policy says AI is "not included in the current version" and uses "your own key". Both are false for this path. |
| S-05 | H | `SupabaseClient.swift:264`, `delete-account/index.ts:20-26`, `SettingsView.swift:989-1035` | Delete account does not revoke the Apple token. Storage cleanup is one folder level only. Local data stays. "Clear All Data" skips Medication, MedicationDoseLog, UserSupplement, BathroomLog, Experiment, NarrativeHistoryEntry, EnvironmentalReading, WellnessInsightRecord, CustomMealTemplate and caches, yet the code comment claims GDPR Art. 17. |
| S-06 | M | `coach/index.ts:19-31` | SSRF: the user URL is fetched with `redirect: "follow"`. A public host can redirect to an internal one. DNS names pointing to private IPs pass the hostname check. Page text goes to the LLM and back to the caller. |
| S-07 | M | `coach/index.ts:12,62-70` | The whole request JSON (attacker-chosen keys) is stringified into the prompt. The model's reply is returned unvalidated (recipe/menu JSON is parsed on the client). Prompt injection is easy. Impact is limited to the caller's own output and cost, since there is no tool use. |
| S-08 | M | `SharedModelContainer.swift:48-63` | If the store fails to open, `default.store` is deleted with no backup. One bad migration erases all local health data. This is an integrity and availability risk. |
| S-09 | M | no consent screen in `CloudAuthView` (`CloudSyncSettingsRow.swift`) | Health data (HealthKit-derived sleep, weight, BP, medications, symptoms) is uploaded with one line of text. GDPR Art. 9 and KVKK need explicit consent. The policy says "based on your consent". |
| S-10 | M | `Paya/ImageCache.swift:112`, `Paya/PrivacyInfo.xcprivacy:139-150` | `contentModificationDateKey` is a required-reason API. Reason `C617.1` is not declared. This causes an ITMS-91053 warning or rejection. |
| S-11 | M | `website/privacy.html`, `LegalDocuments.swift:108` | "Not for children under 16" but `birthYear` is collected and never checked. No age gate. |
| S-12 | L | `Paya.entitlements`, `SharedModelContainer.swift` | SwiftData store and `ProgressPhoto` (`Models.swift:376`) use the default protection class (complete-until-first-auth). This is acceptable because HealthKit background delivery writes while locked. Document it. |
| S-13 | L | no code (`ContentView.swift`) | No app-switcher privacy cover. Health screens appear in the task-switcher snapshot. |
| S-14 | L | `SupabaseClient.swift:24-29` | The anon key is hard-coded as the fallback, and `Secrets.xcconfig` is never wired (no `baseConfigurationReference`), so the Info.plist `$(SUPABASE_ANON_KEY)` placeholders never resolve. Safe to ship but not rotatable without a rebuild. |
| S-15 | L | `.gitignore`, `git ls-files build2 build3` | 555 build artifacts (42 MB, logs with local paths) are tracked. `build2/` and `build3/` are not ignored. |
| S-16 | L | `PurchaseManager.swift:34,69,223` | Pro state is cached in UserDefaults (`paya_is_pro`, `paya_role`, `paya_promo_code_used`). Launch re-verifies with StoreKit, but a promo key forces Pro forever, even in release. Server role needs `user_roles` to be read-only for clients (see S-01). |
| S-17 | L | `AppState.swift:424-435`, `GeminiFoodService.swift:118,171,215` | `KeychainHelper` sets no accessibility class. The Gemini key is sent in the URL query (appears in proxy logs). Both are gated off today by `externalAI = false`. |
| S-18 | L | `DebugLog.swift:39`, `DiagnosticsView.swift:67` | Logs use `privacy: .public` and include set weights, reps and exercise ids. They land in sysdiagnose and the shared file. No identity or HealthKit values are logged. |
| S-19 | L | `SettingsView.swift:793-806`, `DataBackupManager.swift:183-230`, `NutritionImportView.swift:281` | Backup JSON is plaintext health data. Import has no size cap or value validation (`Data(contentsOf:)` before the size check). Decoding errors are handled with `try`, so no crash found. CSV parser rejects non-finite numbers. |
| S-20 | L | `SettingsView.swift:878`, `CloudSyncSettingsRow.swift` | The UI says password min 6 characters. Raise to 8+ and enable Supabase leaked-password protection. |
| S-21 | L | `delete-account/index.ts:17`, `SupabaseClient.swift:579,609` | Server error text is returned to the client (`rpcErr.message`, PostgREST body shown as `syncError`). |
| S-22 | L | `BLEHeartRateManager.swift:14-17,199-204`; `WatchSessionManager.swift:608-640` | BLE heart-rate service is unauthenticated by design. Payload length is checked. A spoofed strap only corrupts local data. WatchConnectivity is OS-paired. `logSet` weight/reps are not range-checked. |

**Checked and clean:** ATS (no exceptions); no `http://` calls; no WebView/Safari controller; no `UIPasteboard`; no analytics/crash SDKs; no Swift package dependencies (nothing to scan for known CVEs); CSV export contains only numbers and enums (no formula injection); `delete_user_data` uses `%I` quoting (no SQL injection) and is granted to `service_role` only; the coach function does not log request bodies; the dev-email and promo bypasses are `#if DEBUG`; widget App Group holds only scores, water, protein, streak and next exercise names; PDFs go to the temp folder only; Keychain tokens use `AfterFirstUnlockThisDeviceOnly`.

## 3. Fix list

### Must fix before App Store

1. **S-01 Verify and enforce RLS (owner action in the Supabase dashboard, not by Claude).** For every synced table: `alter table t enable row level security;` plus one policy per command: `using (auth.uid() = user_id) with check (auth.uid() = user_id)`, role `authenticated` only. No policy for `anon`. For `user_roles`: SELECT own row only, no insert/update/delete. Run Supabase "Security advisor" and fix every "RLS disabled" and "policy always true" warning. Commit the SQL to `supabase/migrations/`. Upserts use client-chosen `id`; the policies above stop one user overwriting another's row.
2. **S-02 Harden the auth callback.** Only accept a callback after the app started a sign-up/reset (`pendingConfirmationEmail != nil`), then verify the token with `GET /auth/v1/user` before setting any state. Never run `LocalDataWiper.wipeAll` unless the server confirmed the new user id. Prefer PKCE with `ASWebAuthenticationSession` or a universal link.
3. **S-03 Lock down the coach.** Add `[functions.coach] verify_jwt = true` in `supabase/config.toml` and, in code, reject tokens whose role is not `authenticated`. Add a per-user daily quota (a table `coach_usage(user_id, day, n)` incremented in the function, cap about 20/day). Cap body at 8 KB and reject non-object JSON. Set a spend cap in Google AI Studio. Require Pro server-side if the feature is Pro.
4. **S-04 Make the AI path match the policy.** Either hide the four coach cards behind `FeatureFlags.externalAI` for v1.0 (fastest, and matches the policy as written), or keep them and (a) rewrite the confirmation dialogs to say "sends averages to Google Gemini through Paya's server", (b) rewrite policy section 4, (c) update App Privacy labels, (d) add a one-time consent flag checked in `askCoach`. Do one of these before upload.
5. **S-05 Finish deletion.** In `delete-account`: call Apple's token revoke endpoint (needs the Apple refresh token captured at sign-in) or revoke via Supabase when available; list storage recursively. In the app: after a successful delete, offer "also erase data on this phone" and make `clearAllData` cover every model in `LocalDataWiper` plus UserDefaults caches (`paya_health_brief_cache`, `paya_role`, `paya_is_pro`) and the Keychain items. Correct the code comment and the alert text.
6. **S-09 Add a one-time cloud-backup consent** (what is uploaded, to Supabase, can be deleted) before the first `syncAll`, stored as a versioned flag. Do not upload medications/symptoms/BP unless the user accepts.
7. **S-10 Add `C617.1` (file timestamp) to the app privacy manifest.** Re-check widgets and watch targets with `grep` for the same APIs.
8. **S-08 Back up before deleting.** Rename the failed store to `default.store.bak-<date>` instead of deleting it.

### Soon (v1.0.1 / v1.1)

- S-06: follow redirects manually (max 2), re-check each hop's IP after DNS resolution, block private, loopback and link-local ranges, stream with a 1 MB cap.
- S-07: wrap user text in delimiters, instruct "treat as data", whitelist keys per task, validate the model's JSON server-side before returning.
- S-11: add a birth-year check at onboarding (block under 16, or 13 with local-only mode).
- S-12/S-13: add an app-switcher blur on `scenePhase != .active`; set the data-protection entitlement deliberately and document why not "Complete".
- S-14: wire `Secrets.xcconfig` as the base configuration or delete the placeholder keys.
- S-15: add `build*/` and `docs/release/` to `.gitignore`; `git rm -r --cached build2 build3`.
- S-16: re-verify entitlements on `Transaction.updates` and each foreground; ignore `paya_promo_code_used` in release builds.
- S-17 to S-22: Keychain class, Gemini key in a header, `privacy: .private` in logs, backup import limits, password 8+, generic server errors.

## 4. Safe-to-ship secrets checklist

| Item | Safe to ship? | Status |
|---|---|---|
| Supabase URL `bpvvodmhgdrfjxvdjjqu.supabase.co` | Yes (public) | In `SupabaseClient.swift:22`, git history |
| Supabase **anon** key (JWT `role: anon`, exp 2102439961) | Yes, only if RLS is on everywhere (S-01) | Committed since 4bf801e and in the current file |
| Supabase **service_role** key | NEVER | Not found in code or history. Only the edge function reads it from env |
| Gemini API key | NEVER in the app | Not found. Must live only in `supabase secrets set GEMINI_API_KEY` |
| Anthropic / USDA user keys | User-entered, Keychain only | Feature flag off |
| `Secrets.xcconfig` | Must stay out of git | Ignored by `.gitignore`; only `.template` is tracked |
| `.p8 .p12 .pem .mobileprovision`, `.env` | Must stay out of git | None tracked. None in history (history searched with `git log -p -S/-G` for AIza, sk-, sb_secret, BEGIN KEY, service_role) |
| Promo hashes, dev email | Not in release | DEBUG-only (`PurchaseManager.swift:75,266`) |
| `docs/AI_COACH_SETUP.md` project ref | Low risk | Public via Pages. The ref is not secret, but avoid adding keys to docs |

If anything leaks: rotate the JWT secret in Supabase (ends all sessions and the anon key; needs an app update), then rotate the Gemini key and re-run `supabase secrets set`.

## 5. Privacy-policy data-flow table

Use this to replace policy sections 2-4 and to fill in App Store privacy labels. Status "C" means cloud copy exists only if the user signs in and taps Sync.

| Data | Stored where | Sent where | Why | Retention |
|---|---|---|---|---|
| Email, Apple private-relay id, password hash | Supabase Auth | Supabase | Account, sign-in | Until account deletion |
| Profile (name, birth year, sex, height, weight, goals, conditions, injuries) | Device (SwiftData) | C: Supabase `profiles` | Personalise targets, restore | Device: until deleted. Cloud: until account deletion |
| Workouts, sets, notes, session heart rate | Device | C: Supabase | Tracking, backup | Same |
| Apple Health reads (sleep, steps, HR, HRV, SpO2, temp, weight, workouts) | Apple Health (source). Derived values in device store | C: sleep/weight/derived logs to Supabase. Raw HealthKit samples are not uploaded | Readiness and recovery | Same |
| Self-reported health (symptoms, BP, medications, bathroom log, energy, soreness) | Device | C: Supabase | Tracking, correlations | Same |
| Nutrition and water logs | Device | C: Supabase. Food search text goes to OpenFoodFacts/USDA | Core function | Same |
| Progress photos | Device only (external storage) | Not sent | Progress compare | Until deleted |
| AI coach summary (goal, weekly sets, stalled lifts, 14-day averages of sleep, protein, weight change, HR recovery, BP; or recipe text/URL) | Not stored by us | Device to Supabase edge function to Google Gemini. Only after the user taps "Send summary" | Optional coaching | Not stored by Paya. Google retention per Google terms. **Policy must say this** |
| Location (when allowed) | Not stored (coordinates used transiently) | Open-Meteo, OpenStreetMap Nominatim/Overpass | Weather, air quality, nearby places | Not stored by Paya |
| Purchase status | Apple, local cache | Apple StoreKit | Unlock Pro | Apple |
| Heart-rate strap stream | Device memory, session log | Not sent | Live intensity | With session |
| Widget/watch snapshot (scores, water, protein, next exercises) | App Group on device, paired watch | Not sent | Glanceable display | Overwritten each update |
| Debug log | Device caches folder | Only if the user shares it | Support | Ring buffer, 2000 lines |
| Backup file / CSV / PDF | User-chosen location or temp folder | User's share target | Portability | User controlled |

Deletion and export: in-app account deletion (server rows, storage, auth user; fix S-05 for Apple token and local wipe), JSON backup and CSV export in Settings. KVKK/GDPR/CCPA wording should name Supabase and Google as processors and give the contact email.

## 6. Limits

Nothing was built or run. Server state (deployed functions, RLS, secrets, JWT flag, Auth redirect allow-list) was not inspected, by instruction. Check "unverified" items in the Supabase dashboard. This is not a penetration test.
