-- Saved places (also from a shared Reel), block and report, Pro held by the server, account deletion, file storage.

-- 1. Saved places: private to their owner.
create table public.saves (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles(id) on delete cascade,
  place_ref text,
  place_name text check (place_name is null or char_length(place_name) between 1 and 120),
  place_lat double precision check (place_lat is null or place_lat between -90 and 90),
  place_lon double precision check (place_lon is null or place_lon between -180 and 180),
  kind text check (kind is null or char_length(kind) <= 40),
  source text not null default 'app' check (source in ('app', 'instagram', 'link')),
  source_url text check (source_url is null or (char_length(source_url) <= 500 and source_url ~ '^https://')),
  note text check (note is null or char_length(note) <= 500),
  created_at timestamptz not null default now(),
  unique (user_id, place_ref),
  check (place_ref is not null or source_url is not null)
);
create index saves_user_at on public.saves (user_id, created_at desc);
alter table public.saves enable row level security;
revoke update on public.saves from authenticated;
grant update (place_ref, place_name, place_lat, place_lon, kind, note) on public.saves to authenticated;
create policy saves_read on public.saves for select to authenticated using (user_id = (select auth.uid()));
create policy saves_add on public.saves for insert to authenticated with check (user_id = (select auth.uid()));
create policy saves_update on public.saves for update to authenticated
  using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy saves_remove on public.saves for delete to authenticated using (user_id = (select auth.uid()));
create function private.limit_saves() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from public.saves s where s.user_id = new.user_id) >= 2000 then raise exception 'too many saved places'; end if;
  return new;
end $$;
create trigger saves_limit before insert on public.saves for each row execute function private.limit_saves();

-- 2. Block: the two people stop seeing each other.
create table public.blocks (
  blocker uuid not null references public.profiles(id) on delete cascade,
  blocked uuid not null references public.profiles(id) on delete cascade,
  created_at timestamptz not null default now(),
  primary key (blocker, blocked),
  check (blocker <> blocked)
);
alter table public.blocks enable row level security;
revoke update on public.blocks from authenticated;
create policy blocks_read on public.blocks for select to authenticated using (blocker = (select auth.uid()));
create policy blocks_add on public.blocks for insert to authenticated with check (blocker = (select auth.uid()));
create policy blocks_remove on public.blocks for delete to authenticated using (blocker = (select auth.uid()));

create function private.blocked(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.blocks k
                 where (k.blocker = a and k.blocked = b) or (k.blocker = b and k.blocked = a));
$$;
create function private.shares_plan(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.plan_members m1 join public.plan_members m2 on m1.plan_id = m2.plan_id
                 where m1.user_id = a and m2.user_id = b and m1.rsvp <> 'out' and m2.rsvp <> 'out');
$$;
create or replace function private.knows(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select not private.blocked(a, b) and (
    exists (select 1 from public.friendships f
            where (f.requester = a and f.addressee = b) or (f.requester = b and f.addressee = a))
    or private.shares_plan(a, b));
$$;
revoke all on function private.blocked(uuid, uuid), private.shares_plan(uuid, uuid) from public, anon;
grant execute on function private.blocked(uuid, uuid), private.shares_plan(uuid, uuid) to authenticated;

create function private.on_block() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  delete from public.friendships f
    where (f.requester = new.blocker and f.addressee = new.blocked) or (f.requester = new.blocked and f.addressee = new.blocker);
  return new;
end $$;
create trigger blocks_end_friendship after insert on public.blocks for each row execute function private.on_block();

drop policy friendships_request on public.friendships;
create policy friendships_request on public.friendships for insert to authenticated
  with check (requester = (select auth.uid()) and status = 'pending' and not private.blocked(requester, addressee));
drop policy messages_read on public.messages;
create policy messages_read on public.messages for select to authenticated
  using (private.is_active_member(plan_id, (select auth.uid())) and not private.blocked(sender, (select auth.uid())));
drop policy locations_read on public.plan_locations;
create policy locations_read on public.plan_locations for select to authenticated
  using (user_id = (select auth.uid())
         or (private.is_going(plan_id, (select auth.uid())) and updated_at > now() - interval '30 minutes'
             and not private.blocked(user_id, (select auth.uid()))));

create or replace function public.find_profile(h text)
returns table (id uuid, handle text, name text, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.handle::text, p.name, p.avatar_path from public.profiles p
  where (select auth.uid()) is not null and p.handle operator(extensions.=) h::extensions.citext
    and not private.blocked(p.id, (select auth.uid())) limit 1;
$$;

create or replace function public.join_plan(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare pid uuid; own uuid; uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  if (select count(*) from private.join_attempts j where j.user_id = uid and j.at > now() - interval '1 hour') >= 20 then
    raise exception 'too many tries, wait an hour';
  end if;
  insert into private.join_attempts (user_id) values (uid);
  select p.id, p.owner into pid, own from public.plans p where p.invite_code = code and p.starts_at > now() - interval '1 day';
  -- A wrong code returns null instead of raising, so the try above is kept and counted.
  if pid is null or private.blocked(uid, own) then return null; end if;
  if (select count(*) from public.plan_members m where m.plan_id = pid) >= 40 then raise exception 'plan is full'; end if;
  insert into public.plan_members (plan_id, user_id, rsvp) values (pid, uid, 'invited')
    on conflict (plan_id, user_id) do update set rsvp = 'invited', updated_at = now()
    where public.plan_members.rsvp = 'out';
  return pid;
end $$;

-- 3. Report: write-only for people; read in the Supabase dashboard. The server keeps a copy of a reported message.
create table public.reports (
  id uuid primary key default gen_random_uuid(),
  reporter uuid not null references public.profiles(id) on delete cascade,
  target_user uuid references public.profiles(id) on delete set null,
  message_id uuid references public.messages(id) on delete set null,
  plan_id uuid references public.plans(id) on delete set null,
  reason text not null check (char_length(reason) between 1 and 500),
  body_copy text,
  created_at timestamptz not null default now(),
  check (target_user is not null or message_id is not null or plan_id is not null)
);
alter table public.reports enable row level security;
revoke all on public.reports from authenticated;
grant insert (reporter, target_user, message_id, plan_id, reason) on public.reports to authenticated;
create policy reports_add on public.reports for insert to authenticated with check (reporter = (select auth.uid()));
create function private.on_report() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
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
create trigger reports_fill before insert on public.reports for each row execute function private.on_report();

-- 4. Pro is written only by the server. The free limit (one plan a week) holds even if plans are deleted.
create table public.entitlements (
  user_id uuid primary key references public.profiles(id) on delete cascade,
  pro_until timestamptz,
  product text,
  original_transaction_id text,
  updated_at timestamptz not null default now()
);
alter table public.entitlements enable row level security;
revoke all on public.entitlements from authenticated;
grant select on public.entitlements to authenticated;
create policy entitlements_read on public.entitlements for select to authenticated using (user_id = (select auth.uid()));

create table private.plan_ledger (user_id uuid not null, at timestamptz not null default now());
create index plan_ledger_user_at on private.plan_ledger (user_id, at);
create function private.count_plan() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not exists (select 1 from public.entitlements e where e.user_id = new.owner and e.pro_until > now())
     and (select count(*) from private.plan_ledger l where l.user_id = new.owner and l.at > now() - interval '7 days') >= 1 then
    raise exception 'free plan limit';
  end if;
  insert into private.plan_ledger (user_id) values (new.owner);
  return new;
end $$;
create trigger plans_free_limit before insert on public.plans for each row execute function private.count_plan();

-- 5. Delete my account: removes the account and, by cascade, every row tied to it.
create function public.delete_account() returns void
language plpgsql security definer set search_path = '' as $$
declare uid uuid := auth.uid();
begin
  if uid is null then raise exception 'not signed in'; end if;
  delete from private.join_attempts where user_id = uid;
  delete from private.plan_ledger where user_id = uid;
  delete from auth.users where id = uid;
end $$;
revoke all on function public.delete_account() from public, anon;
grant execute on function public.delete_account() to authenticated;

-- 6. Files: private buckets, one folder per person (the folder name is the account id).
insert into storage.buckets (id, name, public, file_size_limit, allowed_mime_types) values
  ('avatars', 'avatars', false, 2097152, array['image/jpeg', 'image/png', 'image/heic', 'image/webp']),
  ('trip-photos', 'trip-photos', false, 8388608, array['image/jpeg', 'image/png', 'image/heic', 'image/webp']);

create function private.can_see_files(folder text, u uuid, friends_only boolean) returns boolean
language plpgsql stable security definer set search_path = '' as $$
declare o uuid;
begin
  if folder = u::text then return true; end if;
  o := folder::uuid;
  if private.blocked(o, u) then return false; end if;
  if friends_only then
    return exists (select 1 from public.friendships f where f.status = 'accepted'
                   and ((f.requester = o and f.addressee = u) or (f.requester = u and f.addressee = o)))
        or private.shares_plan(o, u);
  end if;
  return private.knows(o, u);
exception when others then return false;
end $$;
revoke all on function private.can_see_files(text, uuid, boolean) from public, anon;
grant execute on function private.can_see_files(text, uuid, boolean) to authenticated;

create policy cursive_files_add on storage.objects for insert to authenticated
  with check (bucket_id in ('avatars', 'trip-photos') and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy cursive_files_change on storage.objects for update to authenticated
  using (bucket_id in ('avatars', 'trip-photos') and (storage.foldername(name))[1] = (select auth.uid())::text)
  with check (bucket_id in ('avatars', 'trip-photos') and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy cursive_files_remove on storage.objects for delete to authenticated
  using (bucket_id in ('avatars', 'trip-photos') and (storage.foldername(name))[1] = (select auth.uid())::text);
create policy cursive_files_read on storage.objects for select to authenticated
  using ((bucket_id = 'avatars' and private.can_see_files((storage.foldername(name))[1], (select auth.uid()), false))
      or (bucket_id = 'trip-photos' and private.can_see_files((storage.foldername(name))[1], (select auth.uid()), true)));
