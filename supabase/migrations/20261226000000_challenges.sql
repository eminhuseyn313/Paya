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

revoke all on function public.challenge_is_member(uuid), public.challenge_active_count(uuid),
  public.challenge_not_blocked(uuid), public.challenge_shares_with(uuid, uuid),
  public.challenge_invite_ok(uuid, text) from anon;
grant execute on function public.challenge_invite_ok(uuid, text) to authenticated;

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
revoke all on function public.challenge_mate(uuid) from anon;
do $$ begin
  if to_regclass('public.crew_photos') is not null then
    execute 'drop policy if exists photos_select_challenge on public.crew_photos';
    execute 'create policy photos_select_challenge on public.crew_photos for select to authenticated using (public.challenge_mate(user_id))';
  end if;
end $$;

create index if not exists challenge_members_user_idx on public.challenge_members(user_id);
create index if not exists challenge_daily_day_idx on public.challenge_daily(challenge_id, day);
