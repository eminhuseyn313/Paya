-- ============================================================================
-- S-01 RLS BASELINE.  *** NOT RUN. MUST BE REVIEWED BEFORE RUNNING. ***
-- ============================================================================
-- Before you run this:
--   1. Read it. Run it first on a Supabase BRANCH or a copy, not on production.
--   2. Table names were taken from the app's sync code (SyncManager.swift,
--      CloudRestore.swift, PurchaseManager.swift). Every one of them is assumed
--      to have a `user_id uuid` column. The script skips (with a NOTICE) any
--      table that does not exist or has no user_id column, so check the NOTICEs.
--   3. This does NOT drop old policies. Open Dashboard > Authentication > Policies
--      and delete any old "using (true)" or anon policy by hand.
--   4. After running: Dashboard > Advisors > Security. Fix every "RLS disabled"
--      and "policy always true" warning.
--   5. Test with a real signed-in account: sync up, restore, delete account.
--      Delete-account uses the service role, which bypasses RLS (still works).
--
-- What it does for each synced table:
--   - ENABLE row level security
--   - one policy per command (select/insert/update/delete), role `authenticated`
--     only, rows where user_id = auth.uid()
--   - revokes all table access from `anon`
-- user_roles: clients may only SELECT their own row. No insert/update/delete.
-- ============================================================================

do $$
declare
  t text;
  synced_tables text[] := array[
    'profiles',
    'training_sessions','exercise_logs','set_logs',
    'custom_sessions','custom_session_exercises','training_day_configs',
    'body_weight_logs','body_measurement_logs',
    'nutrition_logs','meal_logs','custom_meal_templates','water_event_logs',
    'health_logs','daily_check_ins','mobility_check_ins','soreness_region_logs',
    'outdoor_time_logs','environmental_readings','wellness_insight_records',
    'blood_pressure_logs','symptom_logs','bathroom_logs',
    'medications','medication_dose_logs','user_supplements',
    'experiments','narrative_history_entries','achievements'
  ];
begin
  foreach t in array synced_tables loop
    if to_regclass('public.' || quote_ident(t)) is null then
      raise notice 'SKIPPED % : table does not exist', t;
      continue;
    end if;
    if not exists (select 1 from information_schema.columns
                   where table_schema = 'public' and table_name = t and column_name = 'user_id') then
      raise notice 'SKIPPED % : no user_id column', t;
      continue;
    end if;

    execute format('alter table public.%I enable row level security', t);
    execute format('revoke all on public.%I from anon', t);

    execute format('drop policy if exists %I on public.%I', 'own_rows_select', t);
    execute format('drop policy if exists %I on public.%I', 'own_rows_insert', t);
    execute format('drop policy if exists %I on public.%I', 'own_rows_update', t);
    execute format('drop policy if exists %I on public.%I', 'own_rows_delete', t);

    execute format('create policy %I on public.%I for select to authenticated using ((select auth.uid()) = user_id)', 'own_rows_select', t);
    execute format('create policy %I on public.%I for insert to authenticated with check ((select auth.uid()) = user_id)', 'own_rows_insert', t);
    execute format('create policy %I on public.%I for update to authenticated using ((select auth.uid()) = user_id) with check ((select auth.uid()) = user_id)', 'own_rows_update', t);
    execute format('create policy %I on public.%I for delete to authenticated using ((select auth.uid()) = user_id)', 'own_rows_delete', t);
    raise notice 'RLS enabled on %', t;
  end loop;
end $$;

-- user_roles: read-only for clients (roles are set only by you / the service role).
do $$
begin
  if to_regclass('public.user_roles') is null then
    raise notice 'SKIPPED user_roles : table does not exist';
  else
    alter table public.user_roles enable row level security;
    revoke all on public.user_roles from anon;
    revoke insert, update, delete on public.user_roles from authenticated;
    drop policy if exists own_role_select on public.user_roles;
    create policy own_role_select on public.user_roles for select to authenticated
      using ((select auth.uid()) = user_id);
  end if;
end $$;
