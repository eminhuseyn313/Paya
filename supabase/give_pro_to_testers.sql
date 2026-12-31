-- Paya: give Pro to the testers you name. Safe to run more than once.
-- QA Dec 31: this used to give Pro to EVERY account. Now it gives Pro only to the emails you type below.
--
-- HOW TO USE
--   1. Type each tester's email between the brackets, in single quotes, with commas:
--        tester_emails text[] := array['first@example.com', 'second@example.com'];
--   2. Paste the whole file in Supabase -> SQL Editor -> New query -> Run.
--   Empty list (as it comes) = nobody gets Pro. The last query only shows who has which role.
--   It never lowers an admin, and it never takes Pro away from anyone.

create table if not exists public.user_roles (
  user_id uuid primary key references auth.users(id) on delete cascade,
  role text not null default 'free' check (role in ('free','pro','admin')),
  created_at timestamptz not null default now()
);
alter table public.user_roles enable row level security;
revoke all on public.user_roles from anon;
revoke insert, update, delete on public.user_roles from authenticated;
drop policy if exists own_role_select on public.user_roles;
create policy own_role_select on public.user_roles for select to authenticated
  using ((select auth.uid()) = user_id);

do $$
declare
  -- QA Dec 31: TYPE THE TESTER EMAILS HERE (empty = nothing happens)
  tester_emails text[] := array[]::text[];
begin
  if cardinality(tester_emails) = 0 then
    raise notice 'No tester emails typed in: nobody was given Pro.';
    return;
  end if;
  insert into public.user_roles (user_id, role)
  select u.id, 'pro' from auth.users u
  where lower(u.email) in (select lower(trim(e)) from unnest(tester_emails) as e)
  on conflict (user_id) do update
    set role = case when public.user_roles.role = 'admin' then 'admin' else 'pro' end;
  raise notice 'Pro given to the listed testers who have an account (people not signed up yet are skipped).';
end $$;

-- The owner: admin (only this one account; nothing else changes).
-- QA Dec 31: insert-or-update, because the owner may have no row now that everyone no longer gets one.
insert into public.user_roles (user_id, role)
select id, 'admin' from auth.users where lower(email) = 'eminhuseyn313@gmail.com'
on conflict (user_id) do update set role = 'admin';

select u.email, r.role from public.user_roles r join auth.users u on u.id = r.user_id order by r.role;
