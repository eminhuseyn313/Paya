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
