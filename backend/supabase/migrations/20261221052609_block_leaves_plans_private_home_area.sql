-- Found by a second attack pass on 2026-12-20:
-- 1. Blocking someone left them inside a plan you own (place, time and attached trips still visible).
-- 2. Sending a friend request, or only opening an invite link, was enough to read a person's home area.

create or replace function private.on_block() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.friendships f
    where (f.requester = new.blocker and f.addressee = new.blocked) or (f.requester = new.blocked and f.addressee = new.blocker);
  -- Whoever is a guest in the other's plan leaves it. Two guests of a third person's plan both stay,
  -- and only stop seeing each other's messages and position.
  delete from public.plan_members m using public.plans p
    where p.id = m.plan_id
      and ((p.owner = new.blocker and m.user_id = new.blocked) or (p.owner = new.blocked and m.user_id = new.blocker));
  return new;
end $$;

-- A pending request lets the person who received it see who is asking, not the other way round.
create or replace function private.knows(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select not private.blocked(a, b) and (
    exists (select 1 from public.friendships f
            where (f.status = 'accepted' and ((f.requester = a and f.addressee = b) or (f.requester = b and f.addressee = a)))
               or (f.status = 'pending' and f.requester = a and f.addressee = b))
    or private.shares_plan(a, b));
$$;

-- Home area moves out of the profile: only you and accepted friends read it.
create table public.profile_private (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  home_area text check (home_area is null or char_length(home_area) <= 80),
  updated_at timestamptz not null default now()
);
alter table public.profile_private enable row level security;
revoke update on public.profile_private from authenticated;
grant update (home_area, updated_at) on public.profile_private to authenticated;
create policy profile_private_read on public.profile_private for select to authenticated
  using (user_id = (select auth.uid()) or private.is_friend(user_id, (select auth.uid())));
create policy profile_private_add on public.profile_private for insert to authenticated
  with check (user_id = (select auth.uid()));
create policy profile_private_update on public.profile_private for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy profile_private_remove on public.profile_private for delete to authenticated
  using (user_id = (select auth.uid()));
alter table public.profiles drop column home_area;
