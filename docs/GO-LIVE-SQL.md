# Go live: database, server and settings

<!-- QA Dec 31 -->
Last updated: December 31, 2026.

Do the steps in this order. Each SQL step is the same every time:

1. Open the file on GitHub or in the Paya folder and copy all of it.
2. Supabase → **SQL Editor** → **New query** → paste → green **Run**.
3. Red error? Stop. Take a screenshot and send it to Claude.

## Part 1. Read-only checks first (change nothing)

Paste each one on its own and take a screenshot of the result.

**Q1 — which tables are protected:**

```sql
select c.relname, c.relrowsecurity rls, has_table_privilege('anon',c.oid,'select') anon_read from pg_class c where c.relnamespace='public'::regnamespace and c.relkind in ('r','p') order by 2,1;
```

**Q3 — the edit guards on Gym Duo and challenges:**

```sql
select tgrelid::regclass, tgname from pg_trigger where not tgisinternal and tgrelid in ('public.crews'::regclass,'public.crew_members'::regclass,'public.challenge_members'::regclass);
```

(If it says a table does not exist, run Part 2 first, then Q3 again.)
After Part 2 you should see `crews_guard`, `crew_members_guard` and `challenge_members_guard`.

**Q4 — which tables point at which (for account deletion):**

```sql
select conrelid::regclass child, confrelid::regclass parent, confdeltype from pg_constraint where contype='f' and connamespace='public'::regnamespace order by 1;
```

`confdeltype` = `c` means "deleted together". `a` or `r` means "blocks the delete". The new
account-deletion function (step 7) handles both, so this is only for your records.

## Part 2. Run these files, in this order

| # | File (in `supabase/`) | Safe to run twice? |
|---|---|---|
| 1 | `migrations/20261223000000_gym_duo_crews.sql` | Yes |
| 2 | `migrations/20261223010000_crew_status.sql` | Yes |
| 3 | `migrations/20261219000000_sync_new_exercise_fields.sql` | Yes (only adds missing columns) |
| 4 | `safe_setup.sql` (or double-click **4 Copy Database Setup**) | Yes |
| 5 | `fix_crew_photos_25dec.sql` | Yes |
| 6 | `migrations/20261211000100_rls_baseline.sql` — **only after Q1 and the step below** | Yes |
| 7a | `migrations/20261231000000_challenge_members_guard.sql` | Yes |
| 7b | `migrations/20261231000100_delete_user_data_ordered.sql` | Yes |
| 8 | `give_pro_to_testers.sql` — once, before launch (type the emails first, see below) | Yes |

Notes:

- Step 4 already contains steps 7a and 7b. Running 7a and 7b again is harmless.
- Do **not** run `migrations/20261231000200_custom_sessions_unique.sql` yet. It is switched off on
  purpose (the app must change first, the file says why).
- Step 6 locks every synced table to its owner. Before it, do the next step.

### Before step 6: remove "everyone can read" rules

Old rules with `using (true)` let anyone read a table. First see them (read-only):

```sql
select tablename, policyname, cmd, roles, qual, with_check from pg_policies where schemaname = 'public' and (qual = 'true' or with_check = 'true') order by 1, 2;
```

Screenshot it. Then remove them from the tables Paya backs up (only those tables, nothing else):

```sql
do $$
declare r record;
begin
  for r in
    select tablename, policyname from pg_policies
    where schemaname = 'public' and (qual = 'true' or with_check = 'true')
      and tablename in ('profiles','training_sessions','exercise_logs','set_logs',
        'custom_sessions','custom_session_exercises','training_day_configs',
        'body_weight_logs','body_measurement_logs','nutrition_logs','meal_logs',
        'custom_meal_templates','water_event_logs','health_logs','daily_check_ins',
        'mobility_check_ins','soreness_region_logs','outdoor_time_logs','environmental_readings',
        'wellness_insight_records','blood_pressure_logs','symptom_logs','bathroom_logs',
        'medications','medication_dose_logs','user_supplements','experiments',
        'narrative_history_entries','achievements','user_roles')
  loop
    execute format('drop policy if exists %I on public.%I', r.policyname, r.tablename);
    raise notice 'removed % on %', r.policyname, r.tablename;
  end loop;
end $$;
```

Then run step 6. Then run Q1 again: every Paya table should show `rls = true` and
`anon_read = false`.

### Step 8: give Pro to testers

Double-click **6 Give Pro to Testers** (or copy `give_pro_to_testers.sql`). Before you press Run,
type the tester emails on this line in the pasted text:

```sql
tester_emails text[] := array['first@example.com', 'second@example.com'];
```

Left empty, nobody gets Pro. Your own account always becomes admin.

## Part 3. Put the server functions online again

Three server functions changed: **food-search**, **delete-account**, **verify-purchase**.
Double-click **3 Setup AI Server**. It puts all functions online (press Enter to skip the keys
you already gave).

- **food-search** now needs a signed-in person. The app build must send the person's sign-in
  token for food search (one small app change in `SupabaseClient.searchFoodsUSDA`). Until that
  build is on the phones, USDA food search returns nothing; offline foods and Open Food Facts
  still work.
- **delete-account** now deletes stored files in every folder and gives the app a plain
  "deletion failed" message (the details stay in the server log).
- **verify-purchase** now refuses test (Sandbox) purchases unless you allow them (next part).

## Part 4. Settings to change

**Test purchases (PAYA_ALLOW_SANDBOX).** Supabase → Edge Functions → **Secrets**.

- While TestFlight testers or Apple's App Review are testing: add `PAYA_ALLOW_SANDBOX` = `true`.
  Apple's reviewers buy with Sandbox, so keep it on during each review.
- After launch, when nobody is testing: delete it (or set it to `false`). Real purchases always work.

**Sign-up protection.** Supabase → Authentication:

- **Sign In / Providers → Email:** turn on **Confirm email**. Make the App Review demo account
  first and confirm it from its email, so the reviewer can sign in.
- **Attack Protection → CAPTCHA: leave it OFF for now.** The app does not send a CAPTCHA answer
  yet, so turning it on would stop email sign-up and email sign-in in the app. It needs an app
  change first (a CAPTCHA step on the sign-up screen). Until then, keep the Supabase
  **Rate Limits** (Authentication → Rate Limits) at their defaults or lower.

**AI cost cap.** Google AI Studio → your project → **Billing / Spend**: set a monthly spending
limit (for example the most you are happy to pay in a month). The AI coach then stops instead of
running up a bill.

## Done when

- Q1: every Paya table `rls = true`, `anon_read = false`.
- Q3: three guards listed.
- On a test account: sync, restore, then **Settings → Account → Delete Account** works.
