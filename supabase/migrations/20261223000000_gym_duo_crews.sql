-- ============================================================================
-- GYM DUO / CREW (backlog wave 1, item 3 · Emin liked 3A photo duel and 3B crew board, Dec 23)
-- *** NOT RUN YET. Run it only after Emin says yes. ***
-- Safe to run twice (tables, functions, policies and triggers are replaced, data is kept).
-- ============================================================================
-- What it adds
--   crews          one duel (2 people) or crew (up to 6), with an optional stake and dates
--   crew_members   who is in which crew, and what each person shares
--   crew_invites   short codes, valid 7 days
--   crew_daily     one row per person per day: trained?, volume, sets, records, last session
--   crew_claps     "well done" taps, one per person per friend per day
--   crew_blocks    blocking (Apple guideline 1.2 for user-to-user features)
--   crew_reports   reports for review
--
-- Privacy
--   - Nobody sees anything until they accept an invite.
--   - crew_daily rows are readable only by people who share an active crew with
--     the owner and have not been blocked by / have not blocked them.
--   - The app writes NULL for volume / sets / records when the owner turned that
--     sharing off, so a hidden number never leaves the phone.
--   - Per-set weights are never uploaded.
--   - Everything is deleted with the account (on delete cascade from auth.users).
-- ============================================================================

create table if not exists public.crews (
  id          uuid primary key default gen_random_uuid(),
  created_by  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  stake       text check (stake is null or char_length(stake) <= 60),
  starts_on   date not null default current_date,
  ends_on     date not null default (current_date + 30),
  created_at  timestamptz not null default now()
);

create table if not exists public.crew_members (
  crew_id       uuid not null references public.crews(id) on delete cascade,
  user_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  display_name  text not null check (char_length(display_name) between 1 and 30),
  invite_code   text,
  share_volume  boolean not null default true,
  share_sets    boolean not null default true,
  joined_at     timestamptz not null default now(),
  left_at       timestamptz,
  primary key (crew_id, user_id)
);

create table if not exists public.crew_invites (
  code        text primary key check (code ~ '^[A-Z0-9]{6}$'),
  crew_id     uuid not null references public.crews(id) on delete cascade,
  created_by  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  expires_at  timestamptz not null default (now() + interval '7 days')
);

create table if not exists public.crew_daily (
  user_id       uuid not null default auth.uid() references auth.users(id) on delete cascade,
  day           date not null,
  trained       boolean not null default false,
  volume_kg     numeric,
  sets          integer,
  prs           integer,
  session_name  text check (session_name is null or char_length(session_name) <= 40),
  session_at    timestamptz,
  updated_at    timestamptz not null default now(),
  primary key (user_id, day)
);

create table if not exists public.crew_claps (
  crew_id    uuid not null references public.crews(id) on delete cascade,
  from_user  uuid not null default auth.uid() references auth.users(id) on delete cascade,
  to_user    uuid not null references auth.users(id) on delete cascade,
  day        date not null default current_date,
  primary key (crew_id, from_user, to_user, day)
);

create table if not exists public.crew_blocks (
  blocker    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  blocked    uuid not null references auth.users(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked)
);

create table if not exists public.crew_reports (
  id          uuid primary key default gen_random_uuid(),
  reporter    uuid not null default auth.uid() references auth.users(id) on delete cascade,
  reported    uuid not null references auth.users(id) on delete cascade,
  crew_id     uuid references public.crews(id) on delete set null,
  reason      text check (reason is null or char_length(reason) <= 200),
  created_at  timestamptz not null default now()
);

-- Helpers (security definer, so policies on crew_members do not recurse) -----

create or replace function public.crew_is_member(c uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from crew_members m
                 where m.crew_id = c and m.user_id = auth.uid() and m.left_at is null);
$$;

create or replace function public.crew_active_count(c uuid) returns integer
language sql stable security definer set search_path = public as $$
  select count(*)::int from crew_members m where m.crew_id = c and m.left_at is null;
$$;

create or replace function public.crew_shares_with(other uuid) returns boolean
language sql stable security definer set search_path = public as $$
  select other = auth.uid() or (
    exists (select 1 from crew_members a join crew_members b on a.crew_id = b.crew_id
            where a.user_id = auth.uid() and b.user_id = other
              and a.left_at is null and b.left_at is null)
    and not exists (select 1 from crew_blocks k
                    where (k.blocker = auth.uid() and k.blocked = other)
                       or (k.blocker = other and k.blocked = auth.uid()))
  );
$$;

create or replace function public.crew_invite_ok(c uuid, k text) returns boolean
language sql stable security definer set search_path = public as $$
  select exists (select 1 from crew_invites i
                 where i.crew_id = c and i.code = k and i.expires_at > now())
     and public.crew_active_count(c) < 6;
$$;

-- Functions are executable by PUBLIC by default (and anon inherits that), so revoking
-- from anon alone did nothing: take it from everyone, give it back to signed-in users.
revoke all on function public.crew_is_member(uuid), public.crew_active_count(uuid),
  public.crew_shares_with(uuid), public.crew_invite_ok(uuid, text) from public, anon;
grant execute on function public.crew_is_member(uuid), public.crew_active_count(uuid),
  public.crew_shares_with(uuid), public.crew_invite_ok(uuid, text) to authenticated;

-- Guards on edits (policies cannot compare old and new values) ---------------
-- crew_members: nobody moves their row into another crew, and a person who left
-- needs a valid invite (or to be the creator) to come back.
create or replace function public.crew_members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- service role / SQL editor
  if new.crew_id <> old.crew_id or new.user_id <> old.user_id or new.joined_at <> old.joined_at then
    raise exception 'crew_members: crew, person and join time cannot change';
  end if;
  if old.left_at is not null and new.left_at is null
     and not exists (select 1 from crews c where c.id = new.crew_id and c.created_by = auth.uid())
     and not public.crew_invite_ok(new.crew_id, new.invite_code) then
    raise exception 'crew_members: a valid invite is needed to join again';
  end if;
  return new;
end $$;
drop trigger if exists crew_members_guard on public.crew_members;
create trigger crew_members_guard before update on public.crew_members
  for each row execute function public.crew_members_guard();

-- crews: members may change the stake (and the app re-sends the dates), never the id or creator.
create or replace function public.crews_guard() returns trigger
language plpgsql set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;
  if new.id <> old.id or new.created_by <> old.created_by or new.created_at <> old.created_at then
    raise exception 'crews: id and creator cannot change';
  end if;
  return new;
end $$;
drop trigger if exists crews_guard on public.crews;
create trigger crews_guard before update on public.crews
  for each row execute function public.crews_guard();

-- (Trigger functions cannot be called directly, so they need no grants.)

-- Row level security --------------------------------------------------------

alter table public.crews        enable row level security;
alter table public.crew_members enable row level security;
alter table public.crew_invites enable row level security;
alter table public.crew_daily   enable row level security;
alter table public.crew_claps   enable row level security;
alter table public.crew_blocks  enable row level security;
alter table public.crew_reports enable row level security;

revoke all on public.crews, public.crew_members, public.crew_invites, public.crew_daily,
  public.crew_claps, public.crew_blocks, public.crew_reports from anon;

-- crews: members (and the creator, so the first member row can be added) read; creator creates; members edit stake
drop policy if exists crews_select on public.crews;
create policy crews_select on public.crews for select to authenticated
  using (created_by = auth.uid() or public.crew_is_member(id));
drop policy if exists crews_insert on public.crews;
create policy crews_insert on public.crews for insert to authenticated
  with check (created_by = auth.uid());
drop policy if exists crews_update on public.crews;
create policy crews_update on public.crews for update to authenticated
  using (public.crew_is_member(id)) with check (public.crew_is_member(id));

-- crew_members: see your crew; join yourself (creator, or with a valid code); edit only your own row
drop policy if exists members_select on public.crew_members;
create policy members_select on public.crew_members for select to authenticated
  using (public.crew_is_member(crew_id) or user_id = auth.uid());
drop policy if exists members_insert on public.crew_members;
create policy members_insert on public.crew_members for insert to authenticated
  with check (
    user_id = auth.uid() and (
      exists (select 1 from public.crews c where c.id = crew_id and c.created_by = auth.uid())
      or public.crew_invite_ok(crew_id, invite_code)
    )
  );
drop policy if exists members_update on public.crew_members;
create policy members_update on public.crew_members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- crew_invites: members create and read codes for their crew
drop policy if exists invites_select on public.crew_invites;
create policy invites_select on public.crew_invites for select to authenticated
  using (public.crew_is_member(crew_id));
drop policy if exists invites_insert on public.crew_invites;
create policy invites_insert on public.crew_invites for insert to authenticated
  with check (created_by = auth.uid() and public.crew_is_member(crew_id));

-- crew_daily: write your own; read your own and crew-mates' (not blocked)
drop policy if exists daily_select on public.crew_daily;
create policy daily_select on public.crew_daily for select to authenticated
  using (public.crew_shares_with(user_id));
drop policy if exists daily_insert on public.crew_daily;
create policy daily_insert on public.crew_daily for insert to authenticated
  with check (user_id = auth.uid());
drop policy if exists daily_update on public.crew_daily;
create policy daily_update on public.crew_daily for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- crew_claps: give claps in your crew; read claps in your crew
drop policy if exists claps_select on public.crew_claps;
create policy claps_select on public.crew_claps for select to authenticated
  using (public.crew_is_member(crew_id));
drop policy if exists claps_insert on public.crew_claps;
create policy claps_insert on public.crew_claps for insert to authenticated
  with check (from_user = auth.uid() and public.crew_is_member(crew_id) and public.crew_shares_with(to_user));
-- The app saves with upsert; a second tap on the same day takes the update path.
drop policy if exists claps_update on public.crew_claps;
create policy claps_update on public.crew_claps for update to authenticated
  using (from_user = auth.uid())
  with check (from_user = auth.uid() and public.crew_is_member(crew_id) and public.crew_shares_with(to_user));

-- crew_blocks / crew_reports: only your own
drop policy if exists blocks_select on public.crew_blocks;
create policy blocks_select on public.crew_blocks for select to authenticated using (blocker = auth.uid());
drop policy if exists blocks_insert on public.crew_blocks;
create policy blocks_insert on public.crew_blocks for insert to authenticated with check (blocker = auth.uid());
drop policy if exists reports_insert on public.crew_reports;
create policy reports_insert on public.crew_reports for insert to authenticated with check (reporter = auth.uid());
-- Upsert (ON CONFLICT DO UPDATE) also checks select / update policies, so each table the app
-- upserts needs them for the person's own rows.
drop policy if exists blocks_update on public.crew_blocks;
create policy blocks_update on public.crew_blocks for update to authenticated
  using (blocker = auth.uid()) with check (blocker = auth.uid());
drop policy if exists reports_select on public.crew_reports;
create policy reports_select on public.crew_reports for select to authenticated using (reporter = auth.uid());

create index if not exists crew_members_user_idx on public.crew_members(user_id);
create index if not exists crew_daily_day_idx on public.crew_daily(day);
