-- The time of a message or a friend request is the server's: sent by hand, it got round the limits and hid later messages.
revoke insert on public.messages, public.friendships from authenticated;
grant insert (id, plan_id, sender, body) on public.messages to authenticated;
grant insert (requester, addressee) on public.friendships to authenticated;
-- So is the code of an invitation's link: one chosen by hand can be guessed, or be one that somebody else had.
revoke insert on public.plans from authenticated;
grant insert (id, owner, place_ref, place_name, place_lat, place_lon, starts_at, details) on public.plans to authenticated;

-- Requests are counted in a list of their own, so that taking them back does not free the day's 30.
create table private.ask_ledger (user_id uuid not null, at timestamptz not null default now());
create index ask_ledger_user_at on private.ask_ledger (user_id, at);
create or replace function private.limit_requests() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  if (select count(*) from private.ask_ledger l where l.user_id = new.requester and l.at > now() - interval '1 day') >= 30 then
    raise exception 'too many requests today';
  end if;
  insert into private.ask_ledger (user_id) values (new.requester);
  return new;
end $$;
select cron.schedule('cursive-ask-ledger', '17 * * * *', $job$ delete from private.ask_ledger where at < now() - interval '1 day' $job$);
