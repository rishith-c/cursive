-- Places, third pass, after loading all 50 states and reading real results:
--  1. Other names. places.alt_names holds a place's other English names (from Wikidata), so "Clingmans Dome"
--     finds Kuwohi.
--  2. Quality. A lone bump in flat country (a landfill, a 60 m hill in a city) used to get the top score for being
--     far from any higher peak. That distance now only counts where there are other peaks around, or the peak has
--     real prominence or is well known. A viewpoint with no detail at all on the map scores lower.
--  3. Search. A typed kind word ("mt", "falls", "beach") is read as a hint for the kind, not as part of the name,
--     and "mountian" is read as "mountain". Only the 400 closest name matches are scored in detail, which took the
--     slowest real query from 2.9 s to well under half a second.
select extensions.word_similarity('a', 'b');   -- loads pg_trgm, so its setting can be given to the function below

alter table public.places add column if not exists alt_names text;       -- lower case, joined by " | "
alter table public.places add column if not exists near_peaks int;       -- peaks within 30 km (peaks and volcanoes only)
create index if not exists places_alt_trgm on public.places using gin (alt_names extensions.gin_trgm_ops);

create or replace function private.score_places(r text) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.places p set isolation_km = s.iso, near_peaks = s.peers
  from (select a.id,
               coalesce((select min(extensions.st_distance(a.geo, b.geo)) from public.places b
                         where b.kind in ('peak','volcano') and b.ele_m > a.ele_m
                           and extensions.st_dwithin(a.geo, b.geo, 30000)), 30000) / 1000 as iso,
               (select count(*) from public.places b
                where b.kind in ('peak','volcano') and b.id <> a.id and extensions.st_dwithin(a.geo, b.geo, 30000))::int as peers
        from public.places a
        where a.region = r and a.kind in ('peak','volcano') and a.ele_m is not null) s
  where p.id = s.id;

  update public.places p set
    known = coalesce(p.sitelinks, 0) >= 5,
    quality = least(1, greatest(0,
      case
        when p.kind in ('peak','volcano') then
          case when p.isolation_km is null then 0.20
               else 0.25 + 0.50 * sqrt(least(p.isolation_km, 30) / 30.0)
                    * greatest(least(1, coalesce(p.near_peaks, 0) / 8.0),
                               case when coalesce(p.sitelinks, 0) >= 5 then 1 else 0 end,
                               case when (p.tags->>'prominence') ~ '^[0-9]+(\.[0-9]+)?'
                                         and substring(p.tags->>'prominence' from '^[0-9]+(\.[0-9]+)?')::numeric >= 150 then 1 else 0 end)
          end
        when p.kind = 'waterfall' then
          case when (p.tags->>'height') ~ '^[0-9]+(\.[0-9]+)?' then 0.40 + 0.35 * least(1, substring(p.tags->>'height' from '^[0-9]+(\.[0-9]+)?')::numeric / 60.0)
               else 0.45 end
        when p.kind = 'geyser' then 0.65
        when p.kind in ('hot_spring','arch') then 0.60
        when p.kind = 'lighthouse' then 0.55
        when p.kind = 'view' then 0.40 + case when p.tags ?| array['wikidata','wikipedia','description'] then 0.10 else 0 end
                                       + case when p.tags ?| array['ele','direction'] then 0.05 else 0 end
        when p.kind = 'beach' then 0.50
        else 0.45
      end + case when p.photo_file is not null then 0.20 else 0 end))::real,
    updated_at = now()
  where p.region = r;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function private.score_places(text) from public, anon, authenticated;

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
  w text; fixed text[] := '{}'; cw text[] := '{}'; hint text[] := '{}';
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
  if (select count(*) from private.search_calls c where c.user_id = uid and c.at > now() - interval '1 minute') >= 60 then
    raise exception 'slow down';
  end if;
  insert into private.search_calls (user_id) values (uid);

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
revoke all on function public.search_places(text, double precision, double precision, double precision, text[], boolean, boolean, int) from public, anon;
grant execute on function public.search_places(text, double precision, double precision, double precision, text[], boolean, boolean, int) to authenticated;
