-- Paya: Pro for the people already testing (Emin, his wife, anyone signed up so far).
-- New sign-ups after this see the paywall. Safe to run more than once.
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

-- Everyone signed up so far: pro (never lowers an admin)
insert into public.user_roles (user_id, role)
select id, 'pro' from auth.users
on conflict (user_id) do update set role = case when public.user_roles.role = 'admin' then 'admin' else 'pro' end;

-- The owner: admin
update public.user_roles set role = 'admin'
where user_id in (select id from auth.users where lower(email) = 'eminhuseyn313@gmail.com');

select u.email, r.role from public.user_roles r join auth.users u on u.id = r.user_id order by r.role;
