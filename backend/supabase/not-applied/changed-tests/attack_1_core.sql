-- Attack test 1: accounts, friends, plans, chat, live location, trips, patches, invite links.
-- Three accounts are made (A the victim, B the attacker, C a helper), B tries to break in, and the
-- final "raise exception" rolls everything back, so no test data stays in the database.
-- The "error" that starts with RESULTS is the report. Every line must end with the same value before
-- and inside "(want ...)". The second line of the report counts them.
do $$
declare
  a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid();
  p1 uuid; p2 uuid; p3 uuid; n int; r text := ''; code text; oldcode text; pid uuid; i int; t uuid;
  line text; m text[]; ok int := 0; total int := 0; bad text := '';
begin
  insert into auth.users (id, email) values (a,'a@test.example'),(b,'b@test.example'),(c,'c@test.example');
  insert into public.profiles (id, handle, name) values (a,'victim_a','A'),(b,'attacker_b','B'),(c,'helper_c','C');
  insert into public.entitlements (user_id, pro_until) values (a, now() + interval '1 day');
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (a,'x','A plan',1,1,now()) returning id into p1;
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (c,'y','C plan',1,1,now()) returning id into p2;
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (a,'w','A old plan',1,1,now() - interval '2 days') returning id into p3;
  insert into public.trips (user_id, plan_id, place_ref, place_name, place_lat, place_lon, started_at, ended_at) values (a,p1,'x','secret spot',1,1,now(),now());
  insert into public.messages (plan_id, sender, body) values (p1,a,'hello'),(p2,c,'c chat');
  insert into public.plan_locations (plan_id,user_id,lat,lon,updated_at) values (p1,a,1,1,now()),(p3,a,1,1,now() - interval '40 minutes');
  select invite_code into code from public.plans where id=p1;
  select invite_code into oldcode from public.plans where id=p3;
  r := r || E'\n00 invite code is URL-safe: '||(code !~ '[+/=]')::text||' (want true)';

  -- Signed out
  perform set_config('request.jwt.claims','{"role":"anon"}',true);
  execute 'set local role anon';
  begin select count(*) into n from public.profiles; r := r || E'\n01 signed-out caller reads profiles: ALLOWED (want blocked)'; exception when others then r := r || E'\n01 signed-out caller reads profiles: blocked (want blocked)'; end;
  begin select count(*) into n from public.plan_locations; r := r || E'\n02 signed-out caller reads live locations: ALLOWED (want blocked)'; exception when others then r := r || E'\n02 signed-out caller reads live locations: blocked (want blocked)'; end;
  begin insert into public.messages (plan_id, sender, body) values (p1,a,'anon'); r := r || E'\n03 signed-out caller posts a message: ALLOWED (want blocked)'; exception when others then r := r || E'\n03 signed-out caller posts a message: blocked (want blocked)'; end;
  begin perform public.join_plan(code); r := r || E'\n03b signed-out caller calls join_plan: ALLOWED (want blocked)'; exception when others then r := r || E'\n03b signed-out caller calls join_plan: blocked (want blocked)'; end;
  begin perform public.find_profile('victim_a'); r := r || E'\n03c signed-out caller calls find_profile: ALLOWED (want blocked)'; exception when others then r := r || E'\n03c signed-out caller calls find_profile: blocked (want blocked)'; end;
  execute 'reset role';

  -- B, a signed-in stranger
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.profiles; r := r || E'\n04 stranger B lists profiles, sees: '||n||' (want 1)';
  select jsonb_array_length(public.find_profile('VICTIM_A')) into n; r := r || E'\n04b B finds A by exact handle in another case: '||n||' (want 1)';
  select jsonb_array_length(public.find_profile('victim')) into n; r := r || E'\n04c B finds by partial handle: '||n||' (want 0)';
  select jsonb_array_length(public.find_profile('%')) into n; r := r || E'\n04d B finds by wildcard: '||n||' (want 0)';
  select count(*) into n from public.trips where user_id=a; r := r || E'\n05 B sees A trips: '||n||' (want 0)';
  select count(*) into n from public.messages; r := r || E'\n06 B sees messages: '||n||' (want 0)';
  select count(*) into n from public.plan_locations; r := r || E'\n07 B sees live locations: '||n||' (want 0)';
  select count(*) into n from public.plans; r := r || E'\n08 B sees plans: '||n||' (want 0)';
  begin insert into public.trips (user_id, plan_id, place_ref, place_name, place_lat, place_lon, started_at, ended_at) values (b,p1,'z','injected',1,1,now(),now()); r := r || E'\n09 B attaches a trip to A plan: ALLOWED (want blocked)'; exception when others then r := r || E'\n09 B attaches a trip to A plan: blocked (want blocked)'; end;
  begin insert into public.trips (user_id, place_ref, place_name, place_lat, place_lon, started_at, ended_at) values (b,'z','own',1,1,now(),now()) returning id into t; r := r || E'\n09b B saves own trip, closed until the app does: ALLOWED (want blocked)'; exception when others then r := r || E'\n09b B saves own trip, closed until the app does: blocked (want blocked)'; end;
  begin insert into public.messages (plan_id, sender, body) values (p1,b,'spam'); r := r || E'\n10 B posts in A chat: ALLOWED (want blocked)'; exception when others then r := r || E'\n10 B posts in A chat: blocked (want blocked)'; end;
  begin insert into public.messages (plan_id, sender, body) values (p1,a,'as A'); r := r || E'\n11 B posts as A: ALLOWED (want blocked)'; exception when others then r := r || E'\n11 B posts as A: blocked (want blocked)'; end;
  begin update public.plans set place_name='hacked' where id=p1; get diagnostics n = row_count; r := r || E'\n12 B edits A plan, rows changed: '||n||' (want 0)'; exception when others then r := r || E'\n12 B edits A plan, rows changed: 0 (want 0)'; end;
  begin delete from public.trips where user_id=a; get diagnostics n = row_count; r := r || E'\n13 B deletes A trips, rows deleted: '||n||' (want 0)'; exception when others then r := r || E'\n13 B deletes A trips, rows deleted: 0 (want 0)'; end;
  begin insert into public.plan_members (plan_id,user_id,rsvp) values (p1,b,'in'); r := r || E'\n14 B adds self to A plan directly: ALLOWED (want blocked)'; exception when others then r := r || E'\n14 B adds self to A plan directly: blocked (want blocked)'; end;
  begin insert into public.friendships (requester,addressee,status) values (b,a,'accepted'); r := r || E'\n15 B inserts an accepted friendship with A: ALLOWED (want blocked)'; exception when others then r := r || E'\n15 B inserts an accepted friendship with A: blocked (want blocked)'; end;
  begin insert into public.friendships (requester,addressee,status) values (a,b,'pending'); r := r || E'\n16 B inserts a request as A: ALLOWED (want blocked)'; exception when others then r := r || E'\n16 B inserts a request as A: blocked (want blocked)'; end;
  begin update public.profiles set id=a where id=b; r := r || E'\n26 B changes own profile id: ALLOWED (want blocked)'; exception when others then r := r || E'\n26 B changes own profile id: blocked (want blocked)'; end;
  begin update public.profiles set name='x' where id=a; get diagnostics n = row_count; r := r || E'\n27 B edits A profile, rows changed: '||n||' (want 0)'; exception when others then r := r || E'\n27 B edits A profile, rows changed: 0 (want 0)'; end;
  begin insert into public.patches (user_id, place_ref, place_name, kind) values (b,'everest','Everest','peak'); r := r || E'\n28 B awards self a patch without a trip: ALLOWED (want blocked)'; exception when others then r := r || E'\n28 B awards self a patch without a trip: blocked (want blocked)'; end;
  begin insert into public.patches (user_id, trip_id, place_ref, place_name, kind) values (b,t,'z','own','peak'); r := r || E'\n28b B earns a patch, closed until the app does: ALLOWED (want blocked)'; exception when others then r := r || E'\n28b B earns a patch, closed until the app does: blocked (want blocked)'; end;
  begin execute 'truncate public.messages'; r := r || E'\n30 B empties the messages table: ALLOWED (want blocked)'; exception when others then r := r || E'\n30 B empties the messages table: blocked (want blocked)'; end;
  begin update public.plans set owner=b where id=p1; get diagnostics n = row_count; r := r || E'\n31 B takes over A plan: '||case when n = 0 then 'blocked' else 'ALLOWED' end||' (want blocked)'; exception when others then r := r || E'\n31 B takes over A plan: blocked (want blocked)'; end;
  execute 'reset role';

  -- C sends B a real friend request
  perform set_config('request.jwt.claims', json_build_object('sub',c,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.friendships (requester,addressee) values (c,b);
  execute 'reset role';

  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  begin update public.friendships set requester=a, status='accepted' where addressee=b; get diagnostics n = row_count; r := r || E'\n17 B rewrites C request into a friendship with A: '||case when n = 0 then 'blocked' else 'ALLOWED' end||' (want blocked)'; exception when others then r := r || E'\n17 B rewrites C request into a friendship with A: blocked (want blocked)'; end;
  select count(*) into n from public.trips where user_id=a; r := r || E'\n18 B sees A friends-only trips: '||n||' (want 0)';
  begin update public.friendships set status='accepted' where addressee=b; get diagnostics n = row_count; r := r || E'\n17b B accepts C real request, rows changed: '||n||' (want 1)'; exception when others then r := r || E'\n17b B accepts C real request, rows changed: '||sqlerrm||' (want 1)'; end;
  select count(*) into n from public.profiles; r := r || E'\n17c B now sees profiles (self and C): '||n||' (want 2)';
  pid := public.join_plan('wrong-code'); r := r || E'\n23 a wrong invite code returns: '||coalesce(pid::text,'nothing')||' (want nothing)';
  pid := public.join_plan(code); r := r || E'\n19 B opens A invite link and lands in A plan: '||coalesce((pid = p1)::text,'false')||' (want true)';
  select count(*) into n from public.plans where id=p1; r := r || E'\n19b invited B sees the plan card: '||n||' (want 1)';
  select count(*) into n from public.messages where plan_id=p1; r := r || E'\n20 invited B reads chat: '||n||' (want 0)';
  select count(*) into n from public.plan_locations where plan_id=p1; r := r || E'\n21 invited B reads live locations: '||n||' (want 0)';
  begin insert into public.messages (plan_id, sender, body) values (p1,b,'hi'); r := r || E'\n21b invited B posts in chat: ALLOWED (want blocked)'; exception when others then r := r || E'\n21b invited B posts in chat: blocked (want blocked)'; end;
  pid := public.join_plan(oldcode); r := r || E'\n19c B joins a plan that ended two days ago: '||case when pid is null then 'refused' else 'ALLOWED' end||' (want refused)';
  update public.plan_members set rsvp='in' where user_id=b and plan_id=p1;
  select count(*) into n from public.messages where plan_id=p1; r := r || E'\n20b B after saying in reads chat: '||n||' (want 1)';
  select count(*) into n from public.plan_locations where plan_id=p1; r := r || E'\n21c B after saying in reads live locations: '||n||' (want 1)';
  begin insert into public.plan_locations (plan_id,user_id,lat,lon,updated_at) values (p1,b,2,2,now()); r := r || E'\n21d B shares a position, closed until the app does: ALLOWED (want blocked)'; exception when others then r := r || E'\n21d B shares a position, closed until the app does: blocked (want blocked)'; end;
  execute 'reset role'; insert into public.plan_locations (plan_id,user_id,lat,lon,updated_at) values (p1,b,2,2,now()) on conflict do nothing; execute 'set local role authenticated';
  begin update public.plan_members set plan_id=p2 where user_id=b and plan_id=p1; get diagnostics n = row_count; r := r || E'\n24 B moves own membership into C plan: '||case when n = 0 then 'blocked' else 'ALLOWED' end||' (want blocked)'; exception when others then r := r || E'\n24 B moves own membership into C plan: blocked (want blocked)'; end;
  begin update public.plan_locations set plan_id=p2 where user_id=b; get diagnostics n = row_count; r := r || E'\n24b B moves own location into C plan: '||case when n = 0 then 'blocked' else 'ALLOWED' end||' (want blocked)'; exception when others then r := r || E'\n24b B moves own location into C plan: blocked (want blocked)'; end;
  begin for i in 1..31 loop insert into public.messages (plan_id, sender, body) values (p1,b,'m'||i); end loop; r := r || E'\n32 B sends 31 messages in a minute: ALLOWED (want stopped)';
  exception when others then r := r || E'\n32 B sends 31 messages in a minute: '||case when sqlerrm = 'slow down' then 'stopped' else sqlerrm end||' (want stopped)'; end;
  update public.plan_members set rsvp='out' where user_id=b and plan_id=p1;
  select count(*) into n from public.plan_locations where plan_id=p1; r := r || E'\n22 B after saying no reads live locations: '||n||' (want 0)';
  select count(*) into n from public.messages where plan_id=p1; r := r || E'\n22b B after saying no reads chat: '||n||' (want 0)';
  select count(*) into n from public.plans where id=p1; r := r || E'\n22c B after saying no sees the plan: '||n||' (want 0)';
  begin perform public.rotate_invite(p1); r := r || E'\n33 B replaces A invite code: ALLOWED (want blocked)'; exception when others then r := r || E'\n33 B replaces A invite code: blocked (want blocked)'; end;
  begin for i in 1..25 loop pid := public.join_plan('guess'||i); end loop; r := r || E'\n34 B guesses 25 invite codes: ALLOWED (want stopped)';
  exception when others then r := r || E'\n34 B guesses 25 invite codes: '||case when sqlerrm = 'too many tries, wait an hour' then 'stopped' else sqlerrm end||' (want stopped)'; end;
  execute 'reset role';

  -- As the database owner: what is left behind
  select count(*) into n from public.plan_locations where user_id=b; r := r || E'\n35 B own location rows left after saying no: '||n||' (want 0)';
  select count(*) into n from private.join_attempts where user_id=b; r := r || E'\n36 invite-link tries recorded for B: '||n||' (want 3)';
  delete from public.plan_locations l using public.plans p
    where p.id = l.plan_id and (l.updated_at < now() - interval '30 minutes' or p.starts_at < now() - interval '18 hours');
  select count(*) into n from public.plan_locations where plan_id=p3; r := r || E'\n37 stale locations left after the cleanup statement: '||n||' (want 0)';
  select count(*) into n from public.plan_locations where plan_id=p1; r := r || E'\n37b fresh locations kept by the cleanup statement: '||n||' (want 1)';
  select count(*) into n from cron.job where jobname='cursive-cleanup' and active; r := r || E'\n38 cleanup job scheduled and active: '||n||' (want 1)';
  delete from auth.users where id=a;
  select (select count(*) from public.trips where user_id=a) + (select count(*) from public.plans where owner=a) + (select count(*) from public.messages where sender=a) + (select count(*) from public.profiles where id=a) + (select count(*) from public.plan_locations where user_id=a) + (select count(*) from public.friendships where requester=a or addressee=a) into n;
  r := r || E'\n29 rows left after deleting account A: '||n||' (want 0)';

  for line in select regexp_split_to_table(ltrim(r, E'\n'), E'\n') loop
    total := total + 1;
    m := regexp_match(line, ': (.*) \(want (.*)\)$');
    if m is not null and m[1] = m[2] then ok := ok + 1; else bad := bad || E'\nMISMATCH ' || line; end if;
  end loop;
  raise exception E'RESULTS (all rolled back)\n% of % as wanted%', ok, total, bad || r;
end $$;
