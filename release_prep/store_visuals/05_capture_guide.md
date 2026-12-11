# Capture guide: the 10 real screens (owner steps)

You need: your iPhone with the newest Paya build, 20 minutes, and a Mac. Real screens only. Never edit numbers in the picture.

## A. Get the phone ready (once)
1. Best device: any iPhone with Face ID. A Pro Max gives exactly 1320x2868. Other sizes still work (the template crops a sliver).
2. Settings > Display: Dark appearance ON. Text size: default. Turn off Zoomed view.
3. Battery full (plug in). Wi-Fi and cellular on. Turn Low Power Mode OFF (it turns the battery icon yellow).
4. Status bar: iOS cannot be set to 9:41 on a real phone, and the store does not require it. Just take the pictures with a full battery, full signal, no Low Power Mode, and no Focus icon. To stop banners appearing mid-capture, turn Do Not Disturb ON and in Settings > Focus > Do Not Disturb turn OFF "Focus Status"; if the moon icon still shows in the status bar, turn Do Not Disturb OFF and just keep notifications empty instead.
5. Close all banner sources: no pending notifications on screen. Hide the keyboard.
6. Language: capture in English first. For Azerbaijani/Turkish, change iPhone language later and re-capture the same 10 (put them in captures/az/ and captures/tr/). Do not use English screens under a Turkish headline unless you accept that.

## B. Put the right data in the app (so charts look real)
Use your own real history if you have 3+ weeks. If not, log it for real over a few days. Do not invent data inside the app and then claim it is yours; demo data is fine for store pictures but must look like normal use (no 999 values, no joke names).
- Home: Health connected, 7+ days of watch data so rings and Recovery show a real number (not "Building your baseline").
- Train: start a session. Pick a normal lift (e.g. bench press), log 2 sets, be on set 3 with the rest timer running.
- Nutrition: 3 meals logged today. Open the AI estimate result for one meal (photo or typed) with macros visible.
- Watch: a workout running, heart rate visible (take the picture on the watch, see D).
- Sleep: at least 7 nights of sleep. Open Sleep detail.
- Progress: 6+ weeks of workouts, at least one recent PR, streak showing.
- Health: HRV, resting HR and (if you use it) cycle card showing. Hide any card with private medical data you do not want public.
- Ask Paya: ask "How did I sleep this week?" and wait for the answer that uses your numbers. (If the AI needs a key or Pro, set that up first.)
- Lock Screen: start a workout, lock the phone, wait for the rest timer Live Activity; add the Recovery widget to the Lock Screen first.
- Privacy/Pro: open the Paya Pro screen so the one-time purchase and the local-first note are visible. Do not show a price you have not set in App Store Connect.
Rule: never show a red or negative number on the hero of a screen (house rule).

## C. Take the pictures
On the iPhone press Side button + Volume Up together. Then AirDrop all 10 to your Mac (Photos > Select > Share > AirDrop). Delete any with a banner or a keyboard.

## D. Name and place the files (names must match exactly)
Folder: Paya/docs/release/store_visuals/captures/

| Screen | File name |
|---|---|
| Home (rings) | 01_home.png |
| Train, live set | 02_train.png |
| Nutrition AI meal | 03_nutrition.png |
| Apple Watch workout | 04_watch.png |
| Sleep detail | 05_sleep.png |
| Progress | 06_progress.png |
| Health | 07_health.png |
| Ask Paya | 08_coach.png |
| Lock Screen | 09_lockscreen.png |
| Paya Pro / privacy | 10_privacy.png |

Photos come as .PNG from screenshots. If they are .HEIC or .JPG, open in Preview > File > Export > PNG.
Watch (04): on the watch press Side button + Digital Crown. It lands in Photos on the iPhone. The template shows it inside the phone frame, which looks odd for a watch: tell Claude "make the watch slide use a watch frame" before upload.
Localised UI later: captures/az/01_home.png, captures/tr/01_home.png (a language folder wins over the main one).

## E. Make the images
1. Double-click tools/make_store_images.command (first time: if the Mac says "cannot be opened", right-click it > Open > Open).
2. First run installs a helper (about 2 minutes, needs internet; it installs Node only if you already have it, otherwise it opens the Node download page). Run it again after installing Node.
3. Finished pictures: Paya/docs/release/store_visuals/out/en, /az, /tr, plus out/listing_contact_sheet.png.
4. Check each: the log says REAL or PLACEHOLDER per file. PLACEHOLDER files must NOT be uploaded.
5. Upload in App Store Connect > your app > the version > Previews and Screenshots > iPhone 6.9". Order = file numbers 01 to 10.
Optional: `--lang en` or `--only 01_home` after the command in Terminal re-renders less. iPad: see 04_visual_strategy.md section 3.

Tell Claude if the command shows red text. Paste it.
