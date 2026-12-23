-- Backlog wave 4 (Dec 23, Emin picked A for all 4): friend status + weekly duel.
-- *** NOT RUN YET. It is also appended to gym-duo-tables.sql, so one run covers both. ***
-- One small row per person: today's split (push / pull / legs / full / cardio / rest),
-- since when they are training right now (null when not), and their weekly goal in days.
-- No weights, no sets. Crew-mates (not blocked) can read it; you write only your own row.
-- Safe to run more than once.

create table if not exists public.crew_status (
  user_id        uuid primary key references auth.users(id) on delete cascade,
  today_day      date,
  today_focus    text check (today_focus in ('push','pull','legs','full','cardio','rest')),
  training_since timestamptz,
  week_goal      int check (week_goal between 1 and 7),
  updated_at     timestamptz not null default now()
);

alter table public.crew_status enable row level security;
revoke all on public.crew_status from anon;

drop policy if exists status_select on public.crew_status;
drop policy if exists status_insert on public.crew_status;
drop policy if exists status_update on public.crew_status;
create policy status_select on public.crew_status for select to authenticated
  using (public.crew_shares_with(user_id));
create policy status_insert on public.crew_status for insert to authenticated
  with check (user_id = auth.uid());
create policy status_update on public.crew_status for update to authenticated
  using (user_id = auth.uid()) with check (user_id = auth.uid());
