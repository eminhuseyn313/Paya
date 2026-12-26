# Share cards: product-designer review (Dec 18)

Judged against Spotify Wrapped, Strava, Oura, Apple Fitness share art. Not seen on a phone yet: this is a code-level review plus the fixes below.

## What works
- 9:16 canvas, safe areas kept clear of Instagram bars. Two styles per card. Hide-numbers switch. Cards hide when data is missing.

## Problems found and fixed
1. Flat symbols as "pictures" (cat, bus, cup, weather, clock). Fixed: colour emoji on a glow disc (SCHero). Sharp at 1080 x 1920.
2. Backgrounds were flat colour. Fixed: soft top light and edge falloff on every card. Grain reduced so it does not look like noise.
3. Text under 11pt (9 and 10pt labels). Fixed: floor is now 11pt. Footer and tile labels shrink instead of clipping.
4. Share sheet could re-compress the picture. Fixed: sends a full-size PNG file.
5. Impossible numbers (e.g. 20h sleep) could print. Fixed earlier by ShareCardQA.
6. Hard to pick. Fixed earlier: "Surprise me".

## Still weak (needs your eye on the phone)
- Cards 12, 13, 34, 38 are information-heavy: more like a dashboard than a share moment. Say which ones feel busy and I cut them to one big number plus one picture.
- Fonts are system fonts. A bundled display font would lift every card, but needs a font file and licence.
- Only 5 animals. Real illustrations would need an illustrator.
- Texts are English. AZ/TR/RU not added for card text.

## QA rules (every card)
One hero number or picture. Nothing under 11pt. No red for wellness. No invented numbers (hidden if missing). "Estimate" shown where it is one.

## Round 4 (illustrations, fonts, designer pass)
- Drawn as vectors: sleep cat, koala, owl, bear, dolphin; tea pot; bus; clear / partly cloudy / cloudy / fog. Previewed in a browser here before adding. They live in Assets.xcassets as SVG.
- Fonts: Anton for big numbers, DM Serif Display for serif text. Both free for apps (SIL Open Font License, licence files are in Paya/Fonts). If the font file is not found the card falls back to the system font, so nothing breaks.
- Card 38 (Body dashboard): amber warning triangles and "Short sleep" broke the "never lead with a negative" rule. Now green check lights that glow when a part of your day went well; parts without data are left out.
- Card 34: "BUMPY" -> "LIVELY".
- Cards 12, 13, 34: reviewed, already one hero number. Left as they are.
- Still needs your eyes: colours and spacing on a real phone.
