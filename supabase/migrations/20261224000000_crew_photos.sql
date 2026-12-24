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
