-- ============================================================================
-- GYM DUO / CREW (backlog wave 1, item 3 · Emin liked 3A photo duel and 3B crew board, Dec 23)
-- *** NOT RUN YET. Run it only after Emin says yes. ***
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

revoke all on function public.crew_is_member(uuid), public.crew_active_count(uuid),
  public.crew_shares_with(uuid), public.crew_invite_ok(uuid, text) from anon;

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
create policy crews_select on public.crews for select to authenticated
  using (created_by = auth.uid() or public.crew_is_member(id));
create policy crews_insert on public.crews for insert to authenticated
  with check (created_by = auth.uid());
create policy crews_update on public.crews for update to authenticated
  using (public.crew_is_member(id)) with check (public.crew_is_member(id));

-- crew_members: see your crew; join yourself (creator, or with a valid code); edit only your own row
create policy members_select on public.crew_members for select to authenticated
  using (public.crew_is_member(crew_id) or user_id = auth.uid());
create policy members_insert on public.crew_members for insert to authenticated
  with check (
    user_id = auth.uid() and (
      exists (select 1 from public.crews c where c.id = crew_id and c.created_by = auth.uid())
      or public.crew_invite_ok(crew_id, invite_code)
    )
  );
create policy members_update on public.crew_members for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- crew_invites: members create and read codes for their crew
create policy invites_select on public.crew_invites for select to authenticated
  using (public.crew_is_member(crew_id));
create policy invites_insert on public.crew_invites for insert to authenticated
  with check (created_by = auth.uid() and public.crew_is_member(crew_id));

-- crew_daily: write your own; read your own and crew-mates' (not blocked)
create policy daily_select on public.crew_daily for select to authenticated
  using (public.crew_shares_with(user_id));
create policy daily_insert on public.crew_daily for insert to authenticated
  with check (user_id = auth.uid());
create policy daily_update on public.crew_daily for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());

-- crew_claps: give claps in your crew; read claps in your crew
create policy claps_select on public.crew_claps for select to authenticated
  using (public.crew_is_member(crew_id));
create policy claps_insert on public.crew_claps for insert to authenticated
  with check (from_user = auth.uid() and public.crew_is_member(crew_id) and public.crew_shares_with(to_user));

-- crew_blocks / crew_reports: only your own
create policy blocks_select on public.crew_blocks for select to authenticated using (blocker = auth.uid());
create policy blocks_insert on public.crew_blocks for insert to authenticated with check (blocker = auth.uid());
create policy reports_insert on public.crew_reports for insert to authenticated with check (reporter = auth.uid());

create index if not exists crew_members_user_idx on public.crew_members(user_id);
create index if not exists crew_daily_day_idx on public.crew_daily(day);
