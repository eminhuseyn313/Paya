# Exercise pictures — inventory, "broad view" bug, picture options (Dec 25)

Emin: "Find a way to provide visual (3d or something) for the exercises missing visual and some 3d existing visual are not visible in broad view".

Code is NOT compiled here (no Swift compiler). Nothing is on a phone yet.

## 1. Counts (exact, from the code and data files)

Library = free-exercise-db 873 + SupplementalExercises 297, minus 34 removed by `ExerciseCurator.filter` = **1,136** moves (539 with the "recommended" seal on, as in the screenshot).

| | Before | After the code in this doc |
|---|---|---|
| 3D model (talktofit catalog match) | 183 (33 inside the app, 150 download on first open) | **292** (+109 hand-checked, 16 of them inside the app) |
| 2D picture (photo or drawing) | 889 = 840 free-exercise-db photos + 8 supplemental photos + 42 Paya drawings (1 move has both) | **894** (+5 free-exercise-db photos already listed in `ExerciseImageOverrides`) |
| Both 3D and 2D | 131 | |
| 3D only | 52 | |
| **Nothing at all** | **195** (90 of them recommended) | **86** (32 recommended) |
| Shown as an empty grey box today | **247** (every supplemental move without a picture, see 2b) | 0 (muscle icon shows) |

The "255 of 297" in B15 = 297 − 42 drawings. Exact: 247 supplemental moves have no 2D picture; 52 of those already had 3D, so 195 had nothing.

Full list of the 195: `docs/exercises-without-visual.csv` (id, name, equipment, muscles, recommended, the 3D clip now used, same/close, status after the fix).

How visuals work today:
- Photos: `Exercise.imageURLs` → free-exercise-db on GitHub (2 photos per move), else 3 Wikimedia photos (`ExerciseImageSources`).
- Drawings: 42 SVG stick figures `Assets.xcassets/Paya_*.imageset`, found by `Exercise.localIllustrationAssetName` (= the id).
- 3D: `Exercise3DStore.exercise(for:)` maps a Paya name to the 680-clip talktofit catalog (`Exercise3DNames.map`, then a normalised name). Shown only by `Exercise3DHero` (exercise page, `ExerciseDetailView.swift:42`, `ExerciseCardView.swift:34`) and `Exercise3DMini` (live set card).

## 2. Why existing visuals don't show in the list ("broad view")

a) **The list never asks for 3D.** `ExerciseBigCard.demo` (`ExerciseLibraryView.swift:636-648`) and `ExerciseRow` (`ExerciseLibraryView.swift:408-420`) read only `exercise.imageURLs` and `exercise.localIllustrationAssetName`. No code path in the list touches `Exercise3DStore`. So the 52 moves that have only 3D look empty in the list, and the 131 with both show photos only.

b) **Grey empty box for 247 moves.** `Exercise.localIllustrationAssetName` (`Exercise.swift:62`, before the fix) returned the id for every `Paya_` id, but only 42 drawings exist. The card then took the drawing branch (`ExerciseLibraryView.swift:643-645`, row `:412-419`), and `CachedAsyncImage` (`ImageCache.swift:285-287`) paints an opaque grey background, then `Image("Paya_X")` draws nothing. The grey covers the muscle icon underneath, so the card is a blank box. Same bug hides 7 real photos in the compact row and in the exercise page carousel (local asset name wins over the photo URL): Seated Row Machine, Machine Shoulder Press, Cable Rope Face Pull, Cable Lateral Raise, Cable Upright Row, Bird Dog, Burpee.

c) **3D name matching misses easy cases.** `Exercise3DStore.normalize` (`Exercise3D.swift:132`) drops a final "s" from words over 3 letters: "Crunches" → "crunche", "Switches" → "switche", so "Bicycle Crunch" never meets "Bicycle Crunches", "90/90 Hip Switch" never meets "90/90 Hip Switches". Word order also breaks it ("Chest Press Machine" vs "Machine Chest Press"). Fixed by the hand-checked list, not by changing the matcher (safer).

d) **Photos that were found are not used by the list.** `ExerciseImageOverrides` (8 verified free-exercise-db equivalents) is only read by `ExerciseLibraryMatcher.swift:260` (workout screen). The library card never sees them.

e) (Workout, not list) `Exercise3DMini` (`Exercise3D.swift:423`) shows only when the clip is already on the phone, and never downloads it. For the 150 + 93 clips that are not inside the app, the mini 3D in the live set card stays hidden until the exercise page was opened once. Optional fix in 4c.

## 3. What is fixed in code (not compiled)

| File | Change |
|---|---|
| `Paya/Exercise3DThumbnail.swift` (new) | `PayaIllustrationAssets.exists` (is the drawing really in Assets), `Exercise3DExtraNames.map` (109 hand-checked clips), `Exercise3DThumbnail` view + `Exercise3DThumbnailCache` (still 3D picture for list cards, see below). New text: `NCopy.t("3D picture of the exercise", "Hərəkətin 3D şəkli")` (accessibility only). |
| `Paya/Exercise.swift` | `localIllustrationAssetName` only when the drawing exists (fixes 2b). `imageURLs` also uses `ExerciseImageOverrides` when the move has no drawing (fixes 2d, +5 photos). |
| `Paya/Exercise3D.swift` | `exercise(for:)` reads `Exercise3DExtraNames.map` right after the existing map (2 lines). This also gives the 109 moves 3D on the exercise page and in workouts. |
| `LocalPackages/Paya3D/.../ExercisePlayerView.swift` | `public func snapshotImage(_:)` — wraps RealityKit `ARView.snapshot(saveToHDR:completion:)` (5 lines). |

How the list 3D picture works (no live 3D while scrolling):
- A card that rests on screen 0.6 s and has a 3D match gets ONE paused 3D player (400 × 260 pt), only one in the whole app at a time.
- When the model is ready it jumps to the middle of the movement, waits 0.25 s, takes one picture, shrinks it to 720 × 468 px, saves it (memory, max ~48 MB, and `Caches/Paya3DThumbs-v1/<id>-<sex>-<light|dark>.jpg`, ~40 KB), removes the player.
- Next time the picture shows in the first frame. Live 3D stays on the exercise page only.
- Fails safe: no picture, error, or 10 s without answer → the card keeps its photo / muscle icon and does not retry this session.
- Default: only moves WITHOUT a photo or drawing get the 3D picture (photos are kept: no feature hidden). `Exercise3DThumbnail.replacesPhotos` flips to "3D first" if Emin picks that.
- Unverified risk: `ARView.snapshot` of a paused player inside a list cell is not tested on a device. If pictures come out empty, the fix is in `Exercise3DSnapshotStage` only.

The 41 "close" 3D matches show a near version of the move (other equipment or variation). Listed so Emin can veto any: Curtsy Lunge → Kettlebell Alternating Curtsy Lunge, Slider Leg Curl → Single-Leg Slider Leg Curl, Captain's Chair Leg Raise → Captain's Chair Knee Raise, Hip Hinge Wall Drill → Hip Hinge Drill, Half-Kneeling Pallof Press → Pallof Press, Eccentric Wrist Extension → Dumbbell Wrist Extension, Smith Machine Hip Thrust → Machine Hip Thrust, Smith Machine Good Morning → Good Mornings, Dumbbell Hip Thrust → Dumbbell Heels Elevated Hip Thrust, Heel-Elevated Squat → Heel Elevated Dumbbell Front Squat, Plate-Loaded Lat Pulldown → Machine Pulldown, Weighted Chin-Up → Chin Ups, Weighted Push-Up → Push Up, Weighted Dip → Parallel Bar Dips, Half-Kneeling Landmine Press → Single-Arm Landmine Press, Hip CARs → Hip Circles, Neck Extension Machine → Neck Extension, Neck Side Flexion → Seated Lateral Neck Flexion Hold, Hollow Rock → Hollow Body Hold, Kettlebell Clean and Press → Double Kettlebell Clean and Press, Single-Leg Box Jump → Box Jump, Cable Leg Curl → Cable Single Leg Laying Leg Curl, Stability Ball Rollout → Suspension Kneeling Rollout, Suitcase Deadlift → Dumbbell Deadlift, Landmine Romanian Deadlift → Lever Romanian Deadlift Plate Loaded, Landmine Thruster → Barbell Thruster, Kettlebell Reverse Lunge → Barbell Reverse Lunge, Spoto Press → Barbell Bench Press, Ring Push-Up → Suspension Feet Elevated Push-Up, Deficit Push-Up → Push Up, Hand-Release Push-Up → Push Up, Eccentric Pull-Up → Pull Ups, Outdoor Walking → Incline Treadmill Walk, Doorway Chest Stretch → Standing Wall Shoulder Opening Stretch, Couch Stretch → Suspension Half Kneeling Hip Flexor Stretch, Prone W-Raise → Prone Y T Raises, Medicine Ball Rotational Throw → Medicine Ball Throw, Half-Kneeling Cable Chop → Cable Wood Chopper, Resistance Band Pushdown → Machine Cable V Bar Push Downs, Band Overhead Triceps Extension → Cable Rope Overhead Tricep Extension, Resistance Band Front Raise → Cable Front Raise.

## 4. Code still needed in `ExerciseLibraryView.swift` (another engineer owns this file today)

Two exact swaps. Text matches the file as of Dec 25 (after the init-based `urls` change).

### 4a. ExerciseBigCard — find

```swift
    @ViewBuilder private var demo: some View {
        ZStack {
```

replace with

```swift
    /// Dec 25: still 3D picture on top for moves with a 3D model and no picture (Exercise3DThumbnail.swift).
    private var demo: some View {
        Exercise3DThumbnail(name: exercise.name,
                            hasPicture: !(urls.isEmpty && exercise.localIllustrationAssetName == nil)) {
            photoDemo
        }
    }

    @ViewBuilder private var photoDemo: some View {
        ZStack {
```

(The rest of the old `demo` body stays as it is; it is now `photoDemo`.)

### 4b. ExerciseRow — find

```swift
                Group {
                    if exercise.thumbnailURL == nil && exercise.localIllustrationAssetName == nil {
```

replace with

```swift
                Exercise3DThumbnail(name: exercise.name,
                                    hasPicture: !(exercise.thumbnailURL == nil && exercise.localIllustrationAssetName == nil)) {
                Group {
                    if exercise.thumbnailURL == nil && exercise.localIllustrationAssetName == nil {
```

and find (the end of that same Group, right above the 60 × 60 frame)

```swift
                    }
                }
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 10))
```

replace with

```swift
                    }
                }
                }
                .frame(width: 60, height: 60)
                .clipShape(RoundedRectangle(cornerRadius: 10))
```

`ExerciseRow` is also used by `BodyExerciseBrowser` and `SessionComposerView`; they get the same picture.

### 4c. Optional (workout live card) — `Paya/Exercise3D.swift:423`

```swift
            if let match, Exercise3DStore.shared.isReady(match) {
```
→
```swift
            if let match {
```
The small player then downloads the clip itself (spinner, then 3D). Not applied: it changes the live workout screen, so Emin should OK it.

## 5. Picture sources for the 86 left (and the 195 before the fix)

Coverage was measured by fuzzy name matching (token sets + similarity) against each downloadable name list, then hand-checked for the 3D catalog. Downloads were kept outside the repo (`/home/user/visual-research/`). Nothing third-party was added to the repo, nothing was bought.

| Option | Covers of 195 | Covers of the 86 left | Look | Licence / credit | Cost | Effort | Offline size | Risks |
|---|---|---|---|---|---|---|---|---|
| **A. 3D catalog already in the app** (talktofit, 680 clips) | **109 (56%)**: 68 same move, 41 close | 0 (nothing left in the catalog fits) | Same 3D model as the exercise page | MIT, already credited in Settings → Licenses | 0 | Done in code (this doc) | 16 clips inside the app; 93 download ~0.3 MB each on first view (~27 MB if bundled) | Provenance: the catalog's exercise list is the same, in the same order, as MoveKit's paid 697-clip library (first 79 names match one for one). The talktofit README says MIT for "the exercises and the body models". Worth one email to the author to confirm the clips are theirs to license. |
| A2. Pose new moves with the 3D rig | 0 today | could be 86 | 3D | own work | 0 | Weeks: clips are a custom binary (`TTF1`, per-frame body data + mistake variants); no authoring tool in the repo | ~0.3 MB each | Not practical without the original pipeline. Not recommended. |
| **B. Line drawings in Paya's own style** (like the 42 `Paya_` SVGs: grey 7 pt stick figure, 240 × 240) | 195 possible | **86 (100%)** | Clean, simple, matches the 42 existing | Own work, no credit | 0 | ~1 day for 86 (each pose hand-placed, then a trainer check) | ~0.5 KB each (~45 KB total) | Simple poses read well; complex moves (Jacob's Ladder, Husafell Carry, Front Lever) are harder to read from a still stick figure. |
| C. Muscle card (body outline, target muscles lit, equipment icon) | 195 (100%) | 86 (100%) | Honest, consistent; does not teach the movement | Own work | 0 | ~0.5 day, automatic from muscles + equipment fields | ~0 (drawn in code) | Users may expect a "how to" picture. Good as the automatic safety net. |
| D. Paid GIF pack (ExerciseDB / Gym Visual family, 1,324–1,500 animated 3D GIFs) | ~23 (12%) automatic, ~9 (5%) exact | ~6 (7%) | Cartoon-style 3D GIFs, different look from Paya | Proprietary; "© Gym visual" credit; ExerciseDB Gumroad pack $300 one-time "commercial rights" (terms not detailed) | $300+ | 1–2 days to map and bundle | 180p GIF ~100–300 KB each | Low coverage for these moves, mixed look, licence terms thin. |
| MoveKit paid clips | adds ~0 (same exercises as A) | 0 | 3D | Proprietary; $4.99/clip, $199–$399 packs | $199+ | — | MP4 | No gain over A. |
| wger.de images | not measurable here (wger.de is blocked from this session) | likely few | Mixed photos / sketches | Per image, CC-BY-SA mostly; wger's own maintainer says many community images are probably not properly licensed (issue #2196) | 0 | Hand check per image | — | ShareAlike + per-image credit + licence doubts. Not recommended. |
| free-exercise-db (already used) | 5 true equivalents (now used) | 1 weak | Photos | Public domain | 0 | Done | hot-linked | Nothing more to gain. |

## 6. Recommendation

**A + B, with C as the automatic fallback.**
1. Ship A now (in code): 109 moves get real 3D (exercise page + list picture), 247 grey boxes become muscle icons, 5 more photos.
2. Draw the 86 left as Paya-style line drawings (B), in the same SVG style as the 42; a trainer checks each pose.
3. Until each drawing exists, the muscle icon / muscle card (C) shows — never an empty box.
4. List: still 3D picture, not live 3D (live 3D in every row would freeze scrolling). Moves with photos keep their photos unless Emin picks "3D".

Mock to pick: `paya-pages/pictures/index.html` (A 3D, B line drawing, C muscle card, D paid pack; plus "Siyahıda 3D" and "Fotosu olanda" rows; "Seçimi kopyala" copies the picks).

Sources checked: free-exercise-db (Unlicense), talktofit-3d-exercises README (MIT), MoveKit listing (AlternativeTo, Hugging Face dataset page), hasaneyldrm/exercises-dataset NOTICE (Gym Visual media), ExerciseDB Gumroad page, exercisedb.dev (AscendAPI), wger issue #2196.
