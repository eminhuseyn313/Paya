-- Dec 25 (QA): Gym Duo "My photo" — partner's picture never showed.
-- Safe to run more than once. Run in Supabase → SQL Editor → New query → paste all → Run.
-- It does NOT delete anyone's data.
--
-- What it does:
--   1. Makes sure the crew_photos table and its 4 privacy rules exist (they were added on Dec 24;
--      if the Dec 24 setup was never run, every photo upload failed silently).
--   2. Raises the size limit from 110,000 to 400,000 characters. The old app build sent a picture that
--      was 3x too big (about 200-350k characters), so the database refused it. The new build sends a
--      small picture (under 100,000), but this lets the current build on your phones work too.
--   3. Shows one line per person: has a photo or not, how big, when it was sent (no picture data is shown).

create table if not exists public.crew_photos (
  user_id     uuid primary key references auth.users(id) on delete cascade default auth.uid(),
  photo_jpeg  text,
  updated_at  timestamptz not null default now()
);

alter table public.crew_photos drop constraint if exists crew_photos_photo_jpeg_check;
alter table public.crew_photos add constraint crew_photos_photo_jpeg_check
  check (photo_jpeg is null or char_length(photo_jpeg) <= 400000);

alter table public.crew_photos enable row level security;
revoke all on public.crew_photos from anon;
grant select, insert, update, delete on public.crew_photos to authenticated;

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

-- Check (read only): one row per person who ever switched "My photo" on.
select p.user_id,
       u.email,
       p.photo_jpeg is not null       as has_photo,
       char_length(p.photo_jpeg)      as size_chars,
       p.updated_at
from public.crew_photos p
left join auth.users u on u.id = p.user_id
order by p.updated_at desc;
