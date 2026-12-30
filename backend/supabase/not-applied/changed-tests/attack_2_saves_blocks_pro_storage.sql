-- Attack test 2: saved places, Pro, reports, file storage, blocks, account deletion.
-- Three accounts are made (A the victim, B the attacker, C a helper), B tries to break in, and the
-- final "raise exception" rolls everything back, so no test data stays in the database.
-- The "error" that starts with RESULTS is the report. Every line must end with the same value before
-- and inside "(want ...)". The second line of the report counts them.
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
  p1 uuid; p2 uuid; pb uuid; n int; r text := ''; code text; pid uuid; m1 uuid; m2 uuid; t text;
  line text; m text[]; ok int := 0; total int := 0; bad text := '';
begin
  insert into auth.users (id, email) values (a,'a@test.example'),(b,'b@test.example'),(c,'c@test.example');
  insert into public.profiles (id, handle, name) values (a,'victim_a','A'),(b,'attacker_b','B'),(c,'helper_c','C');
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (a,'x','A plan',1,1,now()) returning id into p1;
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (c,'y','C plan',1,1,now()) returning id into p2;
  insert into public.plan_members (plan_id,user_id,rsvp) values (p2,a,'in'),(p2,b,'in');
  insert into public.friendships (requester,addressee,status) values (a,b,'accepted');
  insert into public.trips (user_id, place_ref, place_name, place_lat, place_lon, started_at, ended_at) values (a,'x','secret spot',1,1,now(),now());
  insert into public.messages (plan_id, sender, body) values (p1,a,'private to A plan') returning id into m1;
  insert into public.messages (plan_id, sender, body) values (p2,a,'rude message') returning id into m2;
  insert into public.saves (user_id, place_ref, place_name) values (a,'x','A saved');
  insert into storage.objects (bucket_id, name) values ('avatars', a||'/me.jpg'), ('trip-photos', a||'/t.jpg');
  select invite_code into code from public.plans where id=p1;

  -- B is A's friend and shares C's plan with A
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  -- Saved places
  begin insert into public.saves (user_id, source, source_url) values (b,'instagram','https://www.instagram.com/reel/abc/'); r := r || E'\n01 B saves a Reel link, closed until the app does: ALLOWED (want blocked)'; exception when others then r := r || E'\n01 B saves a Reel link, closed until the app does: blocked (want blocked)'; end;
  begin insert into public.saves (user_id, place_ref, place_name) values (a,'q','planted'); r := r || E'\n02 B plants a save in A list: ALLOWED (want blocked)'; exception when others then r := r || E'\n02 B plants a save in A list: blocked (want blocked)'; end;
  select count(*) into n from public.saves; r := r || E'\n03 B sees saves (own only): '||n||' (want 0)';
  begin insert into public.saves (user_id, source, source_url) values (b,'link','javascript:alert(1)'); r := r || E'\n04 B saves a link that is not https: ALLOWED (want blocked)'; exception when others then r := r || E'\n04 B saves a link that is not https: blocked (want blocked)'; end;
  begin update public.saves set user_id=a where user_id=b; r := r || E'\n05 B moves own save into A list: ALLOWED (want blocked)'; exception when others then r := r || E'\n05 B moves own save into A list: blocked (want blocked)'; end;
  -- Pro and the free limit
  begin insert into public.entitlements (user_id, pro_until) values (b, now() + interval '10 years'); r := r || E'\n06 B makes self Pro: ALLOWED (want blocked)'; exception when others then r := r || E'\n06 B makes self Pro: blocked (want blocked)'; end;
  begin insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (b,'z','B plan 1',1,1,now()) returning id into pb; r := r || E'\n07 free B makes a first plan this week: ok (want ok)'; exception when others then r := r || E'\n07 free B makes a first plan this week: '||sqlerrm||' (want ok)'; end;
  begin insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (b,'z','B plan 2',1,1,now()); r := r || E'\n08 free B makes a second plan: ok (want ok)'; exception when others then r := r || E'\n08 free B makes a second plan: '||sqlerrm||' (want ok)'; end;
  delete from public.plans where id=pb;
  begin insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (b,'z','B plan 3',1,1,now()); r := r || E'\n09 B deletes the plan and makes another: ok (want ok)'; exception when others then r := r || E'\n09 B deletes the plan and makes another: '||sqlerrm||' (want ok)'; end;
  -- Reports
  begin insert into public.reports (reporter, message_id, reason) values (b,m2,'rude'); r := r || E'\n10 B reports a message in a plan B is in: ok (want ok)'; exception when others then r := r || E'\n10 B reports a message in a plan B is in: '||sqlerrm||' (want ok)'; end;
  begin insert into public.reports (reporter, message_id, reason) values (b,m1,'fishing'); r := r || E'\n11 B reports a message from a chat B is not in: ALLOWED (want message not found)'; exception when others then r := r || E'\n11 B reports a message from a chat B is not in: '||sqlerrm||' (want message not found)'; end;
  begin select count(*) into n from public.reports; r := r || E'\n12 B reads reports: ALLOWED (want blocked)'; exception when others then r := r || E'\n12 B reads reports: blocked (want blocked)'; end;
  begin insert into public.reports (reporter, target_user, reason, body_copy) values (b,a,'x','forged quote'); r := r || E'\n13 B forges the quoted text of a report: ALLOWED (want blocked)'; exception when others then r := r || E'\n13 B forges the quoted text of a report: blocked (want blocked)'; end;
  begin insert into public.reports (reporter, target_user, reason) values (a,b,'framing'); r := r || E'\n14 B files a report as A: ALLOWED (want blocked)'; exception when others then r := r || E'\n14 B files a report as A: blocked (want blocked)'; end;
  -- Files
  begin insert into storage.objects (bucket_id, name) values ('avatars', b||'/me.jpg'); r := r || E'\n15 B uploads own avatar: ok (want ok)'; exception when others then r := r || E'\n15 B uploads own avatar: '||sqlerrm||' (want ok)'; end;
  begin insert into storage.objects (bucket_id, name) values ('avatars', a||'/evil.jpg'); r := r || E'\n16 B uploads into A folder: ALLOWED (want blocked)'; exception when others then r := r || E'\n16 B uploads into A folder: blocked (want blocked)'; end;
  begin insert into storage.objects (bucket_id, name) values ('trip-photos', b||'/t.jpg'); r := r || E'\n16b B uploads a trip photo, closed until the app does: ALLOWED (want blocked)'; exception when others then r := r || E'\n16b B uploads a trip photo, closed until the app does: blocked (want blocked)'; end;
  begin update storage.objects set bucket_id = 'trip-photos' where bucket_id = 'avatars' and name = b||'/me.jpg'; get diagnostics n = row_count; r := r || E'\n16c B moves a photo there, closed until the app does: '||case when n = 0 then 'blocked' else 'ALLOWED' end||' (want blocked)'; exception when others then r := r || E'\n16c B moves a photo there, closed until the app does: blocked (want blocked)'; end;
  begin delete from storage.objects where name = a||'/me.jpg'; get diagnostics n = row_count; r := r || E'\n17 B deletes A avatar: '||case when n = 0 then 'blocked' else 'ALLOWED' end||' (want blocked)'; exception when others then r := r || E'\n17 B deletes A avatar: blocked (want blocked)'; end;
  select count(*) into n from storage.objects where name like a||'/%'; r := r || E'\n18 friend B sees A files: '||n||' (want 2)';
  -- Before the block
  select count(*) into n from public.trips where user_id=a; r := r || E'\n19 friend B sees A trip: '||n||' (want 1)';
  select count(*) into n from public.messages where plan_id=p2; r := r || E'\n20 B sees A message in the shared plan: '||n||' (want 1)';
  begin insert into public.blocks (blocker, blocked) values (a,b); r := r || E'\n21 B creates a block in A name: ALLOWED (want blocked)'; exception when others then r := r || E'\n21 B creates a block in A name: blocked (want blocked)'; end;
  execute 'reset role';
  select count(*), max(body_copy) into n, t from public.reports where reporter in (a,b,c);
  r := r || E'\n22 reports stored: '||n||' (want 1)';
  r := r || E'\n22b server copy of the reported message: '||coalesce(t,'none')||' (want rude message)';
  select count(*) into n from unnest(array['trips','patches','saves','plan_options','plan_votes','plan_cars','plan_seats','plan_items','plan_locations','crews','crew_members']) x where has_any_column_privilege('authenticated', 'public.'||x, 'insert, update'); r := r || E'\n22c tables closed until the app uses them that still take writes: '||n||' (want 0)';

  -- A blocks B
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.blocks (blocker, blocked) values (a,b);
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.trips where user_id=a; r := r || E'\n23 after A blocks B, B sees A trip: '||n||' (want 0)';
  select count(*) into n from public.messages where plan_id=p2; r := r || E'\n24 blocked B sees A messages in the shared plan: '||n||' (want 0)';
  select jsonb_array_length(public.find_profile('victim_a')) into n; r := r || E'\n25 blocked B finds A by handle: '||n||' (want 0)';
  select count(*) into n from public.profiles where id=a; r := r || E'\n26 blocked B sees A profile: '||n||' (want 0)';
  select count(*) into n from storage.objects where name like a||'/%'; r := r || E'\n27 blocked B sees A files: '||n||' (want 0)';
  begin insert into public.friendships (requester,addressee) values (b,a); r := r || E'\n28 blocked B sends A a new request: ALLOWED (want blocked)'; exception when others then r := r || E'\n28 blocked B sends A a new request: blocked (want blocked)'; end;
  pid := public.join_plan(code); r := r || E'\n29 blocked B opens A invite link: '||case when pid is null then 'refused' else 'ALLOWED' end||' (want refused)';
  select count(*) into n from public.blocks; r := r || E'\n30 B sees who blocked them: '||n||' (want 0)';
  -- B deletes own account
  perform public.delete_account();
  execute 'reset role';
  select (select count(*) from public.profiles where id=b) + (select count(*) from public.saves where user_id=b) + (select count(*) from public.plan_members where user_id=b) + (select count(*) from auth.users where id=b) + (select count(*) from private.plan_ledger where user_id=b) + (select count(*) from private.join_attempts where user_id=b) into n;
  r := r || E'\n31 rows left after B deletes own account: '||n||' (want 0)';
  select count(*) into n from public.profiles where id in (a,b,c); r := r || E'\n32 other accounts untouched: '||n||' (want 2)';
  select count(*) into n from storage.objects where name like b||'/%'; r := r || E'\n33 B files left in storage, a known gap, the app must delete them first: '||n||' (want 1)';
  -- Pro, set by the server
  insert into public.entitlements (user_id, pro_until) values (c, now() + interval '1 month');
  perform set_config('request.jwt.claims', json_build_object('sub',c,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  begin insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (c,'z','C second plan',1,1,now()); r := r || E'\n34 Pro C makes a second plan this week: ok (want ok)'; exception when others then r := r || E'\n34 Pro C makes a second plan this week: '||sqlerrm||' (want ok)'; end;
  execute 'reset role';

  for line in select regexp_split_to_table(ltrim(r, E'\n'), E'\n') loop
    total := total + 1;
    m := regexp_match(line, ': (.*) \(want (.*)\)$');
    if m is not null and m[1] = m[2] then ok := ok + 1; else bad := bad || E'\nMISMATCH ' || line; end if;
  end loop;
  raise exception E'RESULTS (all rolled back)\n% of % as wanted%', ok, total, bad || r;
end $$;
