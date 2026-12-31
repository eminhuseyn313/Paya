-- Paya: safe database setup (small, repeatable changes, incl. Gym Duo group challenges Dec 26). The risky database-protection file is NOT in here.
-- Safe to run twice.

-- ===== 20261114000000_delete_user_data.sql (replaced by 20261231000100_delete_user_data_ordered.sql) =====
-- QA Dec 31: deletes children before parents, skips missing tables, retries blocked ones.
-- Called only by the delete-account Edge Function (service role).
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

-- ===== 20261211000000_coach_usage.sql =====
-- S-03: monthly per-user quota for the `coach` Edge Function.
-- NOT RUN. Review, then apply yourself (Supabase dashboard SQL editor or `supabase db push`).
-- The function is called only by the coach Edge Function with the service role.

create table if not exists public.coach_usage (
  user_id uuid not null,
  month   date not null,            -- first day of the month (UTC)
  n       integer not null default 0,
  primary key (user_id, month)
);

alter table public.coach_usage enable row level security;
-- No policies on purpose: clients can neither read nor write this table.
revoke all on public.coach_usage from anon, authenticated;

-- Atomically adds 1 and returns true while the user is under `cap`; false once over.
create or replace function public.coach_consume_quota(uid uuid, cap integer)
returns boolean language plpgsql security definer set search_path = public as $$
declare used integer;
begin
  insert into public.coach_usage (user_id, month, n)
  values (uid, date_trunc('month', (now() at time zone 'utc'))::date, 1)
  on conflict (user_id, month) do update set n = public.coach_usage.n + 1
  returning n into used;
  return used <= cap;
end $$;

revoke all on function public.coach_consume_quota(uuid, integer) from public, anon, authenticated;
grant execute on function public.coach_consume_quota(uuid, integer) to service_role;

-- ===== 20261212000000_apple_tokens.sql =====
-- Sign in with Apple refresh tokens, kept so Delete Account can revoke them
-- (App Store guideline 5.1.1(v)).
-- NOT RUN. Review, then apply yourself (Supabase dashboard SQL editor or `supabase db push`).
-- Only the apple-link and delete-account Edge Functions touch it (service role).

create table if not exists public.apple_tokens (
  user_id       uuid primary key,
  refresh_token text not null,
  updated_at    timestamptz not null default now()
);

alter table public.apple_tokens enable row level security;
-- No policies on purpose: clients can neither read nor write this table.
revoke all on public.apple_tokens from anon, authenticated;

-- ===== 20261212000100_pro_entitlements.sql =====
-- Server-side Pro status, written ONLY by the verify-purchase Edge Function (service role).
-- NOT RUN. Review, then apply yourself (Supabase dashboard SQL editor or `supabase db push`).
-- The coach function reads it to pick the monthly AI cap (Pro 60, free 5).

create table if not exists public.pro_entitlements (
  user_id                 uuid primary key references auth.users(id) on delete cascade,
  product_id              text not null,
  expires_at              timestamptz,            -- null = lifetime
  original_transaction_id text not null,
  updated_at              timestamptz not null default now()
);

-- One Apple purchase can unlock one account at a time.
create unique index if not exists pro_entitlements_otid_key
  on public.pro_entitlements (original_transaction_id);

alter table public.pro_entitlements enable row level security;

-- Users may read their own row. No insert/update/delete policies on purpose:
-- only the service role (which bypasses RLS) can write.
drop policy if exists "pro_entitlements_select_own" on public.pro_entitlements;
create policy "pro_entitlements_select_own" on public.pro_entitlements
  for select to authenticated using (user_id = auth.uid());

revoke all on public.pro_entitlements from anon, authenticated;
grant select on public.pro_entitlements to authenticated;


-- ===== 20261223000200_dose_meta.sql =====
-- Supplements and medicines (backlog wave 2): keeps each item's dose times, stock, per dose,
-- course and prescriber in the cloud backup, so a new phone gets them back.
-- Safe: only ADDS one nullable text column to two tables. Existing rows and policies are not touched. Run it once.
alter table public.user_supplements add column if not exists dose_meta text;
alter table public.medications add column if not exists dose_meta text;

-- ===== 20261224000000_crew_photos.sql =====
-- Backlog BF2 (Dec 24): Gym Duo "My photo". One small head-and-shoulders picture per person
-- (base64 JPEG, about 300 x 400, under 80 KB), only when the person switched "My photo" on.
-- Crew-mates who aren't blocked can read it; you write only your own row. Safe to run more than once.

create table if not exists public.crew_photos (
  user_id     uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  photo_jpeg  text check (photo_jpeg is null or char_length(photo_jpeg) <= 110000),
  updated_at  timestamptz not null default now()
);

alter table public.crew_photos enable row level security;
revoke all on public.crew_photos from anon;

drop policy if exists photos_select on public.crew_photos;
drop policy if exists photos_insert on public.crew_photos;
drop policy if exists photos_update on public.crew_photos;
drop policy if exists photos_delete on public.crew_photos;
create policy photos_select on public.crew_photos for select to authenticated
  using (user_id = auth.uid() or public.crew_shares_with(user_id));
create policy photos_insert on public.crew_photos for insert to authenticated
  with check (user_id = auth.uid());
create policy photos_update on public.crew_photos for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
create policy photos_delete on public.crew_photos for delete to authenticated
  using (user_id = auth.uid());

-- ===== 20261226000000_challenges.sql =====
-- ============================================================================
-- GYM DUO GROUP CHALLENGES (backlog GG, Emin's picks Dec 26: 1A 2B 3A 4B 5B 6B 7A 8A 9A 10A 11A 12B)
-- Safe to run more than once. Nothing in the Gym Duo crew tables changes.
-- ============================================================================
-- What it adds
--   challenges          one challenge: sport, what is counted, finish line, last day, kind (race / teams / relay)
--   challenge_members   2 to 20 people, their team, and what each person shares
--   challenge_invites   short codes, valid 7 days
--   challenge_daily     one row per person per day per challenge: active?, the counted number, extras
--   challenge_claps     "well done" taps
--   challenge_baton     relay: who took today
--
-- Privacy
--   - Nobody sees anything until they join with a code.
--   - Rows are readable only by members of the same challenge who have not blocked each other
--     (blocks are the existing crew_blocks table).
--   - The counted number is always shared (the race needs it). Steps / km / minutes, volume / sets
--     and the muscle map are NULL unless that person switched them on for this challenge.
--   - No set weights, no routes, no body weight, ever.
--   - Everything is deleted with the account (on delete cascade from auth.users).
-- ============================================================================

create table if not exists public.challenges (
  id          uuid primary key default gen_random_uuid(),
  created_by  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  sport       text not null check (sport in ('gym','walk','run','swim','ride','hike','yoga','ball','dance','hiit','all','sleep','water')),
  metric      text not null check (metric in ('days','volume','sets','steps','km','minutes','meters','ascent','hours','goal_days')),
  kind        text not null default 'race' check (kind in ('race','teams','relay')),
  target      numeric not null check (target > 0 and target <= 100000000),
  starts_on   date not null default current_date,
  ends_on     date not null default (current_date + 30),
  created_at  timestamptz not null default now(),
  check (ends_on > starts_on and ends_on <= starts_on + 120)
);

create table if not exists public.challenge_members (
  challenge_id   uuid not null references public.challenges(id) on delete cascade,
  user_id        uuid not null default auth.uid() references auth.users(id) on delete cascade,
  display_name   text not null check (char_length(display_name) between 1 and 30),
  invite_code    text,
  team           smallint not null default 0 check (team in (0, 1)),
  share_numbers  boolean not null default true,
  share_details  boolean not null default false,
  share_muscles  boolean not null default false,
  muscles        jsonb check (muscles is null or pg_column_size(muscles) <= 4000),
  muscles_at     timestamptz,
  joined_at      timestamptz not null default now(),
  left_at        timestamptz,
  primary key (challenge_id, user_id)
);

create table if not exists public.challenge_invites (
  code          text primary key check (code ~ '^[A-Z0-9]{6}$'),
  challenge_id  uuid not null references public.challenges(id) on delete cascade,
  created_by    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  expires_at    timestamptz not null default (now() + interval '7 days')
);

create table if not exists public.challenge_daily (
  challenge_id  uuid not null references public.challenges(id) on delete cascade,
  user_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  day           date not null,
  active        boolean not null default false,
  value         numeric not null default 0 check (value >= 0 and value <= 10000000),
  steps         integer,
  distance_km   numeric,
  minutes       integer,
  volume_kg     numeric,
  sets          integer,
  updated_at    timestamptz not null default now(),
  primary key (challenge_id, user_id, day)
);

create table if not exists public.challenge_claps (
  challenge_id  uuid not null references public.challenges(id) on delete cascade,
  from_user     uuid not null default auth.uid() references auth.users(id) on delete cascade,
  to_user       uuid not null references auth.users(id) on delete cascade,
  day           date not null default current_date,
  primary key (challenge_id, from_user, to_user, day)
);

create table if not exists public.challenge_baton (
  challenge_id  uuid not null references public.challenges(id) on delete cascade,
  day           date not null,
  user_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  taken_at      timestamptz not null default now(),
  primary key (challenge_id, day)
);

-- Helpers (security definer, so policies on challenge_members do not recurse) ----

create or replace function public.challenge_is_member(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from challenge_members m
                 where m.challenge_id = c and m.user_id = auth.uid() and m.left_at is null);
$$;

create or replace function public.challenge_active_count(c uuid) returns integer
language sql stable security definer set search_path = public as $$
  select count(*)::int from challenge_members m where m.challenge_id = c and m.left_at is null;
$$;

create or replace function public.challenge_not_blocked(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select other = auth.uid() or not exists (
    select 1 from crew_blocks k
    where (k.blocker = auth.uid() and k.blocked = other) or (k.blocker = other and k.blocked = auth.uid()));
$$;

create or replace function public.challenge_shares_with(c uuid, other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select other = auth.uid() or (
    public.challenge_is_member(c)
    and exists (select 1 from challenge_members m where m.challenge_id = c and m.user_id = other and m.left_at is null)
    and public.challenge_not_blocked(other));
$$;

create or replace function public.challenge_invite_ok(c uuid, k text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from challenge_invites i
                 where i.challenge_id = c and i.code = k and i.expires_at > now())
     and public.challenge_active_count(c) < 20;
$$;

-- QA Dec 31: functions are runnable by PUBLIC by default, so revoking from anon alone did nothing.
revoke all on function public.challenge_is_member(uuid), public.challenge_active_count(uuid),
  public.challenge_not_blocked(uuid), public.challenge_shares_with(uuid, uuid),
  public.challenge_invite_ok(uuid, text) from public, anon;
grant execute on function public.challenge_is_member(uuid), public.challenge_active_count(uuid),
  public.challenge_not_blocked(uuid), public.challenge_shares_with(uuid, uuid),
  public.challenge_invite_ok(uuid, text) to authenticated;

-- challenges: id, creator, sport, what is counted and the start never change after creation.
create or replace function public.challenges_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if new.id <> old.id or new.created_by <> old.created_by or new.created_at <> old.created_at
     or new.sport <> old.sport or new.metric <> old.metric or new.kind <> old.kind or new.starts_on <> old.starts_on then
    raise exception 'challenges: only the finish line and the last day can change';
  end if;
  return new;
end $$;
drop trigger if exists challenges_guard on public.challenges;
create trigger challenges_guard before update on public.challenges
  for each row execute function public.challenges_guard();

-- Row level security --------------------------------------------------------

alter table public.challenges        enable row level security;
alter table public.challenge_members enable row level security;
alter table public.challenge_invites enable row level security;
alter table public.challenge_daily   enable row level security;
alter table public.challenge_claps   enable row level security;
alter table public.challenge_baton   enable row level security;

revoke all on public.challenges, public.challenge_members, public.challenge_invites, public.challenge_daily,
  public.challenge_claps, public.challenge_baton from anon;

drop policy if exists ch_select on public.challenges;
create policy ch_select on public.challenges for select to authenticated
  using (created_by = auth.uid() or public.challenge_is_member(id));
drop policy if exists ch_insert on public.challenges;
create policy ch_insert on public.challenges for insert to authenticated
  with check (created_by = auth.uid());
drop policy if exists ch_update on public.challenges;
create policy ch_update on public.challenges for update to authenticated
  using (created_by = auth.uid()) with check (created_by = auth.uid());

drop policy if exists chm_select on public.challenge_members;
create policy chm_select on public.challenge_members for select to authenticated
  using (user_id = auth.uid() or (public.challenge_is_member(challenge_id) and public.challenge_not_blocked(user_id)));
drop policy if exists chm_insert on public.challenge_members;
create policy chm_insert on public.challenge_members for insert to authenticated
  with check (
    user_id = auth.uid() and (
      exists (select 1 from public.challenges c where c.id = challenge_id and c.created_by = auth.uid())
      or public.challenge_invite_ok(challenge_id, invite_code)
    )
  );
drop policy if exists chm_update on public.challenge_members;
create policy chm_update on public.challenge_members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

drop policy if exists chi_select on public.challenge_invites;
create policy chi_select on public.challenge_invites for select to authenticated
  using (public.challenge_is_member(challenge_id));
drop policy if exists chi_insert on public.challenge_invites;
create policy chi_insert on public.challenge_invites for insert to authenticated
  with check (created_by = auth.uid() and public.challenge_is_member(challenge_id));

drop policy if exists chd_select on public.challenge_daily;
create policy chd_select on public.challenge_daily for select to authenticated
  using (public.challenge_shares_with(challenge_id, user_id));
drop policy if exists chd_insert on public.challenge_daily;
create policy chd_insert on public.challenge_daily for insert to authenticated
  with check (user_id = auth.uid() and public.challenge_is_member(challenge_id));
drop policy if exists chd_update on public.challenge_daily;
create policy chd_update on public.challenge_daily for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid() and public.challenge_is_member(challenge_id));

drop policy if exists chc_select on public.challenge_claps;
create policy chc_select on public.challenge_claps for select to authenticated
  using (public.challenge_is_member(challenge_id));
drop policy if exists chc_insert on public.challenge_claps;
create policy chc_insert on public.challenge_claps for insert to authenticated
  with check (from_user = auth.uid() and public.challenge_shares_with(challenge_id, to_user));
drop policy if exists chc_update on public.challenge_claps;
create policy chc_update on public.challenge_claps for update to authenticated
  using (from_user = auth.uid()) with check (from_user = auth.uid() and public.challenge_shares_with(challenge_id, to_user));

drop policy if exists chb_select on public.challenge_baton;
create policy chb_select on public.challenge_baton for select to authenticated
  using (public.challenge_is_member(challenge_id));
drop policy if exists chb_insert on public.challenge_baton;
create policy chb_insert on public.challenge_baton for insert to authenticated
  with check (user_id = auth.uid() and public.challenge_is_member(challenge_id));

-- Friends' faces ("Mənim şəklim") also show to people in the same challenge.
-- An extra read rule; the crew rule on crew_photos stays as it is.
create or replace function public.challenge_mate(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from challenge_members a join challenge_members b on a.challenge_id = b.challenge_id
                 where a.user_id = auth.uid() and b.user_id = other and a.left_at is null and b.left_at is null)
     and public.challenge_not_blocked(other);
$$;
revoke all on function public.challenge_mate(uuid) from public, anon;   -- QA Dec 31
grant execute on function public.challenge_mate(uuid) to authenticated;   -- QA Dec 31
do $$ begin
  if to_regclass('public.crew_photos') is not null then
    execute 'drop policy if exists photos_select_challenge on public.crew_photos';
    execute 'create policy photos_select_challenge on public.crew_photos for select to authenticated using (public.challenge_mate(user_id))';
  end if;
end $$;

create index if not exists challenge_members_user_idx on public.challenge_members(user_id);
create index if not exists challenge_daily_day_idx on public.challenge_daily(challenge_id, day);

-- ===== 20261231000000_challenge_members_guard.sql (QA Dec 31) =====
-- QA Dec 31: guard on challenge_members edits ---------------------------------------------
create or replace function public.challenge_members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- service role / SQL editor
  -- QA Dec 31: the challenge, the person and the join time never change
  if new.challenge_id <> old.challenge_id or new.user_id <> old.user_id or new.joined_at <> old.joined_at then
    raise exception 'challenge_members: challenge, person and join time cannot change';
  end if;
  -- QA Dec 31: coming back after leaving needs the creator or a valid invite, and a free place
  if old.left_at is not null and new.left_at is null then
    if not exists (select 1 from challenges c where c.id = new.challenge_id and c.created_by = auth.uid())
       and not public.challenge_invite_ok(new.challenge_id, new.invite_code) then
      raise exception 'challenge_members: a valid invite is needed to join again';
    end if;
    -- QA Dec 31: the 20-person cap (challenge_invite_ok checks it too; this also covers the creator).
    -- This row still has left_at set, so it is not counted yet.
    if public.challenge_active_count(new.challenge_id) >= 20 then
      raise exception 'challenge_members: this challenge is full';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists challenge_members_guard on public.challenge_members;
create trigger challenge_members_guard before update on public.challenge_members
  for each row execute function public.challenge_members_guard();

-- (Trigger functions cannot be called directly, so they need no grants. Same as crew_members_guard.)
