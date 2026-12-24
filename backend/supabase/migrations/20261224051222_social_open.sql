-- Friends and chat open in the app (2026-12-23).
-- 1. The free limit (one plan a week) is kept by the app, which knows who bought Pro; the server cannot know yet and
--    would refuse paying people. Here only a limit against floods, for everyone.
create or replace function private.count_plan() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from private.plan_ledger l where l.user_id = new.owner and l.at > now() - interval '7 days') >= 30 then
    raise exception 'too many plans';
  end if;
  insert into private.plan_ledger (user_id) values (new.owner);
  return new;
end $$;

-- 2. Slurs and threats are refused in messages, names and usernames (App Store guideline 1.2).
create function private.clean(t text) returns boolean
language sql immutable set search_path = '' as $$
  select t !~* '\m(n[i1]gg(er|a)s?|f[a4]gg?[o0]ts?|k[i1]kes?|sp[i1]cs?|ch[i1]nks?|tr[a4]nn(y|ies)|r[e3]t[a4]rds?|cunts?|kys|kill yourself)\M';
$$;
revoke all on function private.clean(text) from public, anon, authenticated;
create function private.refuse_message() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not private.clean(new.body) then raise exception 'not allowed here'; end if;
  return new;
end $$;
create trigger messages_clean before insert on public.messages for each row execute function private.refuse_message();
create function private.refuse_profile() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if not (private.clean(new.name) and private.clean(new.handle::text)) then raise exception 'not allowed here'; end if;
  return new;
end $$;
create trigger profiles_clean before insert or update on public.profiles for each row execute function private.refuse_profile();
