-- Attack test 9: what friends show each other. Ana shows something; Ben is her friend; Cy is her friend too, does not know Ben and does not want to be
-- found; Dee is a stranger. Everything is rolled back by the exception at the end: each line has to end as it says in "(want ...)".
do $$
declare a uuid := gen_random_uuid(); b uuid := gen_random_uuid(); c uuid := gen_random_uuid(); d uuid := gen_random_uuid(); p uuid := gen_random_uuid(); one uuid; two uuid; bens uuid := gen_random_uuid(); cys uuid := gen_random_uuid(); anas uuid := gen_random_uuid(); m uuid := gen_random_uuid(); r text := ''; n int; k int; t text; j jsonb; x jsonb; i int; today text := current_date::text;
begin
  insert into auth.users (id, email, aud, role) values (a,'zz_a@example.test','authenticated','authenticated'), (b,'zz_b@example.test','authenticated','authenticated'), (c,'zz_c@example.test','authenticated','authenticated'), (d,'zz_d@example.test','authenticated','authenticated');
  insert into public.profiles (id, handle, name, findable) values (a,'zz_test_a','Ana',true), (b,'zz_test_b','Ben',true), (c,'zz_test_c','Cy',false), (d,'zz_test_d','Dee',true);
  insert into public.friendships (requester, addressee, status) values (a,b,'accepted'), (c,a,'accepted');
  insert into public.plans (id, owner, place_ref, place_name, place_lat, place_lon, starts_at) values (p,a,'x','Peak',37,-122,now()+interval '1 day');
  insert into public.plan_members (plan_id, user_id, rsvp) values (p,b,'invited');

  -- Ana shows a hike. A changed app sends a position with it.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true); execute 'set local role authenticated';
  begin perform 1 from public.posts; r := r||E'\n01 the table read by hand: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n01 the table read by hand: blocked (want blocked)'; end;
  begin insert into public.posts (author, mark, kind, sport, metres, day) values (a,m,'outing','hike',9000,current_date); r := r||E'\n02 written by hand: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n02 written by hand: blocked (want blocked)'; end;
  begin
    j := public.share_post(jsonb_build_object('mark',m,'kind','outing','sport','hike','metres',9412.6,'seconds',9900,'climb',612,'place','East Peak','day',today,'words','  Fog below us.  ','lat',37.9293,'lon',-122.5776,'route','[[37.9293,-122.5776]]'::jsonb,'heart',142,'author',b,'created_at','2030-01-01'));
    one := (j ->> 'id')::uuid; r := r||E'\n03 Ana shows a hike: '||coalesce(j ->> 'metres','nothing')||' '||coalesce(j ->> 'words','no words')||' '||coalesce(j #>> '{author,name}','nobody')||' (want 9413 Fog below us. Ana)';
  exception when others then r := r||E'\n03 Ana shows a hike: '||sqlerrm||' (want 9413 Fog below us. Ana)'; end;
  begin j := public.share_post(jsonb_build_object('mark',m,'kind','outing','sport','hike','metres',1,'day',today)); r := r||E'\n04 the same hike again is the same post: '||((j ->> 'id')::uuid = one and j ->> 'metres' = '9413')::text||' (want true)'; exception when others then r := r||E'\n04 the same hike again is the same post: '||sqlerrm||' (want true)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','outing','sport','hike','metres',9000,'place','37.9293, -122.5776','day',today)); r := r||E'\n06 a position in place of a name: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n06 a position in place of a name: blocked (want blocked)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','outing','metres',9000,'day',today)); r := r||E'\n07 an outing without a sport: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n07 an outing without a sport: blocked (want blocked)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','secret','day',today)); r := r||E'\n08 a kind that is none: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n08 a kind that is none: blocked (want blocked)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','streak','count',7,'day',today,'words','kys')); r := r||E'\n09 a threat in the sentence: ALLOWED (want blocked)'; exception when others then r := r||E'\n09 a threat in the sentence: '||case when sqlerrm = 'not allowed here' then 'blocked' else sqlerrm end||' (want blocked)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','streak','count',7,'day',today,'words',repeat('a',141))); r := r||E'\n10 141 letters: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n10 141 letters: blocked (want blocked)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','streak','count',7,'day','2031-01-01')); r := r||E'\n11 a day that has not been: ALLOWED (want blocked)'; exception when others then r := r||E'\n11 a day that has not been: '||case when sqlerrm = 'no such day' then 'blocked' else sqlerrm end||' (want blocked)'; end;
  begin perform public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','streak','count',7,'day',today,'words',repeat('a',5000))); r := r||E'\n12 a very long one: ALLOWED (want blocked)'; exception when others then r := r||E'\n12 a very long one: blocked (want blocked)'; end;
  execute 'reset role';
  select (to_jsonb(q) - 'id' - 'mark' - 'author' - 'created_at')::text || case when q.author = a and q.created_at = now() then '' else ' 2030' end into t from public.posts q where q.id = one;
  r := r||E'\n05 what is kept of the position, the heart rate, the wrong author and the wrong time: '||case when t like '%37.9%' or t like '%122.5%' or t like '%142%' or t like '%2030%' then t else 'nothing' end||' (want nothing)';

  -- Ben: a heart, another sign, comments.
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true); execute 'set local role authenticated';
  j := public.friends_feed(); r := r||E'\n13 Ben sees it: '||jsonb_array_length(j -> 'posts')||' '||coalesce(j #>> '{posts,0,place}','nothing')||', its number '||coalesce(j #>> '{posts,0,mark}','hidden')||' (want 1 East Peak, its number hidden)';
  perform public.react_to_post(one,'heart'); j := public.react_to_post(one,'peak'); r := r||E'\n14 a heart and then a mountain: '||coalesce(j ->> 'signs','none')||' '||coalesce(j ->> 'mine','none')||' (want {"peak": 1} peak)';
  begin perform public.react_to_post(one,'thumb'); r := r||E'\n15 a sign that is none: ALLOWED (want blocked)'; exception when check_violation then r := r||E'\n15 a sign that is none: blocked (want blocked)'; end;
  j := public.comment_on_post(one,bens,E'  What a morning \n'); perform public.comment_on_post(one,bens,'What a morning'); j := public.one_post(one) || jsonb_build_object('first',j);
  r := r||E'\n16 a comment sent twice stands once: '||jsonb_array_length(j -> 'comments')||' ['||coalesce(j #>> '{first,text}','nothing')||'] (want 1 [What a morning])';
  begin perform public.comment_on_post(one,gen_random_uuid(),repeat('a',301)); r := r||E'\n17 301 letters: ALLOWED (want blocked)'; exception when others then r := r||E'\n17 301 letters: blocked (want blocked)'; end;
  begin perform public.comment_on_post(one,gen_random_uuid(),E' \n '); r := r||E'\n18 an empty comment: ALLOWED (want blocked)'; exception when others then r := r||E'\n18 an empty comment: blocked (want blocked)'; end;
  begin perform public.comment_on_post(one,gen_random_uuid(),'kill yourself'); r := r||E'\n19 a threat: ALLOWED (want blocked)'; exception when others then r := r||E'\n19 a threat: '||case when sqlerrm = 'not allowed here' then 'blocked' else sqlerrm end||' (want blocked)'; end;
  perform public.take_back_post(one); j := public.one_post(one); r := r||E'\n20 Ben takes Ana''s post back: '||case when jsonb_typeof(j -> 'post') = 'object' then 'still there' else 'GONE' end||' (want still there)';
  begin insert into public.post_comments (id, post_id, author, body) values (gen_random_uuid(),one,a,'as Ana'); r := r||E'\n21 a comment in Ana''s name: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n21 a comment in Ana''s name: blocked (want blocked)'; end;
  begin update public.plan_members set updated_at = now()+interval '9 years' where plan_id=p and user_id=b; r := r||E'\n22 a time of one''s own on an answer: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n22 a time of one''s own on an answer: blocked (want blocked)'; end;
  j := public.my_notices(); r := r||E'\n23 what is new for Ben: '||coalesce(j #>> '{notices,0,kind}','nothing')||' '||coalesce(j #>> '{notices,0,person,name}','nobody')||' '||coalesce(j #>> '{notices,0,plan,place}','nowhere')||' (want invite Ana Peak)';
  update public.plan_members set rsvp='in' where plan_id=p and user_id=b;
  execute 'reset role';

  -- Cy comments. Ben does not know him, and Cy does not want to be found.
  perform set_config('request.jwt.claims', json_build_object('sub',c,'role','authenticated')::text, true); execute 'set local role authenticated';
  perform public.comment_on_post(one,cys,'Next time with me'); perform public.react_to_post(one,'heart');
  begin perform public.comment_on_post(one,bens,'mine now'); r := r||E'\n24 the number of Ben''s comment: ALLOWED (want blocked)'; exception when others then r := r||E'\n24 the number of Ben''s comment: blocked (want blocked)'; end;
  perform public.delete_comment(bens); select jsonb_array_length(public.one_post(one) -> 'comments') into n; r := r||E'\n25 Cy deletes Ben''s comment, comments left: '||n||' (want 2)';
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true); execute 'set local role authenticated';
  select string_agg(coalesce(e #>> '{author,name}','(no name)')||coalesce(e #>> '{author,handle}',''),' ' order by e ->> 'text') into t from jsonb_array_elements(public.one_post(one) -> 'comments') e; r := r||E'\n26 Ben reads who wrote: '||coalesce(t,'nobody')||' (want (no name) Benzz_test_b)';
  execute 'reset role';

  -- Dee, a stranger who has the numbers.
  perform set_config('request.jwt.claims', json_build_object('sub',d,'role','authenticated')::text, true); execute 'set local role authenticated';
  select jsonb_array_length(public.friends_feed() -> 'posts') into n; r := r||E'\n27 a stranger''s page: '||n||' (want 0)';
  j := public.one_post(one); r := r||E'\n28 a stranger opens it: '||coalesce(j::text,'nothing')||' (want nothing)';
  begin perform public.react_to_post(one,'heart'); r := r||E'\n29 a stranger''s heart: ALLOWED (want blocked)'; exception when others then r := r||E'\n29 a stranger''s heart: blocked (want blocked)'; end;
  begin perform public.comment_on_post(one,gen_random_uuid(),'hello'); r := r||E'\n30 a stranger''s comment: ALLOWED (want blocked)'; exception when others then r := r||E'\n30 a stranger''s comment: blocked (want blocked)'; end;
  begin insert into public.reports (reporter, post_id, reason) values (d,one,'curious'); r := r||E'\n31 a stranger''s report as a way to read it: ALLOWED (want blocked)'; exception when others then r := r||E'\n31 a stranger''s report as a way to read it: '||case when sqlerrm = 'post not found' then 'blocked' else sqlerrm end||' (want blocked)'; end;
  perform public.delete_comment(cys);
  begin perform private.post_json(one,a); r := r||E'\n32 the inner functions: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n32 the inner functions: blocked (want blocked)'; end;
  execute 'reset role';

  -- Ana: what is new, seen until, and never into the future.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true); execute 'set local role authenticated';
  j := public.my_notices(); select string_agg(e ->> 'kind',' ' order by e ->> 'kind'), count(*) filter (where (e ->> 'new')::boolean) into t, n from jsonb_array_elements(j -> 'notices') e; r := r||E'\n33 what is new for Ana: '||coalesce(t,'nothing')||', new '||n||' (want coming comment comment heart heart, new 5)';
  perform public.saw_notices(now()+interval '9 years'); execute 'reset role';
  select (s.until <= now())::text into t from private.notices_seen s where s.user_id=a; r := r||E'\n34 seen into the future: '||case when t = 'true' then 'only until now' else 'ALLOWED' end||' (want only until now)';
  update public.post_comments set created_at = now()+interval '1 minute' where id=cys; execute 'set local role authenticated';
  select count(*) into n from jsonb_array_elements(public.my_notices() -> 'notices') e where (e ->> 'new')::boolean; r := r||E'\n35 new after she looked: '||n||' (want 1)';
  perform public.saw_notices(now()-interval '1 year'); select count(*) into n from jsonb_array_elements(public.my_notices() -> 'notices') e where (e ->> 'new')::boolean; r := r||E'\n36 seen backwards changes nothing: '||n||' (want 1)';
  perform public.comment_on_post(one,anas,'Yes, come along'); perform public.delete_comment(cys); select jsonb_array_length(public.one_post(one) -> 'comments') into n; r := r||E'\n37 Ana takes Cy''s comment off her own post, left: '||n||' (want 2)';
  -- Ten a day: one is there, the ones above were refused and not counted.
  begin for i in 1..10 loop j := public.share_post(jsonb_build_object('mark',gen_random_uuid(),'kind','streak','count',i,'day',today)); two := (j ->> 'id')::uuid; perform public.take_back_post(two); end loop; r := r||E'\n38 an eleventh in a day, each taken back: ALLOWED (want stopped)'; exception when others then r := r||E'\n38 an eleventh in a day, each taken back: '||case when sqlerrm = 'enough for today' then 'stopped' else sqlerrm end||' (want stopped)'; end;
  j := public.my_data(); r := r||E'\n39 the copy of her data: '||jsonb_array_length(j -> 'shared_with_friends')||' '||jsonb_array_length(j -> 'comments_you_wrote')||' '||jsonb_array_length(j -> 'reactions_you_gave')||' (want 1 1 0)';
  execute 'reset role';

  -- Pages: 25 more of Ana's, some at the very same moment. Every one is seen once.
  insert into public.posts (author, mark, kind, amount, day, created_at) select a, gen_random_uuid(), 'streak', g, current_date, now() - (g / 3) * interval '1 hour' from generate_series(1,25) g;
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true); execute 'set local role authenticated';
  x := '[]'; t := null; k := 0; loop j := public.friends_feed(t,7); x := x || (select coalesce(jsonb_agg(e -> 'id'),'[]') from jsonb_array_elements(j -> 'posts') e); t := j ->> 'next'; k := k+1; exit when t is null or k > 9; end loop;
  select count(distinct e) into n from jsonb_array_elements(x) e; r := r||E'\n40 26 posts in pages of 7: '||k||' pages, '||jsonb_array_length(x)||' shown, '||n||' different (want 4 pages, 26 shown, 26 different)';
  begin perform public.friends_feed('nonsense'); r := r||E'\n41 a made-up page: ALLOWED (want blocked)'; exception when others then r := r||E'\n41 a made-up page: blocked (want blocked)'; end;
  j := public.my_notices(); select count(*) into n from jsonb_array_elements(j -> 'notices') e where e ->> 'kind' = 'comment'; r := r||E'\n42 Ana answered under a post Ben commented on (same moment, so not after him): '||n||' (want 0)';
  -- Ben reports what he sees.
  insert into public.reports (reporter, post_id, reason) values (b,one,'their sentence'); insert into public.reports (reporter, comment_id, reason) values (b,anas,'their comment');
  begin insert into public.reports (reporter, post_id, comment_id, reason) values (b,one,anas,'both'); r := r||E'\n43 two things in one report: ALLOWED (want blocked)'; exception when others then r := r||E'\n43 two things in one report: blocked (want blocked)'; end;
  begin insert into public.reports (reporter, post_id, reason, body_copy) values (b,one,'made up','I hate you'); r := r||E'\n44 a made-up copy: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n44 a made-up copy: blocked (want blocked)'; end;
  execute 'reset role';
  update public.post_comments set created_at = created_at + interval '1 minute' where id=anas; execute 'set local role authenticated';
  j := public.my_notices(); select string_agg(e ->> 'text',',') into t from jsonb_array_elements(j -> 'notices') e where e ->> 'kind' = 'comment'; r := r||E'\n45 Ana''s answer after his comment: '||coalesce(t,'nothing')||' (want Yes, come along)';
  execute 'reset role';

  -- Cy blocks Ben, whom he only meets under Ana's post: neither shown nor counted, both ways.
  insert into public.post_comments (id, post_id, author, body) values (cys,one,c,'Again');
  perform set_config('request.jwt.claims', json_build_object('sub',c,'role','authenticated')::text, true); execute 'set local role authenticated';
  insert into public.blocks (blocker, blocked) values (c,b); j := public.one_post(one); r := r||E'\n46 Cy after the block: '||jsonb_array_length(j -> 'comments')||' comments, says '||coalesce(j #>> '{post,comments}','?')||', signs '||coalesce(j #>> '{post,signs}','none')||' (want 2 comments, says 2, signs {"heart": 1})';
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',b,'role','authenticated')::text, true); execute 'set local role authenticated';
  j := public.one_post(one); r := r||E'\n47 Ben after the block: '||jsonb_array_length(j -> 'comments')||' comments, '||jsonb_array_length(j -> 'people')||' people (want 2 comments, 1 people)';
  -- Ben ends the friendship with Ana.
  delete from public.friendships where requester=a and addressee=b; select jsonb_array_length(public.friends_feed() -> 'posts') into n; r := r||E'\n48 Ana''s posts on Ben''s page afterwards: '||n||' (want 0)';
  j := public.one_post(one); r := r||E'\n49 and by its number: '||coalesce(j::text,'nothing')||' (want nothing)';
  execute 'reset role';
  select (select count(*) from public.post_comments q where q.post_id=one and q.author=b) + (select count(*) from public.post_reactions q where q.post_id=one and q.user_id=b) into n; r := r||E'\n50 what Ben left under it: '||n||' (want 0)';

  -- Ana takes the post back, then her account goes.
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true); execute 'set local role authenticated';
  perform public.take_back_post(one); execute 'reset role';
  select (select count(*) from public.posts q where q.id=one) + (select count(*) from public.post_comments q where q.post_id=one) + (select count(*) from public.post_reactions q where q.post_id=one) into n; r := r||E'\n51 taken back, what is left of it: '||n||' (want 0)';
  select count(*), string_agg(q.body_copy,' | ' order by q.reason) into n, t from public.reports q where q.reporter=b and q.target_user=a; r := r||E'\n52 the reports keep the words: '||n||' '||(t like 'Yes, come along | %Fog below us.%')::text||' (want 2 true)';
  execute 'set local role authenticated'; begin perform public.delete_account(); r := r||E'\n53 Ana deletes her account: ok (want ok)'; exception when others then r := r||E'\n53 Ana deletes her account: '||sqlerrm||' (want ok)'; end; execute 'reset role';
  select (select count(*) from public.posts q where q.author=a) + (select count(*) from private.feed_ledger q where q.user_id=a) + (select count(*) from private.notices_seen q where q.user_id=a) into n; r := r||E'\n54 what is left of her here: '||n||' (want 0)';

  -- Nobody signed in.
  perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
  begin perform public.friends_feed(); r := r||E'\n55 the page without an account: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n55 the page without an account: blocked (want blocked)'; end;
  begin perform public.share_post('{}'); r := r||E'\n56 showing something without an account: ALLOWED (want blocked)'; exception when insufficient_privilege then r := r||E'\n56 showing something without an account: blocked (want blocked)'; end;
  execute 'reset role';
  select count(*) into n from pg_proc f join pg_namespace s on s.oid = f.pronamespace where s.nspname in ('public','private') and f.proname in ('share_post','take_back_post','friends_feed','one_post','react_to_post','comment_on_post','delete_comment','my_notices','saw_notices','friends_of','sees_post','person_for','post_json','comment_json','pace','on_friends_no_more','answered_now') and (not f.prosecdef or f.proconfig is null or not ('search_path=""' = any (f.proconfig))); r := r||E'\n57 functions here without a fixed search path: '||n||' (want 0)';
  raise exception 'RESULTS (all rolled back)%', r;
end $$;
