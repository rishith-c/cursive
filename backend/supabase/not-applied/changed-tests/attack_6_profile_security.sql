-- Profiles and security: two people and a stranger. Everything is rolled back by the exception at the end.
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); sa uuid := gen_random_uuid(); sb uuid := gen_random_uuid(); sa2 uuid := gen_random_uuid(); r text := ''; n int; j jsonb; t text;
begin
  insert into auth.users (id, email, aud, role) values (a,'zz_a@example.test','authenticated','authenticated'), (b,'zz_b@example.test','authenticated','authenticated');
  insert into auth.sessions (id, user_id, created_at, updated_at, user_agent) values (sa,a,now(),now(),'iPhone, iOS 27'), (sa2,a,now(),now(),'old phone'), (sb,b,now(),now(),'B phone');
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated','session_id',sa)::text, true); execute 'set local role authenticated';
  insert into public.profiles (id, handle, name) values (a,'zz_test_a','Ana');
  begin update public.profiles set avatar_path = b||'/x.jpg' where id=a; r := r||E'\n01 photo in another folder: ALLOWED (want blocked)'; exception when others then r := r||E'\n01 photo in another folder: blocked (want blocked)'; end;
  begin update public.profiles set avatar_path = a||'/../'||b||'/x.jpg' where id=a; r := r||E'\n02 photo path tricks: ALLOWED (want blocked)'; exception when others then r := r||E'\n02 photo path tricks: blocked (want blocked)'; end;
  update public.profiles set avatar_path = a||'/one-1.jpg', findable=false where id=a; get diagnostics n = row_count; r := r||E'\n03 own photo and hidden: '||n||' (want 1)';
  select count(*), count(*) filter (where s.this) into n, t from public.my_sessions() s; r := r||E'\n04 A sees own sessions: '||n||' this '||t||' (want 2 this 1)';
  select public.end_session(sb)::text into t; r := r||E'\n05 A ends B''s session: '||t||' (want false)';
  select public.end_session(sa2)::text into t; r := r||E'\n06 A ends own old session: '||t||' (want true)';
  begin insert into storage.objects (bucket_id, name) values ('avatars', b||'/x.jpg'); r := r||E'\n07 upload into B''s folder: ALLOWED (want blocked)'; exception when others then r := r||E'\n07 upload into B''s folder: blocked (want blocked)'; end;
  insert into storage.objects (bucket_id, name) values ('avatars', a||'/one-1.jpg'); r := r||E'\n08 upload into own folder: ok (want ok)';
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated','session_id',sb)::text, true); execute 'set local role authenticated';
  insert into public.profiles (id, handle, name) values (b,'zz_test_b','Ben');
  select jsonb_array_length(public.find_profile('zz_test_a')) into n; r := r||E'\n09 stranger finds hidden A: '||n||' (want 0)';
  select count(*) into n from storage.objects where name like a||'/%'; r := r||E'\n10 stranger sees A''s photo: '||n||' (want 0)';
  update public.profiles set findable=true where id=a; get diagnostics n = row_count; r := r||E'\n11 B edits A: '||n||' (want 0)';
  select public.my_data() into j; r := r||E'\n12 B''s data has A''s email: '||(j::text like '%zz_a@%')::text||' (want false), own: '||(j::text like '%zz_b@%')::text||' (want true)';
  insert into public.blocks (blocker, blocked) values (b,a);
  select string_agg(x.handle||x.name,',') into t from public.my_blocks() x; r := r||E'\n13 B''s blocked list, A unknown to B: '||coalesce(t,'')||' (want Someone)';
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated','session_id',sa)::text, true); execute 'set local role authenticated';
  select count(*) into n from public.my_blocks(); r := r||E'\n14 A learns who blocked: '||n||' (want 0)';
  begin perform 1 from auth.sessions; r := r||E'\n15 sessions table direct: ALLOWED (want blocked)'; exception when others then r := r||E'\n15 sessions table direct: blocked (want blocked)'; end;
  execute 'reset role';
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  begin perform public.my_data(); r := r||E'\n16 no account, my_data: ALLOWED (want blocked)'; exception when others then r := r||E'\n16 no account, my_data: blocked (want blocked)'; end;
  begin perform public.my_sessions(); r := r||E'\n17 no account, my_sessions: ALLOWED (want blocked)'; exception when others then r := r||E'\n17 no account, my_sessions: blocked (want blocked)'; end;
  execute 'reset role';
  raise exception 'RESULTS (all rolled back)%', r;
end $$;
