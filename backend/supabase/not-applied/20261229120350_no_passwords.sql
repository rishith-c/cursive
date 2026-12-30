-- Cursive has no passwords, but the sign-in server takes one from anybody who is signed in. Whoever read somebody's mail once
-- could leave one behind and come back with it, also after "Sign out everywhere else". Only the reviewer's account keeps one
-- (App Review cannot read an email). An empty password is what the sign-in server itself writes for "none".
create function private.no_password() returns trigger
language plpgsql set search_path = '' as $$
begin
  if new.email is distinct from 'review@gocursive.vercel.app' then new.encrypted_password := ''; end if;
  return new;
end $$;
create trigger no_password before insert or update of encrypted_password on auth.users for each row execute function private.no_password();
update auth.users set encrypted_password = '' where email is distinct from 'review@gocursive.vercel.app' and encrypted_password <> '';

-- The same with the address: whoever read the mail once could give the account their own and keep it for good. The app never
-- changes it, and support writes "email" itself.
create function private.same_address() returns trigger
language plpgsql set search_path = '' as $$
begin
  if coalesce(new.email_change, '') <> '' and new.email_change is distinct from old.email_change then
    raise exception 'the address cannot be changed here';
  end if;
  return new;
end $$;
create trigger same_address before update of email_change on auth.users for each row execute function private.same_address();

-- And with a sign-in of their own: the sign-in server ties a Google or Apple account to whoever is signed in, also when "Allow manual
-- linking" is off. It has to have the account's own address.
create function private.same_person() returns trigger
language plpgsql set search_path = '' as $$
begin
  if exists (select 1 from auth.users u where u.id = new.user_id and u.email <> ''
             and lower(u.email) is distinct from lower(new.identity_data ->> 'email')) then
    raise exception 'that sign-in has another address';
  end if;
  return new;
end $$;
create trigger same_person before insert on auth.identities for each row
  when (new.provider not in ('email', 'phone')) execute function private.same_person();

-- Nobody calls these three by hand, as in the other files. The rules above work without that right.
revoke all on function private.no_password(), private.same_address(), private.same_person() from public, anon, authenticated;
