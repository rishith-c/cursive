-- Profiles and account security (2026-12-24).
-- 1. Whether a username search finds you. A photo's path is always in its owner's folder.
alter table public.profiles add column findable boolean not null default true;
grant select (findable), update (findable) on public.profiles to authenticated;
alter table public.profiles add constraint profiles_avatar_own check (avatar_path is null or avatar_path ~ ('^' || id::text || '/[A-Za-z0-9-]+\.jpg$'));

create or replace function public.find_profile(h text) returns table(id uuid, handle text, name text, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.handle::text, p.name, p.avatar_path from public.profiles p
  where (select auth.uid()) is not null and p.handle operator(extensions.=) h::extensions.citext
    and (p.findable or p.id = (select auth.uid()) or private.knows(p.id, (select auth.uid())))
    and not private.blocked(p.id, (select auth.uid())) limit 1;
$$;

-- 2. Where you are signed in, and ending one of them.
create function public.my_sessions() returns table(id uuid, device text, started timestamptz, seen timestamptz, this boolean)
language sql stable security definer set search_path = '' as $$
  select s.id, left(coalesce(s.user_agent, ''), 120), s.created_at, coalesce(s.refreshed_at at time zone 'utc', s.updated_at, s.created_at),
         s.id::text = coalesce((select auth.jwt()) ->> 'session_id', '')
  from auth.sessions s where s.user_id = (select auth.uid()) and (s.not_after is null or s.not_after > now())
  order by 4 desc limit 50;
$$;
create function public.end_session(sid uuid) returns boolean
language plpgsql security definer set search_path = '' as $$
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  delete from auth.sessions s where s.id = sid and s.user_id = auth.uid();
  return found;
end $$;

-- 3. The people you blocked, by name, on any phone: their profiles are hidden from you otherwise.
create function public.my_blocks() returns table(id uuid, handle text, name text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.handle::text, p.name from public.blocks b join public.profiles p on p.id = b.blocked
  where b.blocker = (select auth.uid()) order by p.name;
$$;

-- 4. Everything the server has about you.
create function public.my_data() returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else jsonb_build_object(
    'account', (select jsonb_build_object('email', u.email, 'created', u.created_at, 'last_sign_in', u.last_sign_in_at, 'signs_in_with', u.raw_app_meta_data -> 'providers') from auth.users u where u.id = auth.uid()),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = auth.uid()),
    'home_area', (select x.home_area from public.profile_private x where x.user_id = auth.uid()),
    'friends', (select coalesce(jsonb_agg(jsonb_build_object('username', p.handle, 'name', p.name, 'status', f.status, 'since', f.created_at)), '[]') from public.friendships f
                join public.profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end where auth.uid() in (f.requester, f.addressee)),
    'blocked', (select coalesce(jsonb_agg(to_jsonb(b)), '[]') from public.my_blocks() b),
    'plans_you_host', (select coalesce(jsonb_agg(to_jsonb(pl) - 'invite_code'), '[]') from public.plans pl where pl.owner = auth.uid()),
    'plans_you_are_in', (select coalesce(jsonb_agg(jsonb_build_object('plan', m.plan_id, 'place', pl.place_name, 'starts', pl.starts_at, 'answer', m.rsvp)), '[]') from public.plan_members m join public.plans pl on pl.id = m.plan_id where m.user_id = auth.uid()),
    'messages_you_sent', (select coalesce(jsonb_agg(jsonb_build_object('plan', m.plan_id, 'text', m.body, 'sent', m.created_at) order by m.created_at), '[]') from public.messages m where m.sender = auth.uid()),
    'reports_you_sent', (select coalesce(jsonb_agg(jsonb_build_object('reason', r.reason, 'sent', r.created_at)), '[]') from public.reports r where r.reporter = auth.uid()),
    'signed_in_on', (select coalesce(jsonb_agg(jsonb_build_object('device', s.device, 'since', s.started, 'last_used', s.seen)), '[]') from public.my_sessions() s)
  ) end;
$$;

revoke all on function public.my_sessions(), public.end_session(uuid), public.my_blocks(), public.my_data() from public, anon;
grant execute on function public.my_sessions(), public.end_session(uuid), public.my_blocks(), public.my_data() to authenticated;
