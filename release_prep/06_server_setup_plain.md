# Put the Paya server online (plain steps)

## Do this
1. Double-click `tools/Deploy_Paya_Server.command`.
2. If Mac says it is blocked: right-click it, choose Open, choose Open.
3. Answer the questions. Typing secrets is hidden. That is normal.

## What it asks you
- Log in to Supabase (your browser opens).
- Maybe your database password (Supabase website > Settings > Database).
- Your Gemini key (the AI coach needs it).
- Sign in with Apple (optional): Team ID, Key ID, and the .p8 file. Drag the file into the window.
- Database changes: it shows each one. For the "rls_baseline" one it stops. Read it first. Type YES to apply, or press Enter to skip.

## What it does
- Installs the Supabase tool if missing.
- Saves your secrets on the server (never in the repo).
- Updates the database.
- Puts every function online (coach, delete-account, apple-link, verify-purchase when they exist).

## At the end
Green means done. Red means that step failed. Read the line above it.

## Clicks only you can do (Supabase website)
- [ ] Authentication > Email: minimum password length 8
- [ ] Authentication > Attack Protection: turn on Leaked password protection
- [ ] Authentication > URL Configuration: add redirect `paya://auth/callback`
- [ ] Google AI Studio: set a monthly spend cap on the Gemini key

It is safe to run again.

## Step: check database security (READ-ONLY) — S-01
1. Double-click "5 Check Database Security".
2. In Supabase: click the white box, Cmd+V, click RUN.
3. Screenshot the result table and send it to Claude.
4. Claude reads it, then prepares the fix from `supabase/migrations/20261211000100_rls_baseline.sql` (NOT run yet). Nothing changes until the owner says "go".
Columns: `rls_on` must be true on every table. `anon_can_read` must be false. Any `false` in rls_on is a hole.
