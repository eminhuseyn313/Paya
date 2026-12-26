# AI coach setup (Gemini) — step by step

Your key stays on the server. It never goes in the app or in chat.

1. **Get a key.** Open https://aistudio.google.com/apikey → Create API key → copy it.
2. **Install the Supabase CLI** (Mac Terminal): `brew install supabase/tap/supabase`
3. **Log in:** `supabase login` (opens browser).
4. **Go to the repo:** `cd path/to/Paya`
5. **Link the project:** `supabase link --project-ref bpvvodmhgdrfjxvdjjqu`
6. **Save the key as a secret** (replace the text, keep the quotes):
   `supabase secrets set GEMINI_API_KEY="PASTE_KEY_HERE"`
7. **Deploy:** `supabase functions deploy coach`
8. **Check the model name.** In `supabase/functions/coach/index.ts`, the line `const MODEL = "gemini-2.0-flash"` must be a model your key can use (see AI Studio model list). If it errors, change it and run step 7 again.
9. **Test in the app:** Insights → Session advisor → "Ask AI" → accept the consent dialog. You must be signed in.

If it fails: Supabase dashboard → Edge Functions → coach → Logs.
Delete the key any time: `supabase secrets unset GEMINI_API_KEY`.

## If `brew install` fails (Command Line Tools error)
Skip the terminal. Use the dashboard:
1. supabase.com → your project → **Edge Functions** → **Deploy a new function** → name it `coach`.
2. Paste the contents of `supabase/functions/coach/index.ts` → Deploy.
3. **Edge Functions → Secrets** → add `GEMINI_API_KEY` = your key.
(Or fix the tool: System Settings → Software Update → install Command Line Tools, or `sudo rm -rf /Library/Developer/CommandLineTools && sudo xcode-select --install`, then rerun brew.)
