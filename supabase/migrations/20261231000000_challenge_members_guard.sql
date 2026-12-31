-- QA Dec 31: group challenges, two safety fixes. Safe to run more than once. Deletes no data.
-- Run it AFTER safe_setup.sql (it needs the challenge tables and helpers from there).
--
-- 1. challenge_members had no guard on edits. A person could edit their own row to:
--      - move it into another challenge (change challenge_id),
--      - come back after leaving (left_at back to empty) without a valid invite code,
--      - come back when the challenge is already full (20 people).
--    The guard below is the same idea as crew_members_guard (Gym Duo crews).
-- 2. The challenge helper functions were taken away only from "anon". Postgres lets PUBLIC
--    (everyone) run new functions by default, so that did nothing. Now: only signed-in users.

-- QA Dec 31: guard on challenge_members edits ---------------------------------------------
create or replace function public.challenge_members_guard() returns trigger
language plpgsql security definer set search_path = public as $$
begin
  if auth.uid() is null then return new; end if;   -- service role / SQL editor
  -- QA Dec 31: the challenge, the person and the join time never change
  if new.challenge_id <> old.challenge_id or new.user_id <> old.user_id or new.joined_at <> old.joined_at then
    raise exception 'challenge_members: challenge, person and join time cannot change';
  end if;
  -- QA Dec 31: coming back after leaving needs the creator or a valid invite, and a free place
  if old.left_at is not null and new.left_at is null then
    if not exists (select 1 from challenges c where c.id = new.challenge_id and c.created_by = auth.uid())
       and not public.challenge_invite_ok(new.challenge_id, new.invite_code) then
      raise exception 'challenge_members: a valid invite is needed to join again';
    end if;
    -- QA Dec 31: the 20-person cap (challenge_invite_ok checks it too; this also covers the creator).
    -- This row still has left_at set, so it is not counted yet.
    if public.challenge_active_count(new.challenge_id) >= 20 then
      raise exception 'challenge_members: this challenge is full';
    end if;
  end if;
  return new;
end $$;

drop trigger if exists challenge_members_guard on public.challenge_members;
create trigger challenge_members_guard before update on public.challenge_members
  for each row execute function public.challenge_members_guard();

-- (Trigger functions cannot be called directly, so they need no grants. Same as crew_members_guard.)

-- QA Dec 31: challenge helpers only for signed-in users -----------------------------------
-- The row rules (policies) on the challenge tables call these, so "authenticated" must keep them.
revoke all on function public.challenge_is_member(uuid), public.challenge_active_count(uuid),
  public.challenge_not_blocked(uuid), public.challenge_shares_with(uuid, uuid),
  public.challenge_invite_ok(uuid, text), public.challenge_mate(uuid) from public, anon;
grant execute on function public.challenge_is_member(uuid), public.challenge_active_count(uuid),
  public.challenge_not_blocked(uuid), public.challenge_shares_with(uuid, uuid),
  public.challenge_invite_ok(uuid, text), public.challenge_mate(uuid) to authenticated;
