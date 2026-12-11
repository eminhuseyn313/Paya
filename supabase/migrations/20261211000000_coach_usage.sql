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
