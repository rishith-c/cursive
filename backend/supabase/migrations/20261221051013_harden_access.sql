-- Fixes found by the two-user attack test of 2026-12-20 (docs/how-it-works.md, Security).

-- 1. Signed-out callers get nothing; signed-in callers cannot truncate.
revoke all on all tables in schema public from anon;
revoke truncate, references, trigger on all tables in schema public from authenticated;
alter default privileges for role postgres in schema public revoke all on tables from anon;
alter default privileges for role postgres in schema public revoke truncate, references, trigger on tables from authenticated;
alter extension citext set schema extensions;

-- 2. Updates may touch only the columns a person is meant to change.
revoke update on public.friendships, public.plan_members, public.plan_locations, public.plan_cars, public.plan_items,
  public.plans, public.profiles, public.trips, public.crews from authenticated;
grant update (status) on public.friendships to authenticated;
grant update (rsvp, updated_at) on public.plan_members to authenticated;
grant update (lat, lon, updated_at) on public.plan_locations to authenticated;
grant update (seats, leaves_from, leaves_at) on public.plan_cars to authenticated;
grant update (claimed_by) on public.plan_items to authenticated;
grant update (place_ref, place_name, place_lat, place_lon, starts_at, details) on public.plans to authenticated;
grant update (handle, name, avatar_path, home_area) on public.profiles to authenticated;
grant update (visibility, hide_place, photo_paths) on public.trips to authenticated;
grant update (name) on public.crews to authenticated;

drop policy friendships_accept on public.friendships;
create policy friendships_accept on public.friendships for update to authenticated
  using (addressee = (select auth.uid()) and status = 'pending')
  with check (addressee = (select auth.uid()) and status = 'accepted');

-- 3. Three levels in a plan: invited (sees the plan and who is in), active (in or maybe: chat, cars, list),
--    going (in: live location). Someone who said no sees nothing.
create or replace function private.is_plan_member(p uuid, u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.plan_members m where m.plan_id = p and m.user_id = u and m.rsvp <> 'out')
      or exists (select 1 from public.plans pl where pl.id = p and pl.owner = u);
$$;
create function private.is_active_member(p uuid, u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.plan_members m where m.plan_id = p and m.user_id = u and m.rsvp in ('in', 'maybe'))
      or exists (select 1 from public.plans pl where pl.id = p and pl.owner = u);
$$;
create function private.is_going(p uuid, u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.plan_members m where m.plan_id = p and m.user_id = u and m.rsvp = 'in')
      or exists (select 1 from public.plans pl where pl.id = p and pl.owner = u);
$$;
create function private.knows(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.friendships f
                 where (f.requester = a and f.addressee = b) or (f.requester = b and f.addressee = a))
      or exists (select 1 from public.plan_members m1 join public.plan_members m2 on m1.plan_id = m2.plan_id
                 where m1.user_id = a and m2.user_id = b and m1.rsvp <> 'out' and m2.rsvp <> 'out');
$$;
revoke all on function private.is_active_member(uuid, uuid), private.is_going(uuid, uuid), private.knows(uuid, uuid) from public, anon;
grant execute on function private.is_active_member(uuid, uuid), private.is_going(uuid, uuid), private.knows(uuid, uuid) to authenticated;

drop policy members_read on public.plan_members;
create policy members_read on public.plan_members for select to authenticated
  using (user_id = (select auth.uid()) or private.is_plan_member(plan_id, (select auth.uid())));

drop policy messages_send on public.messages;
create policy messages_send on public.messages for insert to authenticated
  with check (sender = (select auth.uid()) and private.is_active_member(plan_id, (select auth.uid())));
drop policy messages_read on public.messages;
create policy messages_read on public.messages for select to authenticated
  using (private.is_active_member(plan_id, (select auth.uid())));

drop policy locations_share on public.plan_locations;
create policy locations_share on public.plan_locations for insert to authenticated
  with check (user_id = (select auth.uid()) and private.is_going(plan_id, (select auth.uid())));
drop policy locations_move on public.plan_locations;
create policy locations_move on public.plan_locations for update to authenticated
  using (user_id = (select auth.uid()) and private.is_going(plan_id, (select auth.uid())))
  with check (user_id = (select auth.uid()));
drop policy locations_read on public.plan_locations;
create policy locations_read on public.plan_locations for select to authenticated
  using (user_id = (select auth.uid())
         or (private.is_going(plan_id, (select auth.uid())) and updated_at > now() - interval '30 minutes'));

drop policy cars_add on public.plan_cars;
create policy cars_add on public.plan_cars for insert to authenticated
  with check (driver = (select auth.uid()) and private.is_active_member(plan_id, (select auth.uid())));
drop policy cars_read on public.plan_cars;
create policy cars_read on public.plan_cars for select to authenticated
  using (private.is_active_member(plan_id, (select auth.uid())));

drop policy seats_take on public.plan_seats;
create policy seats_take on public.plan_seats for insert to authenticated
  with check (user_id = (select auth.uid()) and private.is_active_member(plan_id, (select auth.uid()))
              and exists (select 1 from public.plan_cars c where c.id = plan_seats.car_id and c.plan_id = plan_seats.plan_id));
drop policy seats_read on public.plan_seats;
create policy seats_read on public.plan_seats for select to authenticated
  using (private.is_active_member(plan_id, (select auth.uid())));

drop policy items_add on public.plan_items;
create policy items_add on public.plan_items for insert to authenticated
  with check (private.is_active_member(plan_id, (select auth.uid()))
              and (claimed_by is null or claimed_by = (select auth.uid())));
drop policy items_read on public.plan_items;
create policy items_read on public.plan_items for select to authenticated
  using (private.is_active_member(plan_id, (select auth.uid())));
drop policy items_claim on public.plan_items;
create policy items_claim on public.plan_items for update to authenticated
  using (private.is_active_member(plan_id, (select auth.uid()))
         and (claimed_by is null or claimed_by = (select auth.uid())))
  with check (claimed_by is null or claimed_by = (select auth.uid()));

drop policy options_add on public.plan_options;
create policy options_add on public.plan_options for insert to authenticated
  with check (created_by = (select auth.uid()) and private.is_active_member(plan_id, (select auth.uid())));
drop policy votes_add on public.plan_votes;
create policy votes_add on public.plan_votes for insert to authenticated
  with check (user_id = (select auth.uid()) and exists (
    select 1 from public.plan_options o
    where o.id = plan_votes.option_id and private.is_active_member(o.plan_id, (select auth.uid()))));

drop policy trips_read_plan on public.trips;
create policy trips_read_plan on public.trips for select to authenticated
  using (plan_id is not null and visibility = 'friends' and private.is_active_member(plan_id, (select auth.uid())));
drop policy trips_insert on public.trips;
create policy trips_insert on public.trips for insert to authenticated
  with check (user_id = (select auth.uid())
              and (plan_id is null or private.is_active_member(plan_id, (select auth.uid()))));

-- 4. A patch needs a trip of your own to the same place.
drop policy patches_insert on public.patches;
create policy patches_insert on public.patches for insert to authenticated
  with check (user_id = (select auth.uid()) and exists (
    select 1 from public.trips t
    where t.id = patches.trip_id and t.user_id = (select auth.uid()) and t.place_ref = patches.place_ref));

-- 5. Profiles: yourself, people you have a request or friendship with, people in a plan with you.
--    Anyone else is found only by typing their exact handle.
drop policy profiles_read on public.profiles;
create policy profiles_read on public.profiles for select to authenticated
  using (id = (select auth.uid()) or private.knows(id, (select auth.uid())));
create function public.find_profile(h text)
returns table (id uuid, handle text, name text, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.handle::text, p.name, p.avatar_path from public.profiles p
  where (select auth.uid()) is not null and p.handle = h::extensions.citext limit 1;
$$;
revoke all on function public.find_profile(text) from public, anon;
grant execute on function public.find_profile(text) to authenticated;

-- 6. Invite links: URL-safe code, limited tries, closed a day after the outing, owner can replace the code.
alter table public.plans alter column invite_code
  set default translate(encode(extensions.gen_random_bytes(9), 'base64'), '+/', '-_');
create table private.join_attempts (user_id uuid not null, at timestamptz not null default now());
create index join_attempts_user_at on private.join_attempts (user_id, at);

create or replace function public.join_plan(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare pid uuid; uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  if (select count(*) from private.join_attempts j where j.user_id = uid and j.at > now() - interval '1 hour') >= 20 then
    raise exception 'too many tries, wait an hour';
  end if;
  insert into private.join_attempts (user_id) values (uid);
  select p.id into pid from public.plans p where p.invite_code = code and p.starts_at > now() - interval '1 day';
  -- A wrong code returns null instead of raising, so the try above is kept and counted.
  if pid is null then return null; end if;
  if (select count(*) from public.plan_members m where m.plan_id = pid) >= 40 then raise exception 'plan is full'; end if;
  insert into public.plan_members (plan_id, user_id, rsvp) values (pid, uid, 'invited')
    on conflict (plan_id, user_id) do update set rsvp = 'invited', updated_at = now()
    where public.plan_members.rsvp = 'out';
  return pid;
end $$;
revoke all on function public.join_plan(text) from public, anon;
grant execute on function public.join_plan(text) to authenticated;

create function public.rotate_invite(plan uuid) returns text
language plpgsql security definer set search_path = '' as $$
declare c text;
begin
  update public.plans set invite_code = translate(encode(extensions.gen_random_bytes(9), 'base64'), '+/', '-_')
    where id = plan and owner = auth.uid() returning invite_code into c;
  if c is null then raise exception 'not your plan'; end if;
  return c;
end $$;
revoke all on function public.rotate_invite(uuid) from public, anon;
grant execute on function public.rotate_invite(uuid) to authenticated;

-- 7. Live location goes when you stop going or leave.
create function private.drop_location() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if tg_op = 'DELETE' then
    delete from public.plan_locations l where l.plan_id = old.plan_id and l.user_id = old.user_id;
    return old;
  end if;
  if new.rsvp <> 'in' then
    delete from public.plan_locations l where l.plan_id = new.plan_id and l.user_id = new.user_id;
  end if;
  return new;
end $$;
create trigger plan_members_drop_location after update of rsvp or delete on public.plan_members
  for each row execute function private.drop_location();

-- 8. Limits on what one account can send at other people.
create index if not exists messages_sender_at on public.messages (sender, created_at);
create function private.limit_messages() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.messages m where m.sender = new.sender and m.created_at > now() - interval '1 minute') >= 30 then
    raise exception 'slow down';
  end if;
  return new;
end $$;
create trigger messages_limit before insert on public.messages for each row execute function private.limit_messages();

create function private.limit_requests() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.friendships f where f.requester = new.requester and f.created_at > now() - interval '1 day') >= 30 then
    raise exception 'too many requests today';
  end if;
  return new;
end $$;
create trigger friendships_limit before insert on public.friendships for each row execute function private.limit_requests();
