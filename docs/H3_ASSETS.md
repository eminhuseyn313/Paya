# H3 body hero: images still needed
Home uses the app's current body artwork (`anatomy_front`, `anatomy_back`) through `BodyFigure`.
To switch to Emin's own renders, add these 4 files to the asset catalog and tell the developer:
1. `emin-front-cut` (front render, background removed)
2. `emin-back-cut` (back render, background removed)
3. `anat-front` (front, 564x1008, same frame as back)
4. `anat-back` (back, 564x1008)
Until then nothing breaks: the old artwork is shown.
