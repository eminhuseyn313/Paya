-- QA Dec 31: account deletion that cannot get stuck (App Store guideline 5.1.1(v)).
-- Safe to run more than once (create or replace). Deletes nothing when you run it:
-- it only replaces the function. The delete-account server function calls it for one person.
--
-- What was wrong: the old delete_user_data deleted tables in no fixed order. If one table
-- points at another (for example set_logs -> exercise_logs -> training_sessions) without
-- "on delete cascade", deleting the parent first fails and the whole account deletion fails.
--
-- What this version does:
--   1. Deletes children before parents, in a fixed order (list below).
--   2. Then any other public table with a user_id column (new tables are not forgotten).
--   3. Skips a table that does not exist (to_regclass) or has no user_id column.
--   4. If a delete is blocked by a link from another table, it tries that table again
--      after the others (up to 6 rounds), so an order mistake cannot block deletion.
--   5. If something is still left at the end, it stops with an error and NOTHING is deleted
--      (all or nothing), so the app shows "deletion failed" instead of half-deleting.
-- Rows linked to the person by other columns (crews / challenges they created, claps, blocks,
-- reports, invites) are removed by "on delete cascade" when the server function deletes the
-- sign-in account right after this.

create or replace function public.delete_user_data(uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare
  -- QA Dec 31: children first, parents last. Unknown or missing tables are skipped.
  ordered text[] := array[
    'set_logs', 'exercise_logs', 'training_sessions',
    'custom_session_exercises', 'custom_sessions', 'training_day_configs',
    'meal_logs', 'nutrition_logs', 'custom_meal_templates', 'water_event_logs',
    'medication_dose_logs', 'medications', 'user_supplements',
    'health_logs', 'daily_check_ins', 'mobility_check_ins', 'soreness_region_logs',
    'outdoor_time_logs', 'environmental_readings', 'wellness_insight_records',
    'blood_pressure_logs', 'symptom_logs', 'bathroom_logs',
    'body_weight_logs', 'body_measurement_logs',
    'experiments', 'narrative_history_entries', 'achievements',
    'challenge_daily', 'challenge_baton', 'challenge_members',
    'crew_daily', 'crew_status', 'crew_photos', 'crew_members',
    'coach_usage', 'apple_tokens', 'pro_entitlements', 'user_roles',
    'profiles'
  ];
  todo   text[] := '{}';
  failed text[];
  t      text;
  attempt int;
begin
  -- QA Dec 31: the fixed list first, then every other public table that has a user_id column.
  foreach t in array ordered loop
    if to_regclass(format('public.%I', t)) is not null then
      todo := todo || t;
    end if;
  end loop;
  for t in
    select c.table_name::text from information_schema.columns c
    join information_schema.tables x on x.table_schema = c.table_schema and x.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and x.table_type = 'BASE TABLE'
    order by c.table_name
  loop
    if not (t = any(todo)) then todo := todo || t; end if;
  end loop;

  -- QA Dec 31: delete; a table blocked by a link is tried again in the next round.
  for attempt in 1..6 loop
    failed := '{}';
    foreach t in array todo loop
      if to_regclass(format('public.%I', t)) is null then continue; end if;
      if not exists (select 1 from information_schema.columns
                     where table_schema = 'public' and table_name = t and column_name = 'user_id') then
        continue;
      end if;
      begin
        execute format('delete from public.%I where user_id = $1', t) using uid;
      exception when foreign_key_violation then
        failed := failed || t;
      end;
    end loop;
    exit when cardinality(failed) = 0;
    todo := failed;
  end loop;

  if cardinality(failed) > 0 then
    raise exception 'delete_user_data: could not delete from %', array_to_string(failed, ', ');
  end if;
end $$;

-- QA Dec 31: only the delete-account server function (service role) may run it.
revoke all on function public.delete_user_data(uuid) from public, anon, authenticated;
grant execute on function public.delete_user_data(uuid) to service_role;
