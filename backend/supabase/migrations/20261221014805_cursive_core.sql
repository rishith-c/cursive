create extension if not exists citext;
create schema if not exists private;
grant usage on schema private to authenticated;

create table public.profiles (
  id uuid primary key references auth.users on delete cascade,
  handle citext unique not null check (handle ~ '^[a-z0-9_.]{3,20}$'),
  name text not null check (char_length(name) between 1 and 40),
  avatar_path text,
  home_area text,
  created_at timestamptz not null default now()
);

create table public.friendships (
  id uuid primary key default gen_random_uuid(),
  requester uuid not null references public.profiles on delete cascade,
  addressee uuid not null references public.profiles on delete cascade,
  status text not null default 'pending' check (status in ('pending','accepted')),
  created_at timestamptz not null default now(),
  unique (requester, addressee),
  check (requester <> addressee)
);
create index on public.friendships (addressee);

create table public.plans (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references public.profiles on delete cascade,
  place_ref text not null,
  place_name text not null,
  place_lat double precision not null,
  place_lon double precision not null,
  starts_at timestamptz not null,
  details jsonb not null default '{}',
  invite_code text unique not null default encode(gen_random_bytes(9), 'base64'),
  created_at timestamptz not null default now()
);
create index on public.plans (owner);

create table public.plan_members (
  plan_id uuid not null references public.plans on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  rsvp text not null default 'invited' check (rsvp in ('invited','in','out')),
  updated_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);
create index on public.plan_members (user_id);

create table public.messages (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans on delete cascade,
  sender uuid not null references public.profiles on delete cascade,
  body text not null check (char_length(body) between 1 and 2000),
  created_at timestamptz not null default now()
);
create index on public.messages (plan_id, created_at);

create table public.trips (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles on delete cascade,
  plan_id uuid references public.plans on delete set null,
  place_ref text not null,
  place_name text not null,
  place_lat double precision not null,
  place_lon double precision not null,
  started_at timestamptz not null,
  ended_at timestamptz not null,
  distance_m double precision not null default 0,
  climb_m double precision not null default 0,
  route jsonb,
  photo_paths text[] not null default '{}',
  visibility text not null default 'friends' check (visibility in ('friends','private')),
  hide_place boolean not null default false,
  created_at timestamptz not null default now()
);
create index on public.trips (user_id, started_at desc);

create table public.patches (
  id uuid primary key default gen_random_uuid(),
  user_id uuid not null references public.profiles on delete cascade,
  trip_id uuid references public.trips on delete set null,
  place_ref text not null,
  place_name text not null,
  kind text not null,
  earned_at timestamptz not null default now(),
  unique (user_id, place_ref)
);

create or replace function private.is_friend(a uuid, b uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.friendships f where f.status = 'accepted'
    and ((f.requester = a and f.addressee = b) or (f.requester = b and f.addressee = a)));
$$;
create or replace function private.is_plan_member(p uuid, u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.plan_members m where m.plan_id = p and m.user_id = u)
      or exists (select 1 from public.plans pl where pl.id = p and pl.owner = u);
$$;
revoke all on function private.is_friend(uuid, uuid) from public;
revoke all on function private.is_plan_member(uuid, uuid) from public;
grant execute on function private.is_friend(uuid, uuid) to authenticated;
grant execute on function private.is_plan_member(uuid, uuid) to authenticated;

create or replace function private.add_owner_member() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  insert into public.plan_members (plan_id, user_id, rsvp) values (new.id, new.owner, 'in') on conflict do nothing;
  return new;
end $$;
create trigger plans_add_owner after insert on public.plans for each row execute function private.add_owner_member();

create or replace function public.join_plan(code text) returns uuid
language plpgsql security definer set search_path = '' as $$
declare pid uuid;
begin
  if auth.uid() is null then raise exception 'not signed in'; end if;
  select id into pid from public.plans where invite_code = code;
  if pid is null then raise exception 'plan not found'; end if;
  insert into public.plan_members (plan_id, user_id, rsvp) values (pid, auth.uid(), 'invited') on conflict do nothing;
  return pid;
end $$;
revoke all on function public.join_plan(text) from public, anon;
grant execute on function public.join_plan(text) to authenticated;

alter table public.profiles enable row level security;
alter table public.friendships enable row level security;
alter table public.plans enable row level security;
alter table public.plan_members enable row level security;
alter table public.messages enable row level security;
alter table public.trips enable row level security;
alter table public.patches enable row level security;

create policy profiles_read on public.profiles for select to authenticated using (true);
create policy profiles_insert on public.profiles for insert to authenticated with check (id = (select auth.uid()));
create policy profiles_update on public.profiles for update to authenticated using (id = (select auth.uid())) with check (id = (select auth.uid()));

create policy friendships_read on public.friendships for select to authenticated using ((select auth.uid()) in (requester, addressee));
create policy friendships_request on public.friendships for insert to authenticated with check (requester = (select auth.uid()) and status = 'pending');
create policy friendships_accept on public.friendships for update to authenticated using (addressee = (select auth.uid())) with check (addressee = (select auth.uid()));
create policy friendships_remove on public.friendships for delete to authenticated using ((select auth.uid()) in (requester, addressee));

create policy plans_read on public.plans for select to authenticated using (owner = (select auth.uid()) or private.is_plan_member(id, (select auth.uid())));
create policy plans_insert on public.plans for insert to authenticated with check (owner = (select auth.uid()));
create policy plans_update on public.plans for update to authenticated using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy plans_delete on public.plans for delete to authenticated using (owner = (select auth.uid()));

create policy members_read on public.plan_members for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy members_invite on public.plan_members for insert to authenticated with check (
  exists (select 1 from public.plans p where p.id = plan_id and p.owner = (select auth.uid()))
  and private.is_friend(user_id, (select auth.uid())) and rsvp = 'invited');
create policy members_rsvp on public.plan_members for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy members_leave on public.plan_members for delete to authenticated using (
  user_id = (select auth.uid()) or exists (select 1 from public.plans p where p.id = plan_id and p.owner = (select auth.uid())));

create policy messages_read on public.messages for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy messages_send on public.messages for insert to authenticated with check (sender = (select auth.uid()) and private.is_plan_member(plan_id, (select auth.uid())));

create policy trips_read on public.trips for select to authenticated using (
  user_id = (select auth.uid()) or (visibility = 'friends' and private.is_friend(user_id, (select auth.uid()))));
create policy trips_insert on public.trips for insert to authenticated with check (user_id = (select auth.uid()));
create policy trips_update on public.trips for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy trips_delete on public.trips for delete to authenticated using (user_id = (select auth.uid()));

create policy patches_read on public.patches for select to authenticated using (user_id = (select auth.uid()) or private.is_friend(user_id, (select auth.uid())));
create policy patches_insert on public.patches for insert to authenticated with check (user_id = (select auth.uid()));

alter publication supabase_realtime add table public.messages, public.plan_members;
