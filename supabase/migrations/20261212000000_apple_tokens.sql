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
