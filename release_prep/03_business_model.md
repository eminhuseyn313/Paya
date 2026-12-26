# Paya business model (v1 release plan)

2026-12-11. Code was read, not compiled. Prices and Apple rules come from web search plus my knowledge. Check each in App Store Connect. VERIFY = ask an accountant or read Apple's page.

## 0. Short answer
- Move from one $14.99 lifetime to **Free + Paya Pro subscription**, plus a higher-priced lifetime.
- **Yearly $29.99 (7-day trial), monthly $4.99, lifetime $79.99.** Cheaper in Azerbaijan, Turkey, CIS.
- Logging, safety and Watch stay free. AI coach is Pro with a monthly cap enforced on the server.
- Why: every AI call costs you money forever. $14.99 once cannot pay for years of coaching. Hevy is about $24/yr and Strong $30/yr; Fitbod $96; MacroFactor bundle $90 ([Hevy](https://www.hevyapp.com/hevy-pricing-comparison/), [comparison](https://www.sensai.fit/blog/fitness-app-pricing-free-tier-comparison)). Paya does training, food, recovery and AI, so $30 sits between them.

## 1. Model and gating

### Audit of current code
One product, `com.paya.pro.lifetime` at $14.99 (`PurchaseManager.swift`, `Products.storekit`). Gating is `.requiresPro()` blur on about 20 cards plus `ProGate` on two Settings rows.

Wrong:
1. **AI coach is not gated or capped.** No Pro check near `AIService`, `AskPayaView`, `WeeklyDigestEngine`. `supabase/functions/coach/index.ts` has no quota and only needs a signed-in token. This is the biggest money risk.
2. **Safety content is gated:** `SorenessCorrelationCard` (HealthView.swift:67, PulseHealthView.swift:833). Never lock warnings about injury, load or red flags.
3. **Blur on 20+ cards feels like punishment.** Show a real sample, then one lock row.
4. **CSV export is gated** (SettingsView.swift:487). Users must be able to take their data out. Make basic CSV free; keep Doctor Report PDF Pro.
5. **Weekly report is gated** (InsightsHubView.swift:98-102). It is your best retention hook. Free short version, Pro deep version.
6. **Paywall never mentions the AI coach** and says "Once, forever" (PaywallView.swift).

Right: gating deep analytics, photos, Doctor Report; no dark patterns; promo hashes only in DEBUG (release should use Offer Codes).

### Recommended split
FREE forever: workout and nutrition logging, unlimited history, rest timer, PRs, programs, Watch logging, HealthKit sync, readiness/sleep rings, basic widgets, Live Activity, streaks, finish screen, share cards, all safety warnings, basic CSV, account deletion, short weekly summary, **5 AI messages per month**.

PRO: AI coach (chat, daily line, session advisor, program review, recipe/menu estimates), deep analytics (correlations, journal impact, load detail), full weekly report and Month Wrapped, Doctor Report PDF, progress photos, routines, extra widgets, auto-generated workout.

Rule: free users get the **number**; Pro users get the **why and what to do**.

## 2. Prices (verify in App Store Connect)

| Product | US base | Note |
|---|---|---|
| Monthly | $4.99 | anchors yearly |
| Yearly | $29.99 | about $2.50/mo, 50% off; hero plan |
| Lifetime | $79.99 | about 2.7 years of yearly; same AI cap; small link under plans |

Set regional prices by hand with Apple price points. Targets are approximate; re-check exchange rates at launch.
- **Azerbaijan:** yearly 24.99 to 29.99 AZN, monthly about 3.99 AZN, lifetime about 79.99 AZN (about $15 to $18 yearly). Apple collects 18% VAT there ([Apple](https://developer.apple.com/news/?id=bdl07n0d)), so net per sale is lower.
- **Turkey:** target $12 to $15 yearly equivalent. The lira weakens; review TRY price points every quarter.
- **CIS (KZ, GE, UZ, AM):** about 50% of US. Russia/Belarus: check availability and sanctions (VERIFY).
- **US/EU/UK/CA/AU/Gulf:** US base, equalized.

Decisions:
- Yearly pre-selected, monthly beside it, lifetime as a quiet link.
- Keep lifetime (gym users like owning), but price it high because AI cost never ends.
- Grandfather anyone who bought `com.paya.pro.lifetime` at $14.99 (docs suggest none yet).
- **7-day free trial on yearly only** (one intro offer per group per user). Monthly has no trial. Trials under 4 days are now common ([RevenueCat 2026](https://www.revenuecat.com/state-of-subscription-apps-2026/)), but 7 days lets a user finish a workout week and see the first report.
- **Launch:** "Founding member" lifetime $49.99 for 60 days with a real end date. No fake timers.
- **Win-back:** 3 months at 50% off for lapsed users ([Apple](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-win-back-offers/)).
- **Offer codes** for creators, gyms, students (Apple has no student price; use codes) ([Apple](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-subscription-offer-codes)).
- **Family Sharing OFF** for subscriptions: it multiplies AI cost and cannot be turned off later (VERIFY). `Products.storekit` says `familyShareable: true`; change it.

## 3. App Store Connect setup

Subscription group, reference name `Paya Pro`. Group display name EN/AZ/TR: "Paya Pro". Levels: 1 Yearly, 2 Monthly.

| Reference name | Product ID | Type |
|---|---|---|
| Paya Pro Yearly | `com.paya.pro.yearly` | auto-renew, 1 year |
| Paya Pro Monthly | `com.paya.pro.monthly` | auto-renew, 1 month |
| Paya Pro Lifetime | `com.paya.pro.lifetime` (keep) | non-consumable |

Display name (max 30) / description (max 45):

| | EN | AZ | TR |
|---|---|---|---|
| Yearly | Paya Pro Yearly / Full Pro, best value | Paya Pro İllik / Bütün Pro, ən sərfəli | Paya Pro Yıllık / Tüm Pro, en uygun fiyat |
| Monthly | Paya Pro Monthly / Full Pro, billed monthly | Paya Pro Aylıq / Bütün Pro, aylıq ödəniş | Paya Pro Aylık / Tüm Pro, aylık ödeme |
| Lifetime | Paya Pro Lifetime / Pay once, Pro for life | Paya Pro Ömürlük / Bir dəfə ödə, həmişə Pro | Paya Pro Ömür Boyu / Tek ödeme, sürekli Pro |

Also:
- Paid Applications Agreement, bank and tax **active** first.
- **Review screenshot per product:** paywall with real price and trial text (about 640x920 or larger). Review notes: path to paywall (Settings > Upgrade), Restore location, demo account.
- First IAPs ship **with a new app version**; attach them on the version page.
- Privacy policy URL and Terms (EULA) link in metadata.
- `APP_STORE_METADATA.md` and `docs/AppStoreMetadata.md` still say "no subscription / one-time $14.99". Rewrite both or review may reject.

## 4. Paywall copy and timing

Timing:
- **Never on first launch.** Show it after a first value moment: finished first workout (small card on finish screen), tap on a locked deep card, 6th AI message, first weekly report ready.
- Max one automatic paywall per 7 days. One tap to close. Settings always has the Pro row.
- One hero action: "Start 7-day free trial". No negative numbers first.

**EN.** Headline: Train smarter with your own data.
Bullets: Ask your AI coach about training, sleep and food. See why recovery changes, not just the number. Full weekly report and Month Wrapped. Doctor Report PDF and progress photos. Logging, Apple Watch and safety alerts stay free.
Line: "7 days free, then [price] per year. Cancel any time in Settings > Apple ID > Subscriptions. Payment is charged to your Apple ID and renews automatically unless cancelled at least 24 hours before the period ends."
Buttons: Start free trial, Restore purchases, Terms, Privacy, Redeem code.

**AZ.** Başlıq: Öz məlumatlarınla daha ağıllı məşq et.
Bəndlər: Məşq, yuxu və qida barədə AI məşqçidən soruş. Bərpa nə üçün dəyişir, onu gör. Tam həftəlik hesabat və Aylıq Xülasə. Həkim Hesabatı (PDF) və irəliləyiş şəkilləri. Qeyd, Apple Watch və təhlükəsizlik xəbərdarlıqları pulsuz qalır.
Qeyd: "7 gün pulsuz, sonra ildə [qiymət]. İstənilən vaxt Parametrlər > Apple ID > Abunəliklər bölməsində ləğv edə bilərsən. Ödəniş Apple ID hesabından alınır; dövr bitməzdən ən azı 24 saat əvvəl ləğv edilməsə, avtomatik yenilənir."
Düymələr: Pulsuz sınağı başlat, Alışları bərpa et, İstifadə şərtləri, Məxfilik.

**TR.** Başlık: Kendi verilerinle daha akıllı antrenman yap.
Maddeler: Antrenman, uyku ve beslenme için AI koça sor. Toparlanmanın neden değiştiğini gör. Tam haftalık rapor ve Aylık Özet. Doktor Raporu (PDF) ve ilerleme fotoğrafları. Kayıt, Apple Watch ve güvenlik uyarıları ücretsiz kalır.
Not: "7 gün ücretsiz, sonra yılda [fiyat]. İstediğin zaman Ayarlar > Apple Kimliği > Abonelikler'den iptal edebilirsin. Ödeme Apple Kimliği hesabından alınır; dönem bitmeden en az 24 saat önce iptal edilmezse otomatik yenilenir."
Düğmeler: Ücretsiz denemeyi başlat, Satın alımları geri yükle, Kullanım Koşulları, Gizlilik.

Rules: price comes from `product.displayPrice`, never hard-coded (PaywallView has a `$14.99` fallback). Billed price must be at least as prominent as the trial text. Have a native speaker read AZ/TR.

## 5. Unit economics

AI cost (Gemini Flash class about $0.30 per M input, $2.50 per M output tokens; third-party figures, VERIFY on ai.google.dev; [source](https://anotherwrapper.com/llm-pricing/gemini-2.5-flash)):
- One call about 2,000 in + 800 out tokens is about $0.004.
- Typical Pro user, 30 calls/month: about $0.12-0.15/month. Heavy user at cap (60): about $0.25-0.50. Free user at 5 calls: about $0.02.
- The function still uses `gemini-2.0-flash`; older models get retired. Move to a current one (VERIFY dates).

Net revenue (Small Business Program: 15% under $1M proceeds; apply in week 1; [Apple](https://developer.apple.com/app-store/small-business-program/)):
- Yearly $29.99: about $25.49 net, minus about $1.80 AI = **about $23.70**. Without the program Apple takes 30% ($21).
- Monthly $4.99: about $4.24 net, minus about $0.15 AI.
- Fixed costs about $450/yr (Apple $99, Supabase Pro about $300, domain). **Break-even about 20 yearly subscribers**, not counting your time.
- AI is under 8% of revenue at cap. Healthy.

Cap: Pro 60 coach calls/month (warning at 50), free 5. Lifetime same as Pro. Enforced in the edge function, not only the app.

12-month scenarios (my assumptions, test them):

| | Conservative | Base | Optimistic |
|---|---|---|---|
| Downloads | 6,000 | 25,000 | 100,000 |
| Download to paid | 1% | 2% | 3% |
| Payers | 60 | 500 | 3,000 |
| Net per payer, year 1 | about $20 | about $22 | about $24 |
| **Net revenue** | **about $1,200** | **about $11,000** | **about $72,000** |

Assumes 75% yearly, 20% monthly, 5% lifetime. If most users are in AZ/TR, cut by about half. Paywalled apps convert far better than free-only with similar retention ([RevenueCat](https://www.revenuecat.com/state-of-subscription-apps-2026/)). Year-1 annual cancellation is reported high; plan 30-45% renewal.

## 6. Retention and growth
Retention:
- **Streak with weekly freeze** on Home plus the finish screen.
- **Sunday weekly report** notification: free short, Pro deep. Best conversion moment.
- **Month Wrapped** share card as free marketing.
- **Widgets and Watch complications** as a daily reminder.
- **Referral:** friend gets 1 month, you get 1 month via offer codes (manual first).
- **Trial care:** day 1 first workout, day 3 report preview, day 6 honest "trial ends tomorrow".

Growth:
- Gym creators on YouTube/Instagram/TikTok in AZ/TR/RU: 20 free-year codes each for their followers.
- Reddit (r/Fitness, r/weightroom, r/AppleWatch, r/QuantifiedSelf): real data, no spam.
- Baku and Istanbul gyms: QR poster with a free-month code; trainer partners.
- App Store: localized AZ/TR/EN pages, rating prompt after a PR, nominate for featuring (Watch, widgets, Live Activity).
- Hevy/Strong CSV import to win their users.

Experiments (one at a time, 2-4 weeks): $29.99 vs $34.99 yearly; 7 vs 3 day trial; paywall after first workout vs first report; lifetime visible vs hidden; AZ yearly 24.99 vs 29.99.

External payment links (US): the court fight went back to the district court in 2026 to set any fee ([MacRumors](https://www.macrumors.com/2025/12/11/apple-app-store-fees-external-payment-links/)). Skip web checkout in v1; it adds tax and refund work. Revisit at 1,000+ US payers.

## 7. Legal and tax checklist (VERIFY with an accountant)
- **Account type.** Individual: fast, your personal name shows as seller. Organization: needs a registered company and D-U-N-S, shows company name. For a health app, Organization looks safer and separates liability. Decide before release; switching later is painful.
- **Local entity.** Sole proprietor or LLC in Azerbaijan: ask about tax regime and VAT on foreign app income.
- **Banking.** Apple pays one bank account in the enrolled name; check Apple's supported-bank countries before launch ([Apple](https://developer.apple.com/help/app-store-connect/getting-paid/overview-of-receiving-payments)). If an Azerbaijani bank is not accepted, ask your accountant about a USD/EUR account in your or the company's name.
- **Tax forms.** Non-US: **W-8BEN** (individual) or **W-8BEN-E** (entity) in App Store Connect. Whether a US-Azerbaijan treaty reduces withholding: VERIFY.
- **Paid Applications Agreement:** accept it; it gates IAPs.
- **EU DSA trader status:** a solo subscription business is a **trader**. Your name, address, phone and email show on the EU store page. Use a business address and phone.
- **Small Business Program:** apply in App Store Connect; 15% starts the next fiscal month.
- **Health data:** privacy policy must cover HealthKit, Supabase and the AI provider; keep AI consent and Delete Account (`supabase/functions/delete-account`). Turkish KVKK and EU rules apply to users there. Keep "not medical advice" on AI and risk cards.
- Keep Apple payment reports for your accountant.

## 8. Developer todo (production-ready StoreKit)
1. **`Paya/Products.storekit`:** add group "Paya Pro", yearly ($29.99, 7-day intro), monthly ($4.99), lifetime $79.99, `familyShareable` false, `az` and `tr` locales. Confirm the scheme uses it.
2. **`PurchaseManager.swift` loading:** load all three IDs (today one `product`); expose intro offer.
3. **Entitlement verification:** `refreshEntitlements()` matches only the lifetime ID. Accept all three; check `expirationDate`, `revocationDate`; use `Product.SubscriptionInfo.status` (subscribed, grace, retry, expired, revoked).
4. **Grace period:** treat `inGracePeriod` and `inBillingRetryPeriod` as Pro; enable Billing Grace Period in App Store Connect; soft "update payment" banner with Manage Subscriptions.
5. **Offer eligibility:** show "7 days free" only if `isEligibleForIntroOffer`.
6. **Restore:** works, but message only on success. Add "Nothing to restore". Also put Restore in Settings.
7. **`Transaction.updates`:** start the listener first in `configure()`, not after other awaits, so renewals, refunds, Ask to Buy are not missed. Log `.unverified`, do not unlock.
8. **Cache:** `paya_is_pro` in UserDefaults never expires. Store an expiry; recheck on foreground.
9. **Server knows Pro:** send the signed transaction (JWS) or use App Store Server Notifications V2 into Supabase, so the server can enforce AI caps. Keep `user_roles` for comps.
10. **`supabase/functions/coach/index.ts`:** verify JWT, per-user monthly counter, 429 with remaining count, daily global spend cap, newer model.
11. **Gating:** remove `.requiresPro()` from safety cards (HealthView.swift:67, PulseHealthView.swift:833); unlock basic CSV (SettingsView.swift:487); replace blur with sample plus lock row; add quota gate to AI entry points (`AskPayaView`, `WeeklyInsightCard`, `SupplementAdviceCard`, `AIService.generate`).
12. **`PaywallView.swift`:** plan picker, yearly default, trial line, EN/AZ/TR through `Tr.t`, `displayPrice` only, terms text, Restore, Terms, Privacy, Redeem code (`AppStore.presentOfferCodeRedeemSheet`). Remove `$14.99` fallback and "No subscription". Consider `SubscriptionStoreView` for Apple-correct disclosure.
13. **`SettingsView.swift:543-570`:** plan name, renewal date, Manage Subscription (`AppStore.showManageSubscriptions`), AI usage meter.
14. **Later:** win-back and promotional offers; privacy-safe paywall analytics.
15. **Docs:** update the two metadata files, `terms.html` (auto-renew terms), website wording, `docs/BACKLOG.md`.
16. **Test:** StoreKit Testing (renew, expire, refund, retry, Ask to Buy), TestFlight sandbox, offline launch while Pro, sign-out while Pro.

No TestFlight upload until the owner says go.
