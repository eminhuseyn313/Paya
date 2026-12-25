# Muscle shapes on your own picture — fit review (25 Dec)

Emin's asks:
- "Some muscles lines are not fitting yet, for example Brachioradialis, pls do not fix for only me but for everybody, my wife Şöşü picture should be fitting as well or any fat person"
- "here [Yorğunluq necə dəyişir] muscle lines are not fitting as well, fix that everywhere"
- "Hərəkət kitabxanası muscle lines fix"

Status: CODED, not compiled (no Swift compiler here). Nothing is done until your own screenshot shows it.

## 1. Every screen that draws muscles on your picture

All of them draw through one place: `BodyFigureView` → `ownLayers` → `ownShapes` (Paya/BodyHeatmapView.swift). So one fix covers them all.

| Screen | File | Path |
|---|---|---|
| Home body map (Last 7 days / Recovery / Today) | HomeBodyHero.swift | BodyFigure → BodyFigureView (own) |
| Home chip labels | HomeBodyHero.swift `chipPoint` | `BodyFit.map` (now the same v3 fit) |
| Yorğunluq necə dəyişir | FatigueWeeksCard.swift | BodyFigure → BodyFigureView (own) |
| Hərəkət kitabxanası → Bədən xəritəsi | BodyExerciseBrowser.swift (opened from ExerciseLibraryView.swift) | BodyFigure → BodyFigureView (own) |
| Weekly body map + warning dots | WeeklyBodyMapCard.swift / MuscleMapPro.swift | BodyFigureView (own); dots were fixed points → now `BodyFit.map` |
| Progress C3, exercise page top, Train hero | ProgressC3Parts.swift, ExercisePageTop.swift, TrainHeroParts.swift | BodyFigure → BodyFigureView (own) |
| Exercise card, exercise muscle sheet, soreness card, session celebration, session heat map | ExerciseCardView.swift, ExerciseMuscleSheet.swift, SorenessCorrelationCard.swift, SessionCelebrationView.swift, BodyHeatmapView.swift | BodyFigureView / AnimatedBodyFigure (own) |
| Body picture wizard preview | BodyPictureWizard.swift | own, but the picture isn't saved yet → drawn shapes, no fit (as before) |
| Gym Duo | CrewViews.swift | only shows the picture as an avatar, no muscles |
| No own picture | all of the above | standard anatomy artwork, untouched |

`ExerciseLibraryView.swift` needed no change (its body map is BodyExerciseBrowser).

## 2. What was wrong

1. **Forearm / brachioradialis drawn beside the arm.** On the render the shapes were drawn on, the front forearm sat partly outside the arm and the back forearm was 36% outside. Moving it rigidly onto anyone kept that error.
2. **One rigid move per muscle (v2).** Each shape was rotated and scaled between two joints, then stretched to one width measured at the middle of the limb. A bent forearm, a tapering arm, or a heavier upper arm didn't follow.
3. **Arms resting on the torso** (heavier people, relaxed pose): the width scan ran from the arm into the torso, or across the torso into both arms, so widths came out double and the scale clamped.
4. **One chest width for the whole torso**: chest, belly and waist were scaled by the same factor.
5. **Missing joints**: Vision needed both left and right of a joint; a missed wrist or knee left that muscle unfitted.
6. **Only Home triggered the fit**; other screens drew unfitted shapes until Home had run once.

## 3. What changed

- **New file `Paya/BodyFitMath.swift`** (pure maths, mirrors `/home/user/bodyfit-sim/fit.py`):
  - Measures each limb and the torso at 13 cross-sections along its length, outer and inner edge separately, from the cut-out's transparent background. Your render was measured the same way (stored template).
  - Every point of every shape is moved to "the same distance down the limb, the same fraction across it" on the person. Fixes 2 and 4 (torso widths now vary from chest to waist).
  - Arm on the torso: the torso scan stops at the arm's inner edge; a limb with no clean width borrows the other side's, else your render's × this build's girth. Legs touching are split at the middle line. Fixes 3.
  - Missing or off-body joints are filled along the limb, mirrored from the other side, then from the outline. Vision now keeps single-side joints. Fixes 5.
- **`Paya/BodyFit.swift`**: cache key `bodyfit_v3_` (everyone's picture is measured again once), stores joints + profiles, new `warp`/`rotation`/`profiles`/`fitTag`; `map` (labels) uses the same warp. Old one-width helpers removed (replaced). Bad detections (limb turned/scaled implausibly) still leave the shape where it was drawn.
- **`Paya/BodyHeatmapView.swift`**: shapes keep their traced points; the fit moves each point and rebuilds the smooth outline; fibre lines turn with the limb; result cached per picture side (animated figures redraw 30×/s). Front and back forearm shapes re-traced inside the arm (fixes 1). Every own-picture screen starts the measuring if needed (fixes 6). The cut-out mask clip stays.
- **`Paya/WeeklyBodyMapCard.swift`**: warning dots follow the fit.
- Nothing removed or hidden; no new on-screen text.

## 4. Numbers (simulation)

Run: `cd /home/user/bodyfit-sim && python3 run_sim.py` (synthetic bodies with known parts) and `python3 real.py` (real outlines from your screenshots). Tables: sim_table_v3.txt, real_v3.txt. Pictures: sim_sheet.png, real_0.png (Şöşü), real_1.png (Emin).

Real outlines — share of muscle-shape area outside the body (the app clips it, so a high number = shapes cut off / misplaced):

| Picture | As drawn | Old fit (v2) | New fit (v3) |
|---|---|---|---|
| Şöşü (from her screenshot, joints from outline) | 13.6% | 7.1% | **1.5%** |
| Emin (new photo screenshot) | 2.4% | 5.8% | **2.1%** |
| Anatomy render, A-pose | 2.8% | 7.6% | **2.6%** |

Synthetic bodies, forearm shape outside the arm (old → new):

| Body | Vision ok | Vision missed wrist + knee | No Vision (outline only) |
|---|---|---|---|
| Heavy man, arms on torso | 5% → 0% | 7% → 0% | 20% → 0% |
| Heavy woman | 20% → 0% | 18% → 0% | 26% → 0% |
| Woman | 32% → 0% | 26% → 0% | 27% → 0% |
| Average man | 11% → 0% | 13% → 0% | 14% → 0% |

Average over all 21 cases (wrong = visible shape lying on the wrong body part; outside = cut off by the clip):

| Muscle | Wrong % old → new | Outside % old → new |
|---|---|---|
| Forearms | 2.2 → 1.3 | 16.7 → 0.0 |
| Biceps | 14.3 → 13.3 | 5.6 → 2.0 |
| Chest | 13.9 → 12.0 | 0.0 → 0.2 |
| Abs | 4.2 → 2.9 | 0.8 → 0.1 |
| Quads | 4.8 → 4.4 | 1.5 → 0.4 |
| Front delts | 0.0 → 0.0 | 2.1 → 8.9 |

Heavy builds, chest wrong %: heavy man 27 → 22 (Vision) / 31 → 13 (outline only); heavy woman 25 → 15 / 33 → 23.

Changes on top of the colleague's v3 (both in fit.py and Swift): the delt cap reads the upper-arm width from 20% down the arm (the shoulder has no arm width of its own), and the part of a shape beyond the outline is kept at half size instead of being pushed out. That took front-delt "outside" from 22% to 8% and chest "wrong" on heavy bodies down further.

## 5. Still open / honest limits

- Not compiled. Paste any build error and it gets fixed.
- Front delts: 8–9% of the shape now falls outside the body (it was 26% on your own render, the shape is drawn a bit past the shoulder); the clip trims it, so the cap edge follows the shoulder outline.
- Biceps on heavy builds with arms on the torso: ~23–26% still lies over the torso. The arm and torso overlap in the picture, so there is no clean edge to measure.
- Chest on slim bodies: 8–12% now reaches the inner upper arm (was 0%; on average chest got better).
- The wizard preview (before saving) still shows the drawn shapes; the fit runs once the picture is saved.
- Simulation used outlines taken from screenshots (Şöşü's had chips and old shapes stuck to it, cleaned by hand) and synthetic bodies; Vision itself can't run here. Check on the phone: Home, Yorğunluq necə dəyişir, Hərəkət kitabxanası → Bədən xəritəsi, front and back, your picture and Şöşü's.
