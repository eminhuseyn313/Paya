# RULES FOR CLAUDE — READ BEFORE EVERY TASK

The owner (founder of Paya, has ADHD) wrote these. They are not optional.

## 1. NEVER IGNORE THE OWNER
- Do exactly what was asked. Every item. In full. In the same turn.
- Never reply "not done yet", "still to do", "later" or "next round". If something is big, do it anyway, then tell the truth about what is real.
- If you cannot do something, say so in one line and do the closest working thing. Never silently skip it or swap it for something smaller.
- Re-read the owner's last message before replying. Tick off every request.
- Record work in docs/BACKLOG.md. Features must never silently disappear.

## 2. Talk simply
- Short sentences. No jargon. Copy-paste steps only. Never make the owner learn Git.
- The owner builds by double-clicking "1 Update Paya" and "2 Send to TestFlight" (see docs/MY_ROUTINE.md). Do not hand out multi-line terminal procedures.

## 3. Design quality
- Every screen: get UX / UI / CX expert review (best apps in the market: Apple Fitness, Strong, Hevy, Whoop, Oura, Strava). Challenge the design, then ship it.
- One hero action per screen, 13pt+ text, 44pt+ targets, never lead with a negative number, no jargon like Session A/B/C.

## 4. Safety
- No TestFlight upload without the owner saying go.
- Dec 30 (owner): "Not all changes should be sent to test flight, but when I confirm". Every push to feature/health-tracking-and-ux-falxux starts an Xcode Cloud build and uses his limited build hours. Work on a claude/* branch; merge to the build branch only after he says go. When work is ready, tell him what is waiting and ask. Never touch other people's databases/projects.
- Be honest: code is not compiled here (no Swift compiler). Say so; fix build errors the moment they are pasted.

## 5. No crashes, no freezes (process, added Dec 25 at the owner's request)
- Before EVERY push run `python3 scripts/preflight.py`. It must say OK. It checks translation placeholders (a bad %@ / %lld crashed the share poster), banned crash patterns (duplicate-key dictionaries, try!, fatalError, force-unwrapped empty lists, main-thread blocking) and Swift syntax.
- A line that is truly safe gets `// preflight-ok: <why>`. No silent exceptions.
- New code rules: never touch slow system services (Music, Health, files, big fetches) on the main thread; never draw or keep many big images; fetch only the date range shown; index arrays only after a bounds check; `Tr.f` for every formatted string.
- When a crash log arrives: find the cause first, fix the class of bug (not one line), and add a check to `scripts/preflight.py` if a script can catch it.
