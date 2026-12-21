-- Search fixes, from twenty real misspellings and three "near me" lists tried on the loaded data (2026-12-20).
-- Before: "mount shatsa" gave Mount Tamalpais, then a beach 17 km away; "mt diablo" gave a viewpoint, not the mountain.
-- 1. Close spellings are found with the trigram index at a low bar (0.30, was 0.45), then ranked word by word with
--    edit distance, which treats a swapped letter pair ("shatsa") far better than trigrams do.
-- 2. With words typed, the name match is 70% of the score (was 55%); quality and nearness 15% each.
-- 3. Common words (mount, mountain, peak, point, the, of, at, near) no longer decide the match when other words
--    remain; typed alone with a position they search inside the radius only, since they fit tens of thousands of names.
-- 4. "mt", "mnt" and "mtn" are read as "mount".
-- 5. "Hidden first" moves known places down as well as lesser-known ones up.
create extension if not exists fuzzystrmatch with schema extensions;
select extensions.word_similarity('a', 'b');   -- loads pg_trgm, so its setting below is known

-- How well the typed words match a name, 0 to 1: each typed word takes its best word in the name
-- (same word 1, start of a word 0.95, else 1 - edits / length), averaged, then a little less for a longer name.
create or replace function private.word_match(q text, name text) returns double precision
language sql immutable set search_path = '' as $$
  select coalesce(avg(best), 0) * (0.9 + 0.1 * least(1, count(*)::double precision / greatest(1, cardinality(nw))))
  from (select regexp_split_to_array(btrim(regexp_replace(left(name, 120), '[^a-z0-9]+', ' ', 'g')), ' ') as nw) n,
  lateral (
    select (select max(case when w = qw then 1.0 when w like qw || '%' then 0.95
                            else 1.0 - extensions.levenshtein(qw, w)::double precision / greatest(char_length(qw), char_length(w)) end)
            from unnest(n.nw) w where w <> '') as best
    from unnest(string_to_array(btrim(regexp_replace(left(q, 80), '[^a-z0-9]+', ' ', 'g')), ' ')) qw where qw <> ''
  ) s
  group by n.nw;
$$;
revoke all on function private.word_match(text, text) from public, anon, authenticated;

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
  qn text := nullif(regexp_replace(lower(btrim(left(coalesce(q, ''), 80))), '[%_\\]', '', 'g'), '');
  core text;
  generic boolean := false;
  pt extensions.geography;
  r_m double precision := least(greatest(coalesce(radius_km, 100), 1), 500) * 1000;
  n int := least(greatest(coalesce(lim, 20), 1), 30);
begin
  if uid is null then raise exception 'not signed in'; end if;
  if qn is not null then
    qn := btrim(regexp_replace(regexp_replace(qn, '\m(mt|mnt|mtn)\M\.?', 'mount', 'g'), '\s+', ' ', 'g'));
    if char_length(qn) < 2 then qn := null; end if;
  end if;
  if qn is null and (near_lat is null or near_lon is null) then
    raise exception 'give at least two letters or a position';
  end if;
  if qn is not null then
    core := btrim(regexp_replace(regexp_replace(qn, '\m(mount|mountain|peak|point|the|of|at|near)\M', ' ', 'g'), '\s+', ' ', 'g'));
    if char_length(core) < 3 then core := qn; generic := true; end if;
  end if;
  if near_lat is not null and near_lon is not null then
    if near_lat not between -90 and 90 or near_lon not between -180 and 180 then raise exception 'bad position'; end if;
    pt := extensions.st_setsrid(extensions.st_makepoint(near_lon, near_lat), 4326)::extensions.geography;
  end if;
  if (select count(*) from private.search_calls c where c.user_id = uid and c.at > now() - interval '1 minute') >= 60 then
    raise exception 'slow down';
  end if;
  insert into private.search_calls (user_id) values (uid);

  return query
  with c as (
    select p.id, p.kind, p.name, p.lat, p.lon, p.ele_m, p.region, p.quality, p.known, p.photo_file, p.photo_author, p.photo_license,
           case when pt is not null then extensions.st_distance(p.geo, pt) / 1000 end as dist_km,
           case when qn is null then 0::double precision
                when lower(p.name) = qn then 1::double precision
                else 0.97 * greatest(private.word_match(core, lower(p.name)), 0.9 * private.word_match(qn, lower(p.name))) end as match
    from public.places p
    where (kinds is null or p.kind = any (kinds))
      and (not coalesce(photo_only, false) or p.photo_file is not null)
      and (pt is null or (qn is not null and not generic) or extensions.st_dwithin(p.geo, pt, r_m))
      and (qn is null or core operator(extensions.<%) lower(p.name) or lower(p.name) like '%' || core || '%')
  )
  select c.id, c.kind, c.name, c.lat, c.lon, c.ele_m, c.region, c.quality, c.known, c.photo_file, c.photo_author, c.photo_license,
         round(c.dist_km::numeric, 1)::double precision as distance_km,
         (case when qn is null then 0.65 * c.quality + 0.35 * (1 - c.dist_km * 1000 / r_m)
               else 0.70 * c.match + 0.15 * c.quality
                    + 0.15 * coalesce(greatest(0, 1 - c.dist_km / 500), 0.5) end
          + case when not coalesce(hidden_first, false) then 0 when c.known then -0.10 else 0.08 end)::double precision as score
  from c order by score desc, c.id limit n;
end $$;
