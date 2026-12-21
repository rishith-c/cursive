-- Finding a place needs no account. Apple asks that an app work without a login where it can (guideline 5.1.1), and a
-- first search behind a sign-up wall loses the person. Only these two read-only functions open up: the places are public
-- map facts. The table itself, and everything about people, stays closed.
alter table private.search_calls add column caller text;
update private.search_calls set caller = user_id::text;
alter table private.search_calls alter column caller set not null;
alter table private.search_calls drop column user_id;   -- its index goes with it
create index search_calls_caller_at on private.search_calls (caller, at);

select extensions.similarity('a', 'b');   -- loads pg_trgm: its setting below cannot be named before that
create or replace function public.search_places(
  q text default null, near_lat double precision default null, near_lon double precision default null,
  radius_km double precision default 100, kinds text[] default null, hidden_first boolean default false,
  photo_only boolean default false, lim int default 20)
returns table (id text, kind text, name text, lat double precision, lon double precision, ele_m double precision,
               region text, quality real, known boolean, photo_file text, photo_author text, photo_license text,
               distance_km double precision, score double precision)
language plpgsql security definer set search_path = '' set pg_trgm.word_similarity_threshold = 0.30 as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
  -- Who is asking, for the limit only: the account, or without one the address Cloudflare saw (a caller cannot set that
  -- header). An address is kept as a hash and goes with the hourly clean-up.
  headers json := nullif(current_setting('request.headers', true), '')::json;
  who text := coalesce(uid::text, 'ip:' || md5(coalesce(headers ->> 'cf-connecting-ip', 'unknown')));
  qn text := nullif(regexp_replace(lower(btrim(left(coalesce(q, ''), 80))), '[%_\\]', '', 'g'), '');
  core text;
  generic boolean := false;
  w text; fixed text[] := '{}'; cw text[] := '{}'; hint text[] := '{}';
  pt extensions.geography;
  r_m double precision := least(greatest(coalesce(radius_km, 100), 1), 500) * 1000;
  n int := least(greatest(coalesce(lim, 20), 1), 30);
begin
  if qn is not null then
    qn := btrim(regexp_replace(regexp_replace(qn, '\m(mt|mnt|mtn)\M\.?', 'mount', 'g'), '\s+', ' ', 'g'));
    if char_length(qn) < 2 then qn := null; end if;
  end if;
  if qn is null and (near_lat is null or near_lon is null) then
    raise exception 'give at least two letters or a position';
  end if;
  if qn is not null then
    foreach w in array (string_to_array(qn, ' '))[1:12] loop
      if char_length(w) >= 6 then   -- a long kind word with a slip in it: "mountian", "waterfal"
        w := coalesce((select g from unnest(array['mountain','waterfall','lighthouse','overlook','viewpoint']) g
                       where left(g, 1) = left(w, 1) and extensions.levenshtein(w, g) <= 2
                       order by extensions.levenshtein(w, g) limit 1), w);
      end if;
      fixed := fixed || w;
      if w in ('mount','mountain','peak','summit') then hint := hint || array['peak','volcano'];
      elsif w in ('falls','waterfall') then hint := hint || 'waterfall'::text;
      elsif w = 'beach' then hint := hint || 'beach'::text;
      elsif w = 'lighthouse' then hint := hint || 'lighthouse'::text;
      elsif w in ('cave','cavern','caverns') then hint := hint || 'cave'::text;
      elsif w = 'arch' then hint := hint || 'arch'::text;
      elsif w = 'geyser' then hint := hint || 'geyser'::text;
      elsif w in ('overlook','viewpoint','vista','lookout') then hint := hint || 'view'::text;
      elsif w in ('point','the','of','at','near','in') then null;
      else cw := cw || w; end if;
    end loop;
    qn := array_to_string(fixed, ' ');
    if 'hot' = any (fixed) and ('spring' = any (fixed) or 'springs' = any (fixed)) then hint := hint || 'hot_spring'::text; end if;
    core := array_to_string(cw, ' ');
    if char_length(core) < 3 then core := qn; generic := true; end if;
  end if;
  if near_lat is not null and near_lon is not null then
    if near_lat not between -90 and 90 or near_lon not between -180 and 180 then raise exception 'bad position'; end if;
    pt := extensions.st_setsrid(extensions.st_makepoint(near_lon, near_lat), 4326)::extensions.geography;
  end if;
  if (select count(*) from private.search_calls c where c.caller = who and c.at > now() - interval '1 minute')
     >= (case when uid is null then 300 else 60 end) then   -- many phones can share one address
    raise exception 'slow down';
  end if;
  insert into private.search_calls (caller) values (who);

  return query
  with hits as (
    select p.id, p.kind, p.name, p.lat, p.lon, p.ele_m, p.region, p.quality, p.known, p.photo_file, p.photo_author, p.photo_license,
           p.alt_names,
           case when pt is not null then extensions.st_distance(p.geo, pt) / 1000 end as dist_km,
           case when qn is null then 0::real
                else greatest(extensions.word_similarity(core, lower(p.name)),
                              case when p.alt_names is null then 0 else extensions.word_similarity(core, p.alt_names) end) end as ws
    from public.places p
    where (kinds is null or p.kind = any (kinds))
      and (not coalesce(photo_only, false) or p.photo_file is not null)
      and (pt is null or (qn is not null and not generic) or extensions.st_dwithin(p.geo, pt, r_m))
      and (qn is null or core operator(extensions.<%) lower(p.name) or lower(p.name) like '%' || core || '%'
           or core operator(extensions.<%) p.alt_names)
  ), cand as (   -- with words: the 400 closest name matches, nearest first among equals; without: all in the radius
    select h.* from hits h
    order by (lower(h.name) = qn) desc nulls last, round(h.ws::numeric, 1) desc, h.dist_km asc nulls last, h.quality desc, h.id
    limit case when qn is null then null else 400 end
  ), c as (
    select cand.*,
           case when qn is null then 0::double precision
                when lower(cand.name) = qn then 1::double precision
                else 0.97 * greatest(
                       private.word_match(core, lower(cand.name)), private.word_match(qn, lower(cand.name)),
                       case when cand.alt_names is null then 0
                            else 0.95 * (select max(greatest(private.word_match(core, a), private.word_match(qn, a)))
                                         from unnest(string_to_array(cand.alt_names, ' | ')) a) end) end as match
    from cand
  )
  select c.id, c.kind, c.name, c.lat, c.lon, c.ele_m, c.region, c.quality, c.known, c.photo_file, c.photo_author, c.photo_license,
         round(c.dist_km::numeric, 1)::double precision as distance_km,
         (case when qn is null then 0.65 * c.quality + 0.35 * (1 - c.dist_km * 1000 / r_m)
               else 0.70 * c.match + 0.15 * c.quality
                    + 0.15 * coalesce(greatest(0, 1 - c.dist_km / 500), 0.5)
                    + case when c.kind = any (hint) then 0.04 else 0 end end
          + case when not coalesce(hidden_first, false) then 0 when c.known then -0.10 else 0.08 end)::double precision as score
  from c order by score desc, c.id limit n;
end $$;
grant execute on function public.search_places(text, double precision, double precision, double precision, text[], boolean, boolean, int) to anon;

create or replace function public.get_places(ids text[])
returns table (id text, kind text, name text, lat double precision, lon double precision, ele_m double precision,
               region text, quality real, known boolean, photo_file text, photo_author text, photo_license text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.kind, p.name, p.lat, p.lon, p.ele_m, p.region, p.quality, p.known, p.photo_file, p.photo_author, p.photo_license
  from public.places p where p.id = any (ids[1:50]);
$$;
grant execute on function public.get_places(text[]) to anon;
