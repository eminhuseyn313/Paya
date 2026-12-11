# Icon check (read-only audit, measured with Pillow on the files in the repo)

| File | Size | Mode | Alpha | Result |
|---|---|---|---|---|
| Paya/Assets.xcassets/AppIcon.appiconset/Icon-1024.png (light/default) | 1024x1024 | RGB | none | PASS |
| .../Icon-1024-dark.png (dark appearance) | 1024x1024 | RGB | none | PASS technically, but see note 1 |
| .../Icon-1024-tinted.png (tinted appearance) | 1024x1024 | 8-bit grayscale | none | PASS (tinted must be grayscale) |
| PayaWatch Watch App/Assets.xcassets/AppIcon.appiconset/Icon-1024.png | 1024x1024 | RGB | none | PASS |

Contents.json for iOS lists universal 1024 with dark and tinted entries (single-size format, Xcode generates every smaller size). Watch lists one 1024 watchOS entry. Both are valid.

Checks that matter for App Store Connect
- Exactly 1024x1024, PNG, sRGB-looking RGB, no transparency, no pre-rounded corners: all met. Corners are square (the system rounds them): correct.
- No ICC profile embedded (Pillow found none). Fine; Xcode treats it as sRGB.
- Not compiled or uploaded here, so Xcode warnings are not checked. If Xcode shows "alpha channel" or "missing size", paste it to Claude.

Notes
1. The dark icon is byte-identical to the default icon (cmp says same). The default is already dark navy, so nothing is wrong, but the dark slot gives no benefit. Optional: make the dark one slightly deeper (#070A14 base, same glyph).
2. The watch icon is byte-identical to the phone icon. That is allowed (watchOS masks it to a circle). Check the ring is not clipped by the circle: the ring spans about 17% to 83% of the width, so it fits.
3. Tinted version keeps the white pulse line at full white and the ring mid-grey. Good contrast; keep.

Design critique (honest, from looking at the file)
- Strong: dark navy field, bright teal ring, thick white pulse line with rounded caps. Reads at 60px. Matches Recovery teal #3DD6C8 and the dark canvas.
- Weak: ring + heartbeat is the most common health-app symbol. It says "health monitor", not "gym + food + recovery". The ring also looks close to other recovery apps. The ring's cyan-to-green gradient is not one of the tab colours.
- Variants worth testing (App Store Connect product page optimization lets you A/B icons):
  A. Same glyph on warm energy orange (#FF6B3D to #FFB547) field: stands out among the many blue/teal health icons.
  B. Solid teal field, navy pulse line (flat, high contrast).
  C. Monogram "P" built from the ring (bowl) and the pulse (stem).
- Do not change the icon before TestFlight sign-off. Pick by A/B test, not taste.
