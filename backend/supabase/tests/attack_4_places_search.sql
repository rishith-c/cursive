-- Attack test 4: the places database can only be reached through search_places() and get_places(), with or
-- without an account, inside the caps. Test places sit in the mid-Pacific with invented names, so real data cannot change the
-- answers. Run after every migration. Nothing persists: the script ends by raising RESULTS, which rolls everything
-- back. Every line must match its "(want ...)". Line 02 is for reading only. 30 lines, 29 checks.
do $$
declare a uuid := gen_random_uuid(); n int; r text := ''; t text; k int := 0;
begin
  insert into auth.users (id, email) values (a,'a@test.example');
  insert into public.profiles (id, handle, name) values (a,'searcher_a','A');
  insert into public.places (id, kind, name, lat, lon, ele_m, region, tags, photo_file, sitelinks) values
    ('t:1','peak','Mount Quillabrix',0.0035,-140.0035,784,'T-1','{}','Vex.jpg',30),
    ('t:2','peak','East Vexlor Peak',0.0090,-139.9821,785,'T-1','{}',null,null),
    ('t:3','peak','Little Vexlor Knob',0.0100,-139.9800,300,'T-1','{}',null,null),
    ('t:4','view','Vexlor Point',-0.0060,-140.0060,560,'T-1','{}',null,null),
    ('t:5','waterfall','Vexlor Falls',0.0170,-140.0350,null,'T-1','{"height":"30 m"}',null,2),
    ('t:6','peak','Vexlor High Peak',0.0500,-140.0500,4421,'T-1','{}','High.jpg',80),
    ('t:7','beach','Zq7% Vexlor Beach',-0.0200,-140.0400,null,'T-1','{}',null,null),
    ('t:8','hot_spring','Vexlor Hot Spring',0.0300,-139.9700,null,'T-1','{}','Spring.jpg',null),
    ('t:9','peak','Farvex Peak',4.0000,-140.0000,100,'T-1','{}',null,null),
    ('t:10','peak','Brindlemoor',6.0000,-140.0000,81,'T-1','{}',null,null),
    ('t:11','waterfall','Brindlemoor',6.0010,-140.0000,null,'T-1','{}',null,null);
  update public.places set alt_names = 'old quillabrix dome | zentar peak' where id = 't:1';
  select private.score_places('T-1') into n; r := r || E'\n01 scored rows: '||n||' (want 11)';
  select string_agg(id||' q='||round(quality::numeric,2)||' iso='||coalesce(round(isolation_km::numeric,1)::text,'-')||' known='||known::text, '; ' order by id) into t from public.places where region='T-1';
  r := r || E'\n02 scores: '||coalesce(t,'NULL');
  select (quality < 0.40)::text into t from public.places where id = 't:10';
  r := r || E'\n23 a low bump with no peaks around scores under 0.40: '||t||' (want true)';
  begin perform set_config('request.jwt.claims', '{"role":"anon"}', true); execute 'set local role anon';
    select count(*) into n from public.search_places(null, 0, -140, 20); r := r || E'\n03 search with no account: '||n||' places (want 8)';
  exception when others then r := r || E'\n03 search with no account: '||sqlerrm||' (want 8)'; end;
  execute 'set local role anon';
  select count(*) into n from public.get_places(array['t:1','t:6']); r := r || E'\n27 get_places with no account: '||n||' (want 2)';
  begin select count(*) into n from public.places; r := r || E'\n28 no account reads the table directly: '||n||' rows (want blocked)';
  exception when others then r := r || E'\n28 no account reads the table directly: blocked (want blocked)'; end;
  begin select count(*) into n from public.profiles; r := r || E'\n29 no account reads people: '||n||' rows (want blocked)';
  exception when others then r := r || E'\n29 no account reads people: blocked (want blocked)'; end;
  begin perform set_config('request.headers', '{"cf-connecting-ip":"203.0.113.9"}', true);
    loop k := k + 1; exit when k > 310; perform * from public.search_places(null, 0, -140, 1); end loop; r := r || E'\n30 310 calls a minute from one address: ALLOWED (want stopped)';
  exception when others then r := r || E'\n30 flood from one address stopped by "'||sqlerrm||'" at call '||k||' (want slow down, 301)'; end;
  k := 0; perform set_config('request.headers', '', true);
  execute 'reset role';
  perform set_config('request.jwt.claims', json_build_object('sub',a,'role','authenticated')::text, true);
  execute 'set local role authenticated';
  begin select count(*) into n from public.places; r := r || E'\n04 read the table directly: '||n||' rows (want blocked)';
  exception when others then r := r || E'\n04 read the table directly: blocked (want blocked)'; end;
  begin insert into public.places (id,kind,name,lat,lon) values ('t:x','peak','Fake',1,1); r := r || E'\n05 add a place directly: ALLOWED (want blocked)';
  exception when others then r := r || E'\n05 add a place directly: blocked (want blocked)'; end;
  select (array_agg(name order by score desc))[1] into t from public.search_places('quillabirx', 0, -140);
  r := r || E'\n06 misspelled "quillabirx": top = '||coalesce(t,'nothing')||' (want Mount Quillabrix)';
  select count(*) into n from public.search_places(null, 0, -140, 20);
  r := r || E'\n07 no words, 20 km: '||n||' places (want 8)';
  select string_agg(name, ', ' order by name) into t from public.search_places(null, 0, -140, 20, array['waterfall','view']);
  r := r || E'\n08 kinds waterfall and view: '||coalesce(t,'nothing')||' (want Vexlor Falls, Vexlor Point)';
  select (array_agg(name order by score desc))[1] into t from public.search_places('vexlor', 0, -140, 20, null, false);
  r := r || E'\n09 "vexlor": top = '||coalesce(t,'nothing')||' (want Vexlor High Peak)';
  select (array_agg(name||', known '||known::text order by score desc))[1] into t from public.search_places('vexlor', 0, -140, 20, null, true);
  r := r || E'\n10 "vexlor", hidden first: top = '||coalesce(t,'nothing')||' (want a place with known false)';
  select count(*) into n from public.search_places(null, 0, -140, 20, null, false, true);
  r := r || E'\n11 photo only: '||n||' (want 3)';
  select count(*) into n from public.search_places('%', 0, -140); r := r || E'\n12 only a wildcard, with a position, falls back to nearby: '||n||' (want 8)';
  begin perform * from public.search_places('%'); r := r || E'\n13 only a wildcard, no position: ALLOWED (want refused)';
  exception when others then r := r || E'\n13 only a wildcard, no position: refused (want refused)'; end;
  select count(*) into n from public.search_places('zq7%', 0, -140); r := r || E'\n14 "zq7%" is read as text and finds the one beach: '||n||' (want 1)';
  select count(*) into n from public.search_places(null, 0, -140, 99999, null, false, false, 5000); r := r || E'\n15 radius 99999 km and limit 5000 are capped at 500 km and 30 rows: '||n||' (want 9)';
  select count(*) into n from public.search_places(null, 0, -140, 400); r := r || E'\n16 400 km leaves out the place 445 km away: '||n||' (want 8)';
  select count(*) into n from public.get_places(array['t:1','t:6','nope']); r := r || E'\n17 get_places by id: '||n||' (want 2)';
  select count(*) into n from public.get_places((select array_agg('t:1'::text) from generate_series(1,60)) || array['t:6']); r := r || E'\n18 get_places ignores ids past 50: '||n||' (want 1)';
  begin perform * from public.search_places(null, 137.92, -140); r := r || E'\n19 impossible position: ALLOWED (want refused)';
  exception when others then r := r || E'\n19 impossible position: refused (want refused)'; end;
  select count(*) into n from public.search_places('mount', 0, -140, 20); r := r || E'\n21 a common word alone stays inside the radius: '||n||' (want 1)';
  select (array_agg(name order by score desc))[1] into t from public.search_places('mt quillabirx');
  r := r || E'\n22 "mt" is read as mount, no position: top = '||coalesce(t,'nothing')||' (want Mount Quillabrix)';
  select (array_agg(name order by score desc))[1] into t from public.search_places('zentar peak');
  r := r || E'\n24 another name of the place: top = '||coalesce(t,'nothing')||' (want Mount Quillabrix)';
  select (array_agg(kind order by score desc))[1] into t from public.search_places('mt brindlemoor');
  r := r || E'\n25 "mt" asks for a peak: top kind = '||coalesce(t,'nothing')||' (want peak)';
  select (array_agg(kind order by score desc))[1] into t from public.search_places('brindlemoor waterfal');
  r := r || E'\n26 "waterfal" is read as waterfall: top kind = '||coalesce(t,'nothing')||' (want waterfall)';
  begin loop k := k + 1; exit when k > 70; perform * from public.search_places('vexlor'); end loop; r := r || E'\n20 70 more calls in a minute: ALLOWED (want stopped)';
  exception when others then r := r || E'\n20 flood stopped by "'||sqlerrm||'" before 70 more calls: '||(k < 70)::text||' (want slow down, true)'; end;
  execute 'reset role';
  raise exception 'RESULTS (all rolled back)%', r;
end $$;
