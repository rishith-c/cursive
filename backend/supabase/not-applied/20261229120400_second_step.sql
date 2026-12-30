-- A second step at sign-in (2026-12-29). Whoever turned it on is let in only with a key that went through both steps ("aal2",
-- which the sign-in server writes into it). Without this the second code would be a question that the app alone asks, and
-- anyone with the first step could go round it. Supabase makes and checks the codes (auth.mfa_factors); nothing here sees them.

-- 1. Is the caller still signed in? A key runs for up to an hour, also on a phone that was signed out from another one.
create function private.signed_in() returns boolean
language sql stable security definer set search_path = '' as $$
  select (select auth.jwt()) ->> 'session_id' is null
      or exists (select 1 from auth.sessions s where s.id = ((select auth.jwt()) ->> 'session_id')::uuid);
$$;
-- And through? With both steps done, or with no second step turned on, or when nobody is signed in.
create function private.through() returns boolean
language sql stable security definer set search_path = '' as $$
  select private.signed_in() and (coalesce((select auth.jwt()) ->> 'aal', '') = 'aal2'
      or not exists (select 1 from auth.mfa_factors f where f.user_id = (select auth.uid()) and f.status = 'verified'));
$$;
revoke all on function private.signed_in(), private.through() from public, anon;
grant execute on function private.signed_in(), private.through() to authenticated;

-- 2. Every table and every photo: a rule on top of all the others. Realtime goes by the tables' rules. A new table needs it too
--    (attack test 8 counts the ones without).
do $$ declare t text; begin
  for t in select c.relname from pg_class c join pg_namespace n on n.oid = c.relnamespace
           where n.nspname = 'public' and c.relkind in ('r', 'p') and c.relrowsecurity loop
    execute format('create policy second_step on public.%I as restrictive for all to authenticated using ((select private.through())) with check ((select private.through()))', t);
  end loop;
end $$;
create policy second_step on storage.objects as restrictive for all to authenticated
  using ((select private.through())) with check ((select private.through()));

-- 3. Functions with the owner's rights go past those rules, so every question to the API is stopped at the door, with its reason.
create function public.at_the_door() returns void
language plpgsql stable security definer set search_path = '' as $$
begin
  if not private.signed_in() then raise sqlstate 'PT401' using message = 'signed out'; end if;
  if not private.through() then raise sqlstate 'PT403' using message = 'second step needed'; end if;
end $$;
revoke all on function public.at_the_door() from public;
grant execute on function public.at_the_door() to anon, authenticated, service_role;
alter role authenticator set pgrst.db_pre_request = 'public.at_the_door';
notify pgrst, 'reload config';

-- 4. The app offers the second step only where this stands.
create function public.second_step_enforced() returns boolean
language sql immutable set search_path = '' as $$ select true $$;
revoke all on function public.second_step_enforced() from public, anon;
grant execute on function public.second_step_enforced() to authenticated;

-- 5. Wrong second codes. The sign-in server counts them only by internet address, 15 a minute and 30 at once, and writes nothing for a wrong
--    one. Supabase lets us put no rule on its list of questions (auth.mfa_challenges), only on sign-ins (auth.sessions). So a
--    job looks every minute: it writes down each question asked, where the sign-in server cannot take it away, and ends a
--    sign-in that has stood half done for ten minutes. The app asks a new question for every try. Ten without a right answer
--    are enough for a day: every half-done sign-in ends and no new one begins.
create table private.second_tries (id uuid primary key, factor_id uuid not null, at timestamptz not null);
create index second_tries_factor_at on private.second_tries (factor_id, at);
-- When somebody last had both steps. Whoever has only the first step can sign every phone out, and support would then see none.
create table private.second_seen (user_id uuid primary key references auth.users (id) on delete cascade, at timestamptz not null);
create function private.shut_today(u uuid) returns boolean
language sql stable security definer set search_path = '' as $$
  select exists (select 1 from auth.mfa_factors f where f.user_id = u and f.status = 'verified'
    and (select count(*) from private.second_tries t where t.factor_id = f.id and t.at > now() - interval '1 day') >= 10);
$$;
create function private.half_done() returns void
language plpgsql security definer set search_path = '' as $$
begin
  insert into private.second_tries (id, factor_id, at)
    select c.id, c.factor_id, c.created_at from auth.mfa_challenges c where c.verified_at is null and c.created_at > now() - interval '10 minutes'
    on conflict (id) do nothing;
  -- A phone with both steps, or a right second code, also when somebody signed that phone out right after.
  insert into private.second_seen as k (user_id, at)
    select x.user_id, max(x.at) from (
        select s.user_id, coalesce(s.refreshed_at at time zone 'utc', s.updated_at, s.created_at) from auth.sessions s where s.aal = 'aal2'
        union all select f.user_id, c.verified_at from auth.mfa_challenges c join auth.mfa_factors f on f.id = c.factor_id where c.verified_at is not null) x (user_id, at)
      group by x.user_id having max(x.at) is not null
    on conflict (user_id) do update set at = excluded.at where excluded.at > k.at;
  -- A right answer forgives what was asked before it.
  delete from private.second_tries t where t.at < now() - interval '30 days'
    or exists (select 1 from auth.mfa_challenges c where c.factor_id = t.factor_id and c.verified_at >= t.at);
  delete from auth.sessions s using auth.mfa_factors f
    where f.user_id = s.user_id and f.status = 'verified' and s.aal is distinct from 'aal2'
      and (s.created_at < now() - interval '10 minutes' or private.shut_today(s.user_id));
end $$;
-- This stands in the way of every sign-in: if it cannot count, it lets people through. The sign-in server hands these words on to the
-- app, which knows them by "error granting user".
create function private.not_today() returns trigger
language plpgsql security definer set search_path = '' as $$
declare shut boolean := false;
begin
  begin shut := private.shut_today(new.user_id); exception when others then null; end;
  if shut then raise exception 'error granting user: too many second codes'; end if;
  return new;
end $$;
revoke all on function private.shut_today(uuid), private.half_done(), private.not_today() from public, anon, authenticated;
create trigger not_today before insert on auth.sessions for each row execute function private.not_today();

-- The job is late by up to a minute, and in that minute many addresses at once have many tries. So the same ten are counted at the moment
-- of a right answer too, when the sign-in server lifts the sign-in to both steps.
create function private.not_by_luck() returns trigger
language plpgsql security definer set search_path = '' as $$
declare since timestamptz; asked int := 0;
begin
  begin
    -- This right answer is written already: what counts is asked after the one before it.
    since := greatest(now() - interval '1 day', (select c.verified_at from auth.mfa_challenges c
      where c.factor_id = new.factor_id and c.verified_at is not null order by c.verified_at desc offset 1 limit 1));
    select count(*) into asked from (
        select t.id from private.second_tries t where t.factor_id = new.factor_id and t.at > since
        union select c.id from auth.mfa_challenges c where c.factor_id = new.factor_id and c.created_at > since) x
      where not exists (select 1 from auth.mfa_challenges v where v.id = x.id and v.verified_at is not null);
  exception when others then null; end;
  if asked >= 10 then raise exception 'too many second codes'; end if;
  return new;
end $$;
revoke all on function private.not_by_luck() from public, anon, authenticated;
create trigger not_by_luck before update of aal on auth.sessions for each row
  when (new.aal = 'aal2' and old.aal is distinct from 'aal2') execute function private.not_by_luck();
select cron.schedule('cursive-half-done', '* * * * *', $job$ select private.half_done() $job$);
-- The scheduler writes a line for every run and never deletes one.
select cron.schedule('cursive-job-log', '41 4 * * *', $job$ delete from cron.job_run_details where end_time < now() - interval '7 days' $job$);

-- 6. Everything once, here: if the sign-in server's tables may not be read, this whole file is taken back, and nothing is shut.
select private.half_done(), private.shut_today(gen_random_uuid()), public.at_the_door();
