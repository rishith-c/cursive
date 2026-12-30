-- A full plan (40 people): whoever is in it already still opens its link, and those who said no take no place.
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
  -- Two who join at the same moment wait for each other, so both cannot take the last place.
  perform 1 from public.plans p where p.id = pid for no key update;
  if exists (select 1 from public.plan_members m where m.plan_id = pid and m.user_id = uid and m.rsvp <> 'out') then return pid; end if;
  if (select count(*) from public.plan_members m where m.plan_id = pid and m.rsvp <> 'out') >= 40 then raise exception 'plan is full'; end if;
  insert into public.plan_members (plan_id, user_id, rsvp) values (pid, uid, 'invited')
    on conflict (plan_id, user_id) do update set rsvp = 'invited', updated_at = now()
    where public.plan_members.rsvp = 'out';
  return pid;
end $$;
