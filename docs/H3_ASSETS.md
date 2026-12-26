# H3 body hero: images (added 22 Dec)
All 4 image sets are now in `Paya/Assets.xcassets`:
1. `emin-front-cut` (front render, background removed, 564x1008 PNG)
2. `emin-back-cut` (back render, background removed, 564x1008 PNG)
3. `anat-front` (front, 564x1008 JPG, same frame as back)
4. `anat-back` (back, 564x1008 JPG)

Where they are used:
- Home (`HomeBodyHero`) shows `emin-front-cut` / `emin-back-cut` through `BodyFigure(art: .own)`.
  Drawn like the approved H3 prototype (home-options/h2.js + musclemap.js): body grey and dimmed, worked muscles show the photo's colour through a soft mask with the status colour on top, prototype shapes and warp, prototype colours (#F87171 / #4ADE80 / #9AA1AE / #FBBF24 / #FF6A3D), dark chips with coloured border, teal glow card, body 235 pt wide.
- If the two `emin-*` images are missing, Home falls back to the old artwork (`anatomy_front` / `anatomy_back`).
- Every other body map (session card, share card, exercise sheet, celebration, Muscle Map Pro) still uses `anatomy_front` / `anatomy_back`. Nothing removed.
- `anat-front` / `anat-back` are in the catalog but not shown yet (they have a grey background; meant for the Hərəkət / Canlı məşq redesign).

Muscle style (22 Dec, Emin picked 2 · Lif və dərinlik): anatomical shapes traced on his photos (`ownFront`/`ownBack` in BodyHeatmapView.swift: pecs, delts, biceps, forearms, 4 ab blocks a side, obliques, traps, rear delts, triceps, lats, lower back), crisp edge, fibre lines, light core, inner shadow, separation groove. Under the shorts stays soft. Glow strength per muscle = `regionLevels`.
Home A (picked): 3D front/back turn, slow pulse on recovering muscles, ring on each number chip, light behind the body and shadow under the feet. Bərpa has the recovery forecast slider (now to +48 h); the muscle sheet shows hours to full recovery.

Not compiled here and not seen on a phone. Check on the phone: glow lands on the right muscles, chips sit on the muscles, tap on a muscle opens the right sheet.
