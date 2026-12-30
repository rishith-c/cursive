-- What a security check of the whole server found (2026-12-29). None of it opens a stranger's account.

-- 1. Someone who was reported could never delete their account: deleting it empties the report's "target_user", and the rule
--    that a report names something then refused the whole deletion. The rule now holds when the report is written.
alter table public.reports drop constraint reports_check;
create or replace function private.on_report() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if new.target_user is null and new.message_id is null and new.plan_id is null then raise exception 'a report names somebody or something'; end if;
  if (select count(*) from public.reports r where r.reporter = new.reporter and r.created_at > now() - interval '1 day') >= 20 then
    raise exception 'too many reports today';
  end if;
  new.body_copy := null;
  if new.message_id is not null then
    select m.body, m.sender, m.plan_id into new.body_copy, new.target_user, new.plan_id from public.messages m
      where m.id = new.message_id and private.is_active_member(m.plan_id, new.reporter);
    if new.body_copy is null then raise exception 'message not found'; end if;
  end if;
  return new;
end $$;

-- 2. Someone blocked came back into the plan with a second account and the old link. Every plan of the host that can still be
--    joined gets a new link, whether they stood in it or not: they can have the link from a message, or have left on purpose.
create or replace function private.on_block() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.friendships f
    where (f.requester = new.blocker and f.addressee = new.blocked) or (f.requester = new.blocked and f.addressee = new.blocker);
  update public.plans p set invite_code = translate(encode(extensions.gen_random_bytes(9), 'base64'), '+/', '-_')
    where p.owner = new.blocker and p.starts_at > now() - interval '1 day';
  -- Whoever is a guest in the other's plan leaves it. Two guests of a third person's plan both stay,
  -- and only stop seeing each other's messages and position.
  delete from public.plan_members m using public.plans p
    where p.id = m.plan_id
      and ((p.owner = new.blocker and m.user_id = new.blocked) or (p.owner = new.blocked and m.user_id = new.blocker));
  return new;
end $$;

-- 3. Blocking an account number gave its name and username, also a stranger's. A block now keeps the name that the blocker
--    could see at that moment, and nothing else.
alter table public.blocks add column handle text, add column name text;
update public.blocks b set handle = p.handle::text, name = p.name from public.profiles p where p.id = b.blocked;
revoke insert on public.blocks from authenticated;
grant insert (blocker, blocked) on public.blocks to authenticated;
create function private.name_block() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  new.handle := null; new.name := null;
  if private.knows(new.blocked, new.blocker) then
    select p.handle::text, p.name into new.handle, new.name from public.profiles p where p.id = new.blocked;
  end if;
  return new;
end $$;
revoke all on function private.name_block() from public, anon, authenticated;
create trigger blocks_name before insert on public.blocks for each row execute function private.name_block();
create or replace function public.my_blocks() returns table(id uuid, handle text, name text)
language sql stable security definer set search_path = '' as $$
  select b.blocked, coalesce(b.handle, ''), coalesce(b.name, 'Someone') from public.blocks b
  where b.blocker = (select auth.uid()) order by 3;
$$;

-- 4. The copy of one's own data named everyone one had asked to be friends, also by a bare account number. Now it names
--    friends and those who asked. It also says since when a second step is on. The rest is as in profile_and_security.
create or replace function public.my_data() returns jsonb
language sql stable security definer set search_path = '' as $$
  select case when auth.uid() is null then null else jsonb_build_object(
    'account', (select jsonb_build_object('email', u.email, 'created', u.created_at, 'last_sign_in', u.last_sign_in_at, 'signs_in_with', u.raw_app_meta_data -> 'providers') from auth.users u where u.id = auth.uid()),
    'profile', (select to_jsonb(p) from public.profiles p where p.id = auth.uid()),
    'home_area', (select x.home_area from public.profile_private x where x.user_id = auth.uid()),
    'friends', (select coalesce(jsonb_agg(jsonb_build_object(
                  'username', case when f.status = 'accepted' or f.addressee = auth.uid() then p.handle::text end,
                  'name', case when f.status = 'accepted' or f.addressee = auth.uid() then p.name end, 'status', f.status, 'since', f.created_at)), '[]') from public.friendships f
                join public.profiles p on p.id = case when f.requester = auth.uid() then f.addressee else f.requester end where auth.uid() in (f.requester, f.addressee)),
    'blocked', (select coalesce(jsonb_agg(to_jsonb(b)), '[]') from public.my_blocks() b),
    'plans_you_host', (select coalesce(jsonb_agg(to_jsonb(pl) - 'invite_code'), '[]') from public.plans pl where pl.owner = auth.uid()),
    'plans_you_are_in', (select coalesce(jsonb_agg(jsonb_build_object('plan', m.plan_id, 'place', pl.place_name, 'starts', pl.starts_at, 'answer', m.rsvp)), '[]') from public.plan_members m join public.plans pl on pl.id = m.plan_id where m.user_id = auth.uid()),
    'messages_you_sent', (select coalesce(jsonb_agg(jsonb_build_object('plan', m.plan_id, 'text', m.body, 'sent', m.created_at) order by m.created_at), '[]') from public.messages m where m.sender = auth.uid()),
    'reports_you_sent', (select coalesce(jsonb_agg(jsonb_build_object('reason', r.reason, 'sent', r.created_at)), '[]') from public.reports r where r.reporter = auth.uid()),
    'second_step_since', (select min(f.created_at) from auth.mfa_factors f where f.user_id = auth.uid() and f.status = 'verified'),
    'signed_in_on', (select coalesce(jsonb_agg(jsonb_build_object('device', s.device, 'since', s.started, 'last_used', s.seen)), '[]') from public.my_sessions() s)
  ) end;
$$;

-- 5. A capital I looks like a small l, and the username's rule did not see capitals (citext compares without them).
update public.profiles set handle = lower(handle::text) where handle::text <> lower(handle::text);
alter table public.profiles drop constraint profiles_handle_check;
alter table public.profiles add constraint profiles_handle_check check (handle::text ~ '^[a-z0-9_.]{3,20}$');

-- 6. One account could fill the database: a plan's details had no size, messages no limit for a day, photos no number.
--    "not valid": what is there already is left alone.
alter table public.plans add constraint plans_size check (octet_length(details::text) <= 262144 and char_length(place_name) <= 200 and char_length(place_ref) <= 200) not valid;
alter table public.plans add constraint plans_on_earth check (place_lat between -85 and 85 and place_lon between -180 and 180) not valid;
create or replace function private.limit_messages() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.messages m where m.sender = new.sender and m.created_at > now() - interval '1 minute') >= 30
     or (select count(*) from public.messages m where m.sender = new.sender and m.created_at > now() - interval '1 day') >= 1000 then
    raise exception 'slow down';
  end if;
  return new;
end $$;
create function private.few_files(u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select count(*) < 10 from storage.objects o where o.bucket_id = 'avatars' and o.name like u::text || '/%';
$$;
revoke all on function private.few_files(uuid) from public, anon;
grant execute on function private.few_files(uuid) to authenticated;
create policy cursive_files_few on storage.objects as restrictive for insert to authenticated
  with check (bucket_id <> 'avatars' or private.few_files((select auth.uid())));

-- 7. Usernames could be tried without end. 60 an hour, like the tries at an invitation code. One answer to every question, a list
--    that can be empty: with no row at all a caller can make the API take the question back, and the counted try with it. The
--    app reads the same list as before.
create table private.find_attempts (user_id uuid not null, at timestamptz not null default now());
create index find_attempts_user_at on private.find_attempts (user_id, at);
drop function public.find_profile(text);
create function public.find_profile(h text) returns jsonb
language plpgsql volatile security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then return '[]'; end if;
  if (select count(*) from private.find_attempts t where t.user_id = uid and t.at > now() - interval '1 hour') >= 60 then
    raise exception 'too many tries, wait an hour';
  end if;
  insert into private.find_attempts (user_id) values (uid);
  return (select coalesce(jsonb_agg(jsonb_build_object('id', p.id, 'handle', p.handle::text, 'name', p.name, 'avatar_path', p.avatar_path)), '[]')
    from public.profiles p where p.handle operator(extensions.=) h::extensions.citext
      and (p.findable or p.id = uid or private.knows(p.id, uid)) and not private.blocked(p.id, uid));
end $$;
revoke all on function public.find_profile(text) from public, anon;
grant execute on function public.find_profile(text) to authenticated;
select cron.schedule('cursive-find-attempts', '7 * * * *', $job$ delete from private.find_attempts where at < now() - interval '1 day' $job$);

-- 8. Deleting an account also takes its tries, and its email address out of the sign-in log if that is kept in the database.
create or replace function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  delete from private.join_attempts where user_id = uid;
  delete from private.plan_ledger where user_id = uid;
  delete from private.find_attempts where user_id = uid;
  delete from private.ask_ledger where user_id = uid;
  -- The log belongs to the sign-in server: whatever happens there, also when it is so long that the time runs out, the account goes.
  begin delete from auth.audit_log_entries e where e.payload ->> 'actor_id' = uid::text; exception when others or query_canceled then null; end;
  delete from auth.users where id = uid;
end $$;

-- 9. Somebody blocked could still read that the other one goes to a third person's plan, and so where and when.
drop policy members_read on public.plan_members;
create policy members_read on public.plan_members for select to authenticated
  using (user_id = (select auth.uid()) or (private.is_plan_member(plan_id, (select auth.uid())) and not private.blocked(user_id, (select auth.uid()))));
