# 3D muscle model — what Emin needs to get

Code is ready: `Paya/Body3DView.swift`. It shows the 3D body when the file
`BodyMuscles.usdz` (or `.scn`) is added to the Paya app. Until then the flat figure shows.

## What to buy
A male (and ideally female) **muscular system model**, where **each muscle is its own named mesh**.
Search CGTrader / TurboSquid for "human muscular system" and filter: **Royalty Free**, formats **FBX or USDZ**.
Listings seen (not checked by us, check each licence page yourself before paying):
- https://www.cgtrader.com/3d-models/various/various-models/human-muscular-system-1 (about $5, royalty-free)
- https://www.cgtrader.com/3d-models/character/anatomy/human-anatomy-3d-muscular-system
- https://www.turbosquid.com/3d-models/human-male-muscular-system-538042

## Must check before paying
1. Licence says **commercial use inside an app / redistribution in an app** is allowed (some "royalty-free" licences do not allow shipping the raw file).
2. Muscles are **separate meshes with names** like `Pectoralis_major_L`.
3. Under about 150 000 triangles total (phone speed). Over that, ask the seller or reduce in Blender.
4. Not marked "AI generated" if you want clean ownership.

## How to add it (3 steps)
1. Open the file in Blender (free). Export as **USDZ** (or `.scn`). Name it **BodyMuscles.usdz**.
2. Drag it into the Paya folder in Xcode, tick the Paya target.
3. Build. The Exercise library body map turns 3D (drag to turn, tap a muscle).

Names are matched by keywords (see `BodyModel3D.region(forNodeName:)`). If a muscle does not light up, send me its mesh name.
Effort once the file exists: about 1 day to tune names, lighting and scale.

## Free option: Z-Anatomy (checked 2026-12-21) — NOT cleared, on hold
- Source: https://github.com/Z-Anatomy/Models-of-human-anatomy (built on BodyParts3D).
- Licence in the repo: **CC BY-SA 4.0** (commercial use is not banned) plus credit lines for BodyParts3D (CC BY-SA 2.1 Japan) and Z-Anatomy.
- **ShareAlike:** any model file we make from it (decimated, converted to USDZ) is a derivative and must itself be published under CC BY-SA 4.0 — and the app store copy is encrypted by Apple, which CC BY-SA 4.0 does not clearly allow. Needs a lawyer or a written OK from the authors.
- The repo's own `License.txt` points to a "Z-LICENSE" Google Doc and a "commercial use and other options" Google Doc. This session could not open them (host blocked), so the commercial terms are UNREAD.
- Some Z-Anatomy parts are non-commercial (kidney, inner ear) — never use those.
- The repo is a **Blender template** (`Startup.blend`), not ready muscle meshes. Making per-muscle USDZ needs Blender on a Mac. Not possible in the cloud session.
- Decision needed from Emin: (a) ask the Z-Anatomy authors for written permission for commercial iOS use, or (b) buy a licensed model above. Nothing from Z-Anatomy is in the app.
