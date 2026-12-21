alter table public.plan_members drop constraint plan_members_rsvp_check;
alter table public.plan_members add constraint plan_members_rsvp_check check (rsvp in ('invited','in','maybe','out'));

create table public.plan_options (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans on delete cascade,
  starts_at timestamptz not null,
  created_by uuid not null references public.profiles on delete cascade,
  created_at timestamptz not null default now(),
  unique (plan_id, starts_at)
);
create table public.plan_votes (
  option_id uuid not null references public.plan_options on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  primary key (option_id, user_id)
);
create table public.plan_cars (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans on delete cascade,
  driver uuid not null references public.profiles on delete cascade,
  seats int not null check (seats between 1 and 8),
  leaves_from text,
  leaves_at timestamptz,
  unique (plan_id, driver)
);
create table public.plan_seats (
  car_id uuid not null references public.plan_cars on delete cascade,
  plan_id uuid not null references public.plans on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  primary key (plan_id, user_id)
);
create index on public.plan_seats (car_id);
create table public.plan_items (
  id uuid primary key default gen_random_uuid(),
  plan_id uuid not null references public.plans on delete cascade,
  label text not null check (char_length(label) between 1 and 60),
  claimed_by uuid references public.profiles on delete set null,
  created_at timestamptz not null default now()
);
create index on public.plan_items (plan_id);
create table public.plan_locations (
  plan_id uuid not null references public.plans on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  lat double precision not null,
  lon double precision not null,
  updated_at timestamptz not null default now(),
  primary key (plan_id, user_id)
);
create table public.crews (
  id uuid primary key default gen_random_uuid(),
  owner uuid not null references public.profiles on delete cascade,
  name text not null check (char_length(name) between 1 and 40),
  created_at timestamptz not null default now()
);
create table public.crew_members (
  crew_id uuid not null references public.crews on delete cascade,
  user_id uuid not null references public.profiles on delete cascade,
  primary key (crew_id, user_id)
);
create index on public.plan_options (plan_id);
create index on public.plan_votes (user_id);
create index on public.crew_members (user_id);
create index on public.crews (owner);

create or replace function private.owns_crew(c uuid, u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from public.crews cr where cr.id = c and cr.owner = u);
$$;
revoke all on function private.owns_crew(uuid, uuid) from public;
grant execute on function private.owns_crew(uuid, uuid) to authenticated;

alter table public.plan_options enable row level security;
alter table public.plan_votes enable row level security;
alter table public.plan_cars enable row level security;
alter table public.plan_seats enable row level security;
alter table public.plan_items enable row level security;
alter table public.plan_locations enable row level security;
alter table public.crews enable row level security;
alter table public.crew_members enable row level security;

create policy options_read on public.plan_options for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy options_add on public.plan_options for insert to authenticated with check (created_by = (select auth.uid()) and private.is_plan_member(plan_id, (select auth.uid())));
create policy options_remove on public.plan_options for delete to authenticated using (created_by = (select auth.uid()));

create policy votes_read on public.plan_votes for select to authenticated using (exists (select 1 from public.plan_options o where o.id = option_id and private.is_plan_member(o.plan_id, (select auth.uid()))));
create policy votes_add on public.plan_votes for insert to authenticated with check (user_id = (select auth.uid()) and exists (select 1 from public.plan_options o where o.id = option_id and private.is_plan_member(o.plan_id, (select auth.uid()))));
create policy votes_remove on public.plan_votes for delete to authenticated using (user_id = (select auth.uid()));

create policy cars_read on public.plan_cars for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy cars_add on public.plan_cars for insert to authenticated with check (driver = (select auth.uid()) and private.is_plan_member(plan_id, (select auth.uid())));
create policy cars_update on public.plan_cars for update to authenticated using (driver = (select auth.uid())) with check (driver = (select auth.uid()));
create policy cars_remove on public.plan_cars for delete to authenticated using (driver = (select auth.uid()));

create policy seats_read on public.plan_seats for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy seats_take on public.plan_seats for insert to authenticated with check (user_id = (select auth.uid()) and private.is_plan_member(plan_id, (select auth.uid())) and exists (select 1 from public.plan_cars c where c.id = car_id and c.plan_id = plan_seats.plan_id));
create policy seats_leave on public.plan_seats for delete to authenticated using (user_id = (select auth.uid()) or exists (select 1 from public.plan_cars c where c.id = car_id and c.driver = (select auth.uid())));

create policy items_read on public.plan_items for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy items_add on public.plan_items for insert to authenticated with check (private.is_plan_member(plan_id, (select auth.uid())) and (claimed_by is null or claimed_by = (select auth.uid())));
create policy items_claim on public.plan_items for update to authenticated using (private.is_plan_member(plan_id, (select auth.uid())) and (claimed_by is null or claimed_by = (select auth.uid()))) with check (claimed_by is null or claimed_by = (select auth.uid()));
create policy items_remove on public.plan_items for delete to authenticated using (exists (select 1 from public.plans p where p.id = plan_id and p.owner = (select auth.uid())));

create policy locations_read on public.plan_locations for select to authenticated using (private.is_plan_member(plan_id, (select auth.uid())));
create policy locations_share on public.plan_locations for insert to authenticated with check (user_id = (select auth.uid()) and private.is_plan_member(plan_id, (select auth.uid())));
create policy locations_move on public.plan_locations for update to authenticated using (user_id = (select auth.uid())) with check (user_id = (select auth.uid()));
create policy locations_stop on public.plan_locations for delete to authenticated using (user_id = (select auth.uid()));

create policy crews_read on public.crews for select to authenticated using (owner = (select auth.uid()) or exists (select 1 from public.crew_members m where m.crew_id = id and m.user_id = (select auth.uid())));
create policy crews_add on public.crews for insert to authenticated with check (owner = (select auth.uid()));
create policy crews_update on public.crews for update to authenticated using (owner = (select auth.uid())) with check (owner = (select auth.uid()));
create policy crews_remove on public.crews for delete to authenticated using (owner = (select auth.uid()));

create policy crew_members_read on public.crew_members for select to authenticated using (user_id = (select auth.uid()) or private.owns_crew(crew_id, (select auth.uid())));
create policy crew_members_add on public.crew_members for insert to authenticated with check (private.owns_crew(crew_id, (select auth.uid())) and (user_id = (select auth.uid()) or private.is_friend(user_id, (select auth.uid()))));
create policy crew_members_remove on public.crew_members for delete to authenticated using (user_id = (select auth.uid()) or private.owns_crew(crew_id, (select auth.uid())));

create policy trips_read_plan on public.trips for select to authenticated using (plan_id is not null and visibility = 'friends' and private.is_plan_member(plan_id, (select auth.uid())));

alter publication supabase_realtime add table public.plan_options, public.plan_votes, public.plan_cars, public.plan_seats, public.plan_items, public.plan_locations;
