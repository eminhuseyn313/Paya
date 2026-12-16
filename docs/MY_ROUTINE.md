# My routine (no Claude needed)

## The idea
- A **branch** is a version of the code. Mine is `feature/health-tracking-and-ux-falxux`.
- GitHub has the newest copy. My Mac has a copy. **Pull** = bring GitHub's newest to my Mac.
- Xcode shows the branch name at the bottom/top. If it does not end with `-falxux`, it is the wrong one.

## Every time I want the newest build
1. Quit Xcode (Cmd+Q). Xcode rewrites Localizable.xcstrings and that BLOCKS git pull.
2. Terminal:
   cd /Users/eminhuseynzade/Desktop/Paya/.claude/worktrees/hungry-poitras-02cba9
   git stash
   git pull
   git log -1 --oneline   (must match the commit Claude gave me)
   open -a Xcode Paya.xcodeproj
3. Check the branch name ends with `-falxux`.
4. Shift+Cmd+K (clean), delete the app from the phone, then Cmd+R. Check Settings > App version.
5. Build: pick the Paya scheme, Cmd+B. Then pick the Watch scheme, Cmd+B.

## If something looks wrong
- "Switch to main?" popup -> **Cancel**. Never switch.
- `git status` shows what is changed on my Mac. "nothing to commit" = clean, safe to pull.
- `git branch --show-current` prints the current branch name.
- `git log --oneline -5` shows the last 5 changes. The top one should match what Claude told me.
- Pull says "local changes would be overwritten" -> stop, do not discard. Ask Claude or run `git stash` (puts changes aside safely) then `git pull`.
- Lost the folder? Terminal: `find ~ -name Paya.xcodeproj -maxdepth 6 2>/dev/null`

## Upload to TestFlight
1. Pick scheme Paya, destination "Any iOS Device (arm64)".
2. Product > Archive.
3. Organizer opens > Distribute App > App Store Connect > Upload.
4. Build number must be higher than the last one uploaded (now 29).

## Supabase coach function (AI)
Supabase dashboard > Edge Functions > coach > paste `supabase/functions/coach/index.ts` > Deploy.
Needed after every change to that file.

## Compile error?
Click the red error in Xcode, copy the message and the file name. Paste both to Claude.

## EASY WAY (use this)
- Get new code: double-click **"1 Update Paya.command"** in the Paya folder (closes Xcode, updates, reopens).
- Send to TestFlight: double-click **"2 Send to TestFlight.command"** (only when you tell me to go).
First time only, if macOS blocks it: right-click → Open.

## Morning Brief (one-time Xcode step)
Xcode > click the Paya target > Signing & Capabilities > HealthKit > tick "Background Delivery".
Without this the brief still works when you open Paya, but it cannot wake up by itself when your band's sleep arrives.
