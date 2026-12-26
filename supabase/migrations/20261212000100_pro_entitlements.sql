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
