-- Paya: safe database setup (4 small, repeatable changes). The risky database-protection file is NOT in here.
-- Safe to run twice.

-- ===== 20261114000000_delete_user_data.sql =====
-- Deletes every row owned by a user across all public tables that have a
-- user_id column. Called only by the delete-account Edge Function (service role).
create or replace function public.delete_user_data(uid uuid)
returns void language plpgsql security definer set search_path = public as $$
declare r record;
begin
  for r in
    select c.table_name from information_schema.columns c
    join information_schema.tables t on t.table_schema = c.table_schema and t.table_name = c.table_name
    where c.table_schema = 'public' and c.column_name = 'user_id' and t.table_type = 'BASE TABLE'
  loop
    execute format('delete from public.%I where user_id = $1', r.table_name) using uid;
  end loop;
end $$;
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
