-- Attack test 3: a block removes the person from your plan; a pending request or an invite link does not expose
-- a profile or a home area. Run after every migration. Nothing persists: the script ends by raising RESULTS,
-- which rolls everything back. Every line must match its "(want ...)".
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid(); d uuid := gen_random_uuid(); p1 uuid; p3 uuid; n int; r text := ''; t text;
begin
  insert into auth.users (id, email) values (a,'a@test.example'),(b,'b@test.example'),(c,'c@test.example'),(d,'d@test.example');
  insert into public.profiles (id, handle, name) values (a,'victim_a','A'),(b,'attacker_b','B'),(c,'helper_c','C'),(d,'friend_d','D');
  insert into public.profile_private (user_id, home_area) values (a,'Mill Valley');
  insert into public.friendships (requester, addressee, status) values (a,d,'accepted');
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (a,'x','A plan',1,1,now()) returning id into p1;
  insert into public.plans (owner, place_ref, place_name, place_lat, place_lon, starts_at) values (d,'y','D plan',1,1,now()) returning id into p3;
  insert into public.plan_members (plan_id,user_id,rsvp) values (p1,b,'in'),(p3,a,'in'),(p3,b,'in');
  insert into public.plan_locations (plan_id,user_id,lat,lon,updated_at) values (p1,a,1,1,now()),(p1,b,2,2,now());
  insert into public.trips (user_id, plan_id, place_ref, place_name, place_lat, place_lon, started_at, ended_at) values (a,p1,'x','secret',1,1,now(),now());
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.blocks (blocker, blocked) values (a,b);
  execute 'reset role';
  select count(*) into n from public.plan_locations where user_id=b and plan_id=p1; r := r || E'\n01 blocked B position rows left in A plan: '||n||' (want 0)';
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.plans where id=p1; r := r || E'\n02 blocked B sees A plan: '||n||' (want 0)';
  select count(*) into n from public.trips where user_id=a; r := r || E'\n03 blocked B sees A trip: '||n||' (want 0)';
  select count(*) into n from public.plans where id=p3; r := r || E'\n04 B still in D plan, where both are guests: '||n||' (want 1)';
  select count(*) into n from public.profiles where id=a; r := r || E'\n05 B sees A profile through D plan: '||n||' (want 0)';
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',c,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  insert into public.friendships (requester, addressee) values (c,a);
  select count(*) into n from public.profiles where id=a; r := r || E'\n06 C sends A a request, then sees A profile: '||n||' (want 0)';
  select count(*) into n from public.profile_private; r := r || E'\n07 C reads any home area: '||n||' (want 0)';
  begin insert into public.profile_private (user_id, home_area) values (a,'moved'); r := r || E'\n08 C writes A home area: ALLOWED (want blocked)'; exception when others then r := r || E'\n08 C writes A home area: blocked (want blocked)'; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  select count(*) into n from public.profiles where id=c; r := r || E'\n09 A sees who sent the request (C): '||n||' (want 1)';
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',d,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  select max(home_area) into t from public.profile_private where user_id=a; r := r || E'\n10 accepted friend D reads A home area: '||coalesce(t,'nothing')||' (want Mill Valley)';
  execute 'reset role';
  raise exception 'RESULTS (all rolled back)%', r;
end $$;
