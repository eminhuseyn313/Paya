# 20. Consultant screens: expert review and the redesign

Written after the owner's phone screenshots. Rule 3 of CLAUDE.md says every screen gets a UX, UI and CX review against the best apps. That was skipped the first time. This is the review, and what changed because of it.

## What the owner saw
- A floating bubble asking "Send summary?" that sat on top of the tab bar.
- Five full-width purple buttons for the follow-up questions. The answer showed far below them.
- A grey failure line in the weekly section while the top of the card was fine.
- "Refresh" was small and unclear. The card was very long.
- Small, low-contrast grey notes. The wristband block read like a log line.
- "AI is not available right now" with no reason.

## Benchmarks (what the best apps do)
- **Apple Fitness / Health Summary:** one big number or sentence first, details a tap away, quiet rows below.
- **Whoop:** one clear "what to do today" and one recovery number. Detail lives in sub-screens.
- **Oura:** a short readiness line, "contributors" collapse under it. Calm words, no alarm colours.
- **Strava / Hevy:** one hero action per screen. Lists are compact rows, not big buttons.

## Reviewer 1: UX (flow and effort)
Problems:
1. The card has about 12 things on it. The eye has nowhere to land.
2. Two ways to get AI (Refresh and the questions) with no clear main one.
3. A dialog on every press, even after the person already said Allow.
4. Questions and answers are far apart (cause and effect is lost).
5. Weekly sits inside the card, so its failure looks like the card failing.
6. "Unavailable" does not tell what to do. Guests are not told they need an account.

Decisions:
- Summary first, one hero button, everything else collapsed.
- The answer appears directly under the chosen question chip.
- Weekly is its own row that opens a sheet with its own button and its own messages.
- A bottom sheet (not a bubble). It has an "Ask me before each send" switch, so people who trust it are not asked every time.
- Every failure says the real reason and offers the next step: Sign in, or Test AI connection.

## Reviewer 2: UI (layout, type, contrast)
Problems: five equal purple bars, tiny footnotes in grey on dark, a 12-line stack, a log-like wristband block, a 17-pt text in a heavy tinted box next to 13-pt text with weak contrast.

Decisions:
- Order: label and "..." menu, headline, team summary box, ONE purple hero button, one status line, then quiet 44-pt rows.
- Small text is 13 pt minimum and uses the brighter secondary colour, never the dim one.
- Follow-up questions are a horizontal row of chips (44 pt high). One chip is selected at a time.
- Experts are a group that is closed by default. Inside, an accordion: one open at a time.
- Thumbs and "What Paya shares" and "Test AI connection" move into the "..." menu. They are not daily actions.
- Wristband is one small row: "Fitbit · synced 16 min ago". Tap for the list. If nothing is connected, the same row says "Connect your wristband".
- No red. Amber is only for "needs attention".
- Reduce Motion: no animation when it is on. VoiceOver: rows say Expanded / Collapsed, the answer is read as "Answer: ...", icons have labels.

## Reviewer 3: CX (trust, honesty, money)
Problems: the person cannot tell whether AI or the phone wrote the note, or how many AI messages are left. Free people have 5 a month and an automatic call would burn them.

Decisions:
- One status line: "AI feedback · 4 of 5 AI messages left this month" or "Rule-based (private, offline)".
- Automatic daily AI is a setting, OFF by default, offered only to Pro people. Free people use the button.
- The send sheet names what is shared in one plain sentence and links to the full preview ("What Paya shares").
- The wellness voice always ends with "Your own doctor has the final say." Estimate, not medical.
- If AI is not set up (guest, offline, server problem), the phone note still shows and nothing looks broken.

## The "AI not available" investigation
Likely causes, in order:
1. **The server threw the answer away.** The old output check demanded all five experts, every field, and dropped the whole answer if one sentence had a never-say word. Real model output often misses one field. The server then answered 502 "bad model output" and the phone only said "not available". Fixed: the server now keeps what is good and drops only the bad part. The phone now accepts code fences, text around the JSON, other key names and a panel with missing experts, and fills any gap from its own rule-based note. (Needs a redeploy of the coach function to take effect on the server side. The phone side works without it.)
2. **Not signed in.** Guests have no token. The phone said nothing useful. Now: "AI needs a free Paya account", with a Sign in button.
3. **Nothing logged.** The server refuses an empty summary (400). Now: "Log a meal, sleep or a workout first."
4. **Server not deployed or no key.** Now the real reason shows (404, 500 "not configured", 502).

Every failure now shows its reason and a "Test AI connection" button. The test runs: switch on, AI allowed, signed in, phone reaches the server, server answers (a deliberately empty request, so it costs no AI message and sends no health data), AI messages left. A second button runs a full test with a tiny made-up sample (it uses 1 AI message). A "Details" line (for example `AI1 on=1 consent=1 token=1 net=1 srv=400 'bad request' used=2/5 pro=0`) can be copied and sent.

## What is still not done
- The other AI cards (Ask Paya, food import, program review) still use the old floating dialog. They were not part of this review.
- Not compiled. Not seen on a phone.
