# Paya on Xcode Cloud (builds reach TestFlight without your Mac)

Emin, Dec 30: "while I'm far away from home you can build, test and send to test flight".

## What is ready in the repo
- Shared schemes "Paya" (iPhone app with the Watch app and widgets inside) and "Paya Watch".
- Automatic signing, team XYY5Y3F4W5. No secret files needed (Supabase keys fall back to the public anon key).
- ci_scripts/ci_post_clone.sh: the duplicate-key check and preflight run first; a failing check stops the build.
- ci_scripts/ci_post_xcodebuild.sh: TestFlight "What to Test" from the last 8 changes.

## One time, on your Mac (about 10 minutes, only you can do it)
1. Double-click "1 Update Paya". Xcode opens.
2. In Xcode's menu bar: Integrate → Create Workflow… → pick Paya → Next. Sign in with your Apple ID if asked.
3. When Xcode asks for the code: Grant Access → it opens App Store Connect → install the Xcode Cloud app on GitHub for eminhuseyn313/Paya.
4. Edit the workflow:
   - Start Condition: Branch Changes → feature/health-tracking-and-ux-falxux.
   - Actions: Archive · iOS · scheme Paya · Deployment: TestFlight (Internal Testing Only).
   - Post-Actions: TestFlight Internal Testing → your internal group (you).
   - Save.
5. App Store Connect → Apps → Paya → Xcode Cloud → Settings → Build Number → Next build number: 1000 (your Mac used ~611, the number has to go up).

## After that
- Every change I push to the build branch → cloud build → TestFlight (internal: you). External testers (your wife, testers) still only on your word.
- Free plan: 25 build hours a month with the Apple Developer Program. One Paya build is roughly 15–25 minutes.
- If a cloud build fails, the result shows on the GitHub commit; I read it and fix it. Not checked yet: confirmed after the first cloud build.
