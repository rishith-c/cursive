-- Attack test 7: what the security check of 2026-12-29 found. Ana hosts, Ben is her friend, Cy is a stranger. Everything is
-- rolled back by the exception at the end, whose RESULTS are the report: each line has to end as it says in "(want ...)".
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid(); p uuid := gen_random_uuid(); q uuid := gen_random_uuid(); o uuid := gen_random_uuid(); m uuid := gen_random_uuid(); r text := ''; n int; t text; was text; now_is text; other text; j jsonb; got uuid; i int;
begin
  insert into auth.users (id, email, aud, role) values (a,'zz_a@example.test','authenticated','authenticated'), (b,'zz_b@example.test','authenticated','authenticated'), (c,'zz_c@example.test','authenticated','authenticated');
  insert into public.profiles (id, handle, name) values (a,'zz_test_a','Ana'), (b,'zz_test_b','Ben'), (c,'zz_test_c','Cy');
  insert into public.friendships (requester, addressee, status) values (a,b,'accepted');
  insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at) values (p,a,'x','Peak',37,-122,now()+interval '1 day');
  insert into public.plan_members (plan_id, user_id, rsvp) values (p,b,'in'); insert into public.messages (id, plan_id, sender, body) values (m,p,b,'rude');
  -- A second plan of hers, which Ben is not in; and what the sign-in server writes down of him.
  insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at) values (o,a,'x','Shore',37,-122,now()+interval '2 days');
  insert into auth.audit_log_entries (id, payload) values (gen_random_uuid(), json_build_object('actor_id', b));
  select invite_code into was from public.plans where id=p; select invite_code into other from public.plans where id=o;

  -- Ana: reports and blocks Ben.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true); execute 'set local role authenticated';
  begin insert into public.reports (reporter, reason) values (a,'nothing named'); r := r||E'\n01 an empty report: ALLOWED (want blocked)'; exception when others then r := r||E'\n01 an empty report: blocked (want blocked)'; end;
  insert into public.reports (reporter, target_user, reason) values (a,b,'their name'); insert into public.reports (reporter, message_id, reason) values (a,m,'their words');
  insert into public.blocks (blocker, blocked) values (a,b);
  select string_agg(x.handle||' '||x.name,',') into t from public.my_blocks() x; r := r||E'\n02 Ana sees whom she blocked: '||coalesce(t,'nobody')||' (want zz_test_b Ben)';
  begin insert into public.blocks (blocker, blocked, name) values (a,c,'made up'); r := r||E'\n03 a block with a name of one''s own: ALLOWED (want blocked)'; exception when others then r := r||E'\n03 a block with a name of one''s own: blocked (want blocked)'; end;
  select invite_code into now_is from public.plans where id=p; r := r||E'\n04 the plan has a new link: '||(now_is is distinct from was and length(now_is) = 12)::text||' (want true)';
  select invite_code into now_is from public.plans where id=o; r := r||E'\n32 so has the one he was not in: '||(now_is is distinct from other and length(now_is) = 12)::text||' (want true)';
  begin insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at, invite_code) values (gen_random_uuid(),a,'x','Peak',37,-122,now(),'zzzzzzzzzzzz'); r := r||E'\n05 a link chosen by hand: ALLOWED (want blocked)'; exception when others then r := r||E'\n05 a link chosen by hand: blocked (want blocked)'; end;
  begin insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at, details) values (gen_random_uuid(),a,'x','Peak',37,-122,now(),jsonb_build_object('notes', (select string_agg(md5(g::text),'') from generate_series(1,9000) g))); r := r||E'\n06 a huge plan: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n06 a huge plan: blocked (want blocked)'; end;
  begin insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at) values (gen_random_uuid(),a,'x','Peak',1e18,300,now()); r := r||E'\n07 a plan off the earth: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n07 a plan off the earth: blocked (want blocked)'; end;
  begin insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at, details) values (gen_random_uuid(),a,'x','Peak',37,-122,now(),'{"placeName":"Peak"}'); r := r||E'\n08 a plan as the app makes it: ok (want ok)'; exception when others then r := r||E'\n08 a plan as the app makes it: '||sqlerrm||' (want ok)'; end;
  begin update public.profiles set handle='zz_Test_a' where id=a; r := r||E'\n09 a capital in a username: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n09 a capital in a username: blocked (want blocked)'; end;
  begin for i in 1..12 loop insert into storage.objects (bucket_id, name) values ('avatars', a||'/x-'||i||'.jpg'); end loop; r := r||E'\n10 a dozen photos: ALLOWED (want blocked)'; exception when others then r := r||E'\n10 a dozen photos: blocked (want blocked)'; end;
  insert into storage.objects (bucket_id, name) values ('avatars', a||'/one-1.jpg'); r := r||E'\n11 one photo: ok (want ok)';
  begin insert into public.messages (plan_id, sender, body, created_at) values (p,a,'late',now()+interval '1 year'); r := r||E'\n25 a time of one''s own on a message: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n25 a time of one''s own on a message: blocked (want blocked)'; end;
  begin insert into public.friendships (requester, addressee, created_at) values (a,c,now()-interval '1 year'); r := r||E'\n26 a time of one''s own on a request: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n26 a time of one''s own on a request: blocked (want blocked)'; end;
  execute 'reset role';

  -- Cy, a stranger who has two account numbers and the old link.
  perform set_config('request.jwt.claims', json_build_object('sub',c,'role','authenticated')::text, true); execute 'set local role authenticated';
  select public.join_plan(was) into got; r := r||E'\n12 the old link: '||case when got is null then 'refused' else 'ALLOWED' end||' (want refused)';
  insert into public.blocks (blocker, blocked) values (c,a); select string_agg(x.handle||x.name,',') into t from public.my_blocks() x; r := r||E'\n13 the name behind an account number, by a block: '||coalesce(t,'nobody')||' (want Someone)';
  delete from public.blocks where blocker=c; insert into public.friendships (requester, addressee) values (c,a);
  select public.my_data() into j; r := r||E'\n14 the same by a friend request and the copy of the data: '||coalesce(j #>> '{friends,0,username}','nothing')||' (want nothing)';
  begin for i in 1..61 loop perform 1 from public.find_profile('zz_nobody'); end loop; r := r||E'\n15 61 usernames in an hour: ALLOWED (want stopped)'; exception when others then r := r||E'\n15 61 usernames in an hour: '||case when sqlerrm like 'too many tries%' then 'stopped' else sqlerrm end||' (want stopped)'; end;
  select jsonb_array_length(public.find_profile('zz_test_b')) into n; r := r||E'\n16 one username: '||n||' (want 1)';
  select count(*) into n from public.find_profile('zz_nobody'); r := r||E'\n30 a username nobody has still gives one answer: '||n||' (want 1)';
  begin for i in 1..31 loop insert into public.friendships (requester, addressee) values (c,b); delete from public.friendships where requester=c and addressee=b; end loop; r := r||E'\n33 31 requests in a day, each taken back: ALLOWED (want stopped)'; exception when others then r := r||E'\n33 31 requests in a day, each taken back: '||case when sqlerrm like 'too many requests%' then 'stopped' else sqlerrm end||' (want stopped)'; end;
  begin perform 1 from private.find_attempts; r := r||E'\n17 the list of tries, read directly: ALLOWED (want blocked)'; exception when others then r := r||E'\n17 the list of tries, read directly: blocked (want blocked)'; end;
  execute 'reset role';

  -- Cy's plan with Ana and Ben in it: she blocked him, and he does not see that she goes.
  insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at) values (q,c,'y','Lake',37,-122,now()+interval '1 day');
  insert into public.plan_members (plan_id, user_id, rsvp) values (q,a,'in'), (q,b,'in');
  -- Ben, reported twice, wants his account gone.
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true); execute 'set local role authenticated';
  select count(*) into n from public.plan_members where plan_id=q and user_id=a; r := r||E'\n22 Ben sees that Ana goes to Cy''s plan: '||n||' (want 0)';
  select count(*) into n from public.plan_members where plan_id=q; r := r||E'\n23 Ben sees the others there: '||n||' (want 2)';
  begin perform public.delete_account(); r := r||E'\n18 someone reported deletes the account: ok (want ok)'; exception when others then r := r||E'\n18 someone reported deletes the account: '||sqlerrm||' (want ok)'; end;
  execute 'reset role';
  select count(*) into n from auth.users where id=b; r := r||E'\n19 accounts of theirs left: '||n||' (want 0)';
  select count(*), max(body_copy) into n, t from public.reports where reporter=a; r := r||E'\n20 the reports stay, with the words: '||n||' '||coalesce(t,'none')||' (want 2 rude)';
  select count(*) into n from public.friendships where requester=c and addressee=a and status='pending'; r := r||E'\n21 Cy''s request to Ana waits: '||n||' (want 1)';
  -- Somebody who is signed in leaves a password behind (the sign-in server does this with its own rights).
  update auth.users set encrypted_password = 'zz' where id=a; select encrypted_password into t from auth.users where id=a; r := r||E'\n24 a password left behind: '||case when t = '' then 'gone' else 'KEPT' end||' (want gone)';
  begin update auth.users set email_change = 'eve@example.test' where id=a; r := r||E'\n31 another address left behind: ALLOWED (want blocked)'; exception when others then r := r||E'\n31 another address left behind: blocked (want blocked)'; end;
  begin insert into auth.identities (provider_id, user_id, identity_data, provider, created_at, updated_at) values ('zz-eve', a, '{"sub":"zz-eve","email":"eve@example.test"}', 'google', now(), now()); r := r||E'\n34 somebody else''s sign-in tied to it: ALLOWED (want blocked)'; exception when others then r := r||E'\n34 somebody else''s sign-in tied to it: '||case when sqlerrm = 'that sign-in has another address' then 'blocked' else sqlerrm end||' (want blocked)'; end;
  begin insert into auth.identities (provider_id, user_id, identity_data, provider, created_at, updated_at) values ('zz-ana', a, '{"sub":"zz-ana","email":"zz_a@example.test"}', 'google', now(), now()); r := r||E'\n35 her own, with the same address: ok (want ok)'; exception when others then r := r||E'\n35 her own, with the same address: '||sqlerrm||' (want ok)'; end;
  select count(*) into n from auth.audit_log_entries where payload ->> 'actor_id' = b::text; r := r||E'\n27 Ben in the sign-in log: '||n||' (want 0)';
  -- Cy's plan is full: Cy, Ana and 38 more, and one who said no.
  for i in 1..39 loop got := gen_random_uuid(); insert into auth.users (id, email, aud, role) values (got,'zz_'||i||'@example.test','authenticated','authenticated'); insert into public.profiles (id, handle, name) values (got,'zz_full_'||i,'Full'); insert into public.plan_members (plan_id, user_id, rsvp) values (q,got,case when i = 1 then 'out' else 'in' end); end loop;
  select invite_code into was from public.plans where id=q;
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true); execute 'set local role authenticated';
  begin select public.join_plan(was) into got; r := r||E'\n28 a full plan opens for who is in it: '||coalesce((got = q)::text,'no')||' (want true)'; exception when others then r := r||E'\n28 a full plan opens for who is in it: '||sqlerrm||' (want true)'; end;
  insert into public.friendships (requester, addressee) values (a,c);
  select count(*)||' '||max(status) into t from public.friendships; r := r||E'\n29 Ana asks Cy, who had asked her: '||t||' (want 1 accepted)';
  execute 'reset role';
  raise exception 'RESULTS (all rolled back)%', r;
end $$;
