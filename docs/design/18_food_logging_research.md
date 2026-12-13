# 18. Food logging: research, pain points, and what was built

Plain words. Short. Written for the owner.
Status: code is NOT compiled here (no Swift compiler for iOS). The pure logic WAS compiled and run on the Linux Swift compiler (`tools/food_logic_test/run.sh`).

## 1. Why logging felt hard (pain points in the OLD flow)

I read the old screens first (PulseNutritionView, FoodSearchSheet, ServingSizeSheet, ManualLogSheet, ProductDetailSheet, DescribeFoodView, FoodPhotoCaptureView, GeminiFoodService, FoodDatabaseService, NutritionViewModel).

1. The big "Log food" button (AI off) opened an **online-only search**. No internet = nothing. Under 3 letters = nothing.
2. The empty search screen showed only a few Azerbaijani shortcuts. No pictures, no "what I eat often".
3. Search fired a web request after every short pause while typing. Open Food Facts asks apps to keep searches low (about 10 a minute). No cache, no app name sent.
4. USDA search needed **you to get a key and paste it into Settings**. A key inside the app is also unsafe.
5. Logging a searched or scanned product **threw away fat, carbs and fibre** (only protein and calories were saved).
6. Portion = one box where you type grams. No "1 slice", "1 cup", no big buttons.
7. Every add closed all sheets. A meal with 3 foods meant opening the flow 3 times.
8. "Again" only repeated whole old meal rows. It did not remember the portion per food.
9. "Repeat yesterday" lived on a different screen from the logging flow.
10. Six ways to log sat in one menu with the same weight. No single clear action.
11. "Describe it" needed a Gemini key and AI consent. Your free Gemini allowance ran out, so it failed. It retried 429 errors four times (slow) and showed a red error with no way out.
12. Barcode "not found" was written on the Today tab, hidden behind the sheet.
13. Open Food Facts products that list only kJ were skipped. USDA "Foundation" foods have no standard kcal field and were skipped.
14. No search in Azerbaijani, Turkish or Russian words.

## 2. How the best apps make entry fast (what to copy)

Sources are listed at the end. Where a point is my own knowledge and not from a source, it says "known".

- **Fewest taps wins.** MacroFactor publishes a tap comparison (10 actions from search, 5 from barcode vs Cronometer 17 and 7). It is the vendor's own page, so treat it with care. An independent reviewer also calls MacroFactor the fastest logger.
- **Cronometer** wins on data quality (verified, USDA NCCDB based), not on speed. Lesson: show where a number comes from.
- **MacroFactor** also offers barcode, label scan, natural-language description and AI photo. Lesson: several doors, one result screen.
- **Lose It, MyFitnessPal, Yazio** (known): recent and frequent foods, copy a previous day or meal, saved meals, barcode. Lesson: most meals are repeats, so repeating must be one tap.
- **Cal AI** (known): photo first. Needs paid AI. We keep it only as an optional extra.
- **Strong, Hevy** (known): remember the last values and start from them. We do the same for portions.
- **Apple Fitness** (known): one big action, big numbers, calm colour.

Decisions for Paya: one hero (type or say it), then Again, Copy yesterday, My meals, a picture grid, barcode, label, just calories. Remember the last portion. Stay open after an add, with Undo.

## 3. Free data sources: licence and limits

| Source | Cost / key | Licence | Limit | Use in Paya |
|---|---|---|---|---|
| Open Food Facts | No key | Data: ODbL (credit + share-alike for the database). Product photos: CC-BY-SA. | Docs ask for a custom User-Agent `AppName/Version (contact)`. Search is limited (about 10 a minute is quoted by a third-party page, NOT confirmed on the official page I could read). Product lookup is higher. | Barcode, packaged-food search, product photos at runtime. Cache + 8 searches per minute cap. Generic User-Agent, no email. |
| USDA FoodData Central | Free key (api.data.gov) | Public domain (CC0) per third-party catalog; check fdc.nal.usda.gov | 1,000 requests per hour per key, then blocked 1 hour (official guide). DEMO_KEY is much lower. | Whole foods search. Key kept on a Supabase function (`food-search`). Never in the app. |
| USDA data inside the app | none | Public domain | none | The bundled 269 foods (values typed from USDA SR Legacy / Foundation as I know them). |
| Regional lists already in Paya (AZ / TR / RU) | none | own | none | Merged into the same search. |
| Others (known, not used) | CalorieNinjas, Edamam, Nutritionix, FatSecret | paid or limited free tiers | | Not needed. |

**ODbL note.** We show Open Food Facts data and photos and do not republish the database. Keep the credit "Open Food Facts" visible (the online list is titled "Online (Open Food Facts, USDA)").
**Honest limit.** This session's network blocked openfoodfacts.org, usda.gov and the OFF docs site. So the bundled numbers were NOT checked against the live USDA site. They were checked by machine for sanity (4 x protein + 4 x carbs + 9 x fat must be close to kcal, no macro total over 100 g, no empty portions) and all 269 rows pass. The rows also carry known mistakes of memory-typed data, so: **have the first 40 popular foods spot-checked** (list in `QuickFoodCatalog.popularIDs`).

## 4. On-device options (free, private)

- **Own rule parser (built).** Reads "2 eggs and 3 slices of toast", "200g chicken with rice", "half a cup of oats", "yumurta və çörək", "2 яйца и хлеб". No AI, no internet, instant. Tested with real examples (section 7).
- **Apple FoundationModels (iOS 26+, built as optional helper).** Only used when the parser cannot read a piece. The model rewrites the piece as simple lines and the same parser reads them, so numbers always come from the food list. Needs Apple Intelligence on the phone. API names (`SystemLanguageModel.default.availability`, `LanguageModelSession`, `respond(to:)`) come from Apple's pages; I could not compile against them. Developer forums report the model being unavailable in the Simulator and some "model not ready" states, so it is only a bonus and fails silently.
- **Speech (built, reused).** The existing SpeechDictationService (on-device when the language supports it, else Apple servers) fills the same box.
- **VisionKit barcode (already in app).** Reused. **Vision text on labels (already in app).** Reused.

## 5. Gemini cost control (optional last step)

Done in `GeminiFoodService` and the Quick Add screen:
1. Same text asked before: answered from the phone (30 answers kept).
2. Paya cap: 10 AI food calls a day (`dailyCap`).
3. HTTP 429: try the lighter `gemini-flash-lite-latest` once (own allowance), no 4x retry.
4. Still 429: calm message "free AI allowance is used up. Quick Add still works", and a "Use free Quick Add instead" button in the Describe screen.
5. AI buttons in Quick Add only exist when `FeatureFlags.externalAI` is on. Recipe/dish AI also respects `AIQuota`.
Gemini is never the first step. It is switched off in this version anyway (`FeatureFlags.externalAI = false`).

## 6. What was built

New files (all in `Paya/`):
- `FoodQuickLogic.swift` pure logic: text folding (ə ı ö ü ş ç ğ), search ranking, text parser, portion picker maths, "Again" ranking, request gate, cache.
- `CommonFoodsData.swift` 269 world foods (emoji pictures, per 100 g, typical portions, az/tr/ru names as search words).
- `QuickFoodSupport.swift` catalog (+ regional foods), memory store, `logQuickFood` (saves fat, carbs, fibre), Undo.
- `QuickAddView.swift` the new home (hero box, Again, Copy yesterday, My meals, grid, barcode, label, just calories, optional AI row, online search, Undo toast).
- `QuickPortionSheet.swift` big minus/plus, 1 slice / 1 cup / 100 g chips, live kcal, starts at your last portion.
- `OnDeviceFoodRewriter.swift` optional Apple Intelligence helper.
- `supabase/functions/food-search/index.ts` USDA proxy (key on server, 6 h cache, hourly ceiling).
- `tools/food_logic_test/` Linux test.

Changed: `PulseNutritionView` (hero opens Quick Add), `FoodQuickPickerSheet`, `FoodDatabaseService` (User-Agent, field list, cache, 8/min gate, kJ fallback, fibre, USDA through server), `SupabaseClient` (`searchFoodsUSDA`), `GeminiFoodService`, `DescribeFoodView` (fallback, no red), `LocalDataWiper` (wipes memory), privacy page (website + docs identical) and in-app legal text, `Localizable.xcstrings` (68 az strings, needs_review).
Data model: **no SwiftData change.** Memory lives in UserDefaults (`paya_food_memory_v1`). CSV importer untouched.

## 7. Real test run (Linux compiler)

Command: `SWIFT_BIN=<swift>/usr/bin tools/food_logic_test/run.sh`

```
2 eggs and 3 slices of toast  -> Egg, boiled 2 eggs (100 g) 155 kcal + White bread 3 slices (84 g) 223 kcal = 378 kcal
200g chicken breast with rice -> 200 g chicken 330 kcal + 1 cup rice 205 kcal = 535 kcal
half a cup of oats            -> Oats 1/2 cup (41 g) 153 kcal
a handful of almonds          -> 28 g, 162 kcal         10 almonds -> 12 g, 69 kcal
mac and cheese                -> one dish, 328 kcal     large coffee with milk -> Latte
yumurta və çörək              -> egg + bread            2 яйца и хлеб -> 2 eggs + bread
1,5 cups milk                 -> 1.5 cups (366 ml)      bananna (typo) -> Banana
xyzzy and 2 eggs              -> eggs read, "xyzzy" reported as not understood
```
Also checked: portion stepper, memory ranking (today's egg beats an old rice habit), request gate (3 ok, then blocked), cache eviction.

## 8. Not done / honest gaps

- Not compiled for iOS. Fix build errors when pasted.
- Food names in the grid are English (search also works with az/tr/ru words). Names are not translated.
- Units in portion chips ("slice", "cup") are English.
- Sugar and sodium from products are not saved (the MealLog fields exist; Quick Add keeps kcal, protein, carbs, fat, fibre).
- Copy yesterday keeps micronutrients (uses the old copy path). Saved "My meals" keep kcal, protein, carbs, fat, fibre.
- Portion text amounts typed as a number (for example "237 g") use steps of 5/10/25 g; there is no free-number box on the portion sheet yet.
- Old FoodSearchSheet / ServingSizeSheet still exist (other screens may call them) but the main buttons no longer open them.

## Sources

- Open Food Facts API intro: https://openfoodfacts.github.io/openfoodfacts-server/api (User-Agent rule)
- Open Food Facts API conditions: https://support.openfoodfacts.org/help/en-gb/12-api-data-reuse/94-are-there-conditions-to-use-the-api
- USDA FoodData Central API guide (1,000 per hour): https://fdc.nal.usda.gov/api-guide.html
- USDA key signup: https://fdc.nal.usda.gov/api-key-signup
- Apple FoundationModels: https://developer.apple.com/documentation/foundationmodels/systemlanguagemodel and https://developer.apple.com/documentation/foundationmodels/languagemodelsession
- MacroFactor vs Cronometer: https://macrofactor.com/macrofactor-vs-cronometer/
- Calorie app comparison: https://garagegymreviews.com/best-calorie-counter-apps and https://feastgood.com/?p=35632
