-- The second step: Ana turns it on, someone has only her first step, and Ben has none. Everything is rolled back by the exception at the end.
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); here uuid := gen_random_uuid(); own uuid := gen_random_uuid(); fresh uuid := gen_random_uuid(); stale uuid := gen_random_uuid(); bens uuid := gen_random_uuid(); r text := ''; n int; j jsonb; t text;
begin
  insert into auth.users (id, email, aud, role) values (a,'zz_a@example.test','authenticated','authenticated'), (b,'zz_b@example.test','authenticated','authenticated');
  insert into public.profiles (id, handle, name) values (a,'zz_test_a','Ana'), (b,'zz_test_b','Ben');
  insert into public.friendships (requester, addressee, status) values (a,b,'accepted');
  insert into auth.mfa_factors (id, user_id, friendly_name, factor_type, status, created_at, updated_at, secret) values (gen_random_uuid(), a, 'zz codes', 'totp', 'unverified', now(), now(), 'zz');
  -- Begun and never finished: it asks for nothing.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated','aal','aal1')::text, true); execute 'set local role authenticated';
  select count(*) into n from public.profiles where id=a; r := r||E'\n01 begun only, A reads own profile: '||n||' (want 1)';
  begin perform public.at_the_door(); r := r||E'\n02 begun only, the door: open (want open)'; exception when others then r := r||E'\n02 begun only, the door: shut (want open)'; end;
  execute 'reset role';
  update auth.mfa_factors set status='verified' where user_id=a;
  -- Only the first step: someone who reads Ana's mail.
  execute 'set local role authenticated';
  select count(*) into n from public.profiles where id=a; r := r||E'\n03 first step only, own profile: '||n||' (want 0)';
  select count(*) into n from public.profiles where id=b; r := r||E'\n04 first step only, a friend''s profile: '||n||' (want 0)';
  update public.profiles set name='Eve' where id=a; get diagnostics n = row_count; r := r||E'\n05 first step only, changes the name: '||n||' (want 0)';
  begin perform public.at_the_door(); r := r||E'\n06 first step only, the door: open (want shut)'; exception when sqlstate 'PT403' then r := r||E'\n06 first step only, the door: shut (want shut)'; end;
  begin insert into storage.objects (bucket_id, name) values ('avatars', a||'/eve-1.jpg'); r := r||E'\n07 first step only, a photo: ALLOWED (want blocked)'; exception when others then r := r||E'\n07 first step only, a photo: blocked (want blocked)'; end;
  begin insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at, details) values (gen_random_uuid(), a, 'zz', 'zz', 37, -122, now() + interval '1 day', '{}'); r := r||E'\n08 first step only, a plan: ALLOWED (want blocked)'; exception when others then r := r||E'\n08 first step only, a plan: blocked (want blocked)'; end;
  execute 'reset role';
  -- A key that says nothing about its steps is one from the first.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true); execute 'set local role authenticated';
  begin perform public.at_the_door(); r := r||E'\n09 a key without a level, the door: open (want shut)'; exception when sqlstate 'PT403' then r := r||E'\n09 a key without a level, the door: shut (want shut)'; end;
  execute 'reset role';
  -- Both steps: Ana herself.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated','aal','aal2')::text, true); execute 'set local role authenticated';
  select count(*) into n from public.profiles where id=a; r := r||E'\n10 both steps, own profile: '||n||' (want 1)';
  update public.profiles set name='Ana R' where id=a; get diagnostics n = row_count; r := r||E'\n11 both steps, changes the name: '||n||' (want 1)';
  begin perform public.at_the_door(); r := r||E'\n12 both steps, the door: open (want open)'; exception when others then r := r||E'\n12 both steps, the door: shut (want open)'; end;
  insert into storage.objects (bucket_id, name) values ('avatars', a||'/one-1.jpg'); r := r||E'\n13 both steps, a photo: ok (want ok)';
  select public.my_data() into j; r := r||E'\n14 own data says since when: '||(j ->> 'second_step_since' is not null)::text||' (want true)';
  select public.second_step_enforced()::text into t; r := r||E'\n15 the app is told: '||t||' (want true)';
  begin perform 1 from auth.mfa_factors; r := r||E'\n16 the keys of the codes, read directly: ALLOWED (want blocked)'; exception when others then r := r||E'\n16 the keys of the codes, read directly: blocked (want blocked)'; end;
  execute 'reset role';
  -- Ben never turned it on.
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated','aal','aal1')::text, true); execute 'set local role authenticated';
  select count(*) into n from public.profiles where id=b; r := r||E'\n17 no second step, own profile: '||n||' (want 1)';
  begin perform public.at_the_door(); r := r||E'\n18 no second step, the door: open (want open)'; exception when others then r := r||E'\n18 no second step, the door: shut (want open)'; end;
  execute 'reset role';
  -- Ben signs a lost phone out from this one: its key would run on for an hour.
  insert into auth.sessions (id, user_id, created_at, updated_at) values (here, b, now(), now());
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated','aal','aal1','session_id',here)::text, true); execute 'set local role authenticated';
  begin perform public.at_the_door(); r := r||E'\n23 signed in, the door: open (want open)'; exception when others then r := r||E'\n23 signed in, the door: shut (want open)'; end;
  execute 'reset role'; delete from auth.sessions where id = here; execute 'set local role authenticated';
  begin perform public.at_the_door(); r := r||E'\n24 signed out elsewhere, the door: open (want shut)'; exception when sqlstate 'PT401' then r := r||E'\n24 signed out elsewhere, the door: shut (want shut)'; end;
  select count(*) into n from public.profiles where id=b; r := r||E'\n25 signed out elsewhere, own profile: '||n||' (want 0)';
  execute 'reset role';
  -- No account: the places search stays open.
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  begin perform public.at_the_door(); r := r||E'\n19 no account, the door: open (want open)'; exception when others then r := r||E'\n19 no account, the door: shut (want open)'; end;
  begin perform public.second_step_enforced(); r := r||E'\n20 no account, asks whether it is there: ALLOWED (want blocked)'; exception when others then r := r||E'\n20 no account, asks whether it is there: blocked (want blocked)'; end;
  execute 'reset role';
  select count(*) into n from pg_class c join pg_namespace s on s.oid = c.relnamespace where s.nspname = 'public' and c.relkind in ('r','p')
    and not (c.relrowsecurity and exists (select 1 from pg_policy p where p.polrelid = c.oid and p.polname = 'second_step' and not p.polpermissive)); r := r||E'\n21 tables without the rule: '||n||' (want 0)';
  select count(*) into n from pg_db_role_setting d join pg_roles o on o.oid = d.setrole where o.rolname = 'authenticator' and array_to_string(d.setconfig, ',') like '%pgrst.db_pre_request=public.at_the_door%'; r := r||E'\n22 the door is asked at every question: '||n||' (want 1)';
  -- Half way in, as the sign-in server writes it: Ana's own phone has both steps, one sign-in has just begun, one has stood for eleven minutes.
  insert into auth.sessions (id, user_id, created_at, updated_at, aal) values (own, a, now() - interval '2 days', now(), 'aal2'), (fresh, a, now(), now(), 'aal1'), (stale, a, now() - interval '11 minutes', now(), 'aal1'), (bens, b, now() - interval '2 days', now(), 'aal1');
  perform private.half_done();
  select string_agg(x.name, ', ' order by x.name) into t from (values (own,'both steps'), (fresh,'just begun'), (stale,'eleven minutes'), (bens,'no second step')) x(id, name) join auth.sessions s on s.id = x.id; r := r||E'\n26 still signed in: '||coalesce(t,'nobody')||' (want both steps, just begun, no second step)';
  select count(*) into n from private.second_seen x where x.user_id = a; r := r||E'\n32 when both steps were last used is kept: '||n||' (want 1)';
  -- Ten questions without a right answer. One that ran out is deleted by the sign-in server, and counts all the same.
  for i in 1..10 loop insert into auth.mfa_challenges (id, factor_id, created_at, ip_address) select gen_random_uuid(), f.id, now(), '127.0.0.1' from auth.mfa_factors f where f.user_id = a; end loop;
  begin update auth.sessions set aal = 'aal2', factor_id = (select f.id from auth.mfa_factors f where f.user_id = a) where id = fresh; r := r||E'\n31 the right code after ten questions, before the job looks: ALLOWED (want blocked)'; exception when others then r := r||E'\n31 the right code after ten questions, before the job looks: '||case when sqlerrm = 'too many second codes' then 'blocked' else sqlerrm end||' (want blocked)'; end;
  perform private.half_done(); delete from auth.mfa_challenges c using auth.mfa_factors f where f.id = c.factor_id and f.user_id = a; perform private.half_done();
  select string_agg(x.name, ', ' order by x.name) into t from (values (own,'both steps'), (fresh,'just begun'), (bens,'no second step')) x(id, name) join auth.sessions s on s.id = x.id; r := r||E'\n27 after ten wrong codes, still signed in: '||coalesce(t,'nobody')||' (want both steps, no second step)';
  begin insert into auth.sessions (id, user_id, created_at, updated_at, aal) values (gen_random_uuid(), a, now(), now(), 'aal1'); r := r||E'\n28 one more that day: ALLOWED (want blocked)'; exception when others then r := r||E'\n28 one more that day: blocked (want blocked)'; end;
  begin insert into auth.sessions (id, user_id, created_at, updated_at, aal) values (gen_random_uuid(), b, now(), now(), 'aal1'); r := r||E'\n29 Ben signs in meanwhile: ok (want ok)'; exception when others then r := r||E'\n29 Ben signs in meanwhile: '||sqlerrm||' (want ok)'; end;
  -- A right code forgives them.
  insert into auth.mfa_challenges (id, factor_id, created_at, verified_at, ip_address) select gen_random_uuid(), f.id, now(), now(), '127.0.0.1' from auth.mfa_factors f where f.user_id = a;
  perform private.half_done();
  begin insert into auth.sessions (id, user_id, created_at, updated_at, aal) values (gen_random_uuid(), a, now(), now(), 'aal1'); r := r||E'\n30 after a right one: ok (want ok)'; exception when others then r := r||E'\n30 after a right one: '||sqlerrm||' (want ok)'; end;
  begin update auth.sessions set aal = 'aal2', factor_id = (select f.id from auth.mfa_factors f where f.user_id = a) where user_id = a and aal = 'aal1'; get diagnostics n = row_count; r := r||E'\n33 and with its second code: '||n||' let through (want 1 let through)'; exception when others then r := r||E'\n33 and with its second code: '||sqlerrm||' (want 1 let through)'; end;
  raise exception 'RESULTS (all rolled back)%', r;
end $$;
