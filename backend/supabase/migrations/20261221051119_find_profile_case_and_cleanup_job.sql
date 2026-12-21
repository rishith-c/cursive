-- find_profile compared as plain text (case-sensitive) because its empty search_path hid citext's operator.
create or replace function public.find_profile(h text)
returns table (id uuid, handle text, name text, avatar_path text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.handle::text, p.name, p.avatar_path from public.profiles p
  where (select auth.uid()) is not null and p.handle operator(extensions.=) h::extensions.citext limit 1;
$$;

-- Live locations are removed 30 minutes after the last update or 18 hours after the outing's start,
-- whichever comes first; invite-link tries are kept one day.
create extension if not exists pg_cron with schema pg_catalog;
select cron.schedule('cursive-cleanup', '*/10 * * * *', $job$
  delete from public.plan_locations l using public.plans p
    where p.id = l.plan_id and (l.updated_at < now() - interval '30 minutes' or p.starts_at < now() - interval '18 hours');
  delete from private.join_attempts where at < now() - interval '1 day';
$job$);
