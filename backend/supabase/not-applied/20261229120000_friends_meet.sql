-- Two people who ask each other become friends once: the second request accepts the first.
create function private.meet_request() returns trigger
language plpgsql security definer set search_path = '' as $$
begin
  -- Only the asker's own request: this runs with the owner's rights.
  if new.requester is distinct from auth.uid() then return new; end if;
  -- Two requests at the same moment wait for each other.
  perform pg_advisory_xact_lock(hashtextextended(least(new.requester, new.addressee)::text || greatest(new.requester, new.addressee)::text, 0));
  update public.friendships f set status = 'accepted' where f.requester = new.addressee and f.addressee = new.requester;
  if found then return null; end if;
  return new;
end $$;
revoke all on function private.meet_request() from public, anon, authenticated;
create trigger friendships_meet before insert on public.friendships for each row execute function private.meet_request();
-- Pairs that are there twice keep one row, the accepted one if there is one ('accepted' sorts before 'pending').
delete from public.friendships a using public.friendships b
  where a.requester = b.addressee and a.addressee = b.requester and (a.status, a.id) > (b.status, b.id);
