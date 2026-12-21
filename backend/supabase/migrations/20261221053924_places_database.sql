-- The places database (Rishith, 2026-12-20: "have a big database for places that are really good").
-- Source: OpenStreetMap (c) OpenStreetMap contributors, ODbL; photos from Wikimedia Commons with their own
-- licences. The app shows both credits.
-- Nobody reads the table directly. Signed-in people search it through search_places(): 30 rows a call at most,
-- 60 calls a minute at most. The search text is used and thrown away; only the time of the call is kept.

create extension if not exists postgis with schema extensions;
create extension if not exists pg_trgm with schema extensions;

create table public.places (
  id text primary key,                                   -- osm:node/123
  kind text not null check (kind in ('peak','volcano','view','waterfall','hot_spring','geyser','arch','cave','beach','lighthouse')),
  name text not null check (char_length(name) between 1 and 200),
  lat double precision not null check (lat between -90 and 90),
  lon double precision not null check (lon between -180 and 180),
  ele_m double precision,
  region text,                                           -- US-CA
  tags jsonb not null default '{}',
  photo_file text,                                       -- Wikimedia Commons file name, only when its licence allows use
  photo_author text,
  photo_license text,
  sitelinks int,                                         -- how many Wikipedia languages write about it (fame)
  known boolean not null default false,                  -- famous enough that it is not a hidden place
  isolation_km real,                                     -- peaks: distance to the nearest higher named peak
  quality real not null default 0 check (quality between 0 and 1),   -- evidence it is worth the trip; see score_places()
  geo extensions.geography(Point, 4326) generated always as
    (extensions.st_setsrid(extensions.st_makepoint(lon, lat), 4326)::extensions.geography) stored,
  updated_at timestamptz not null default now()
);
create index places_geo on public.places using gist (geo);
create index places_name_trgm on public.places using gin (lower(name) extensions.gin_trgm_ops);
create index places_region_kind on public.places (region, kind);
alter table public.places enable row level security;     -- no policy: no direct reads or writes from the app
revoke all on public.places from authenticated, anon;

create table private.search_calls (user_id uuid not null, at timestamptz not null default now());
create index search_calls_user_at on private.search_calls (user_id, at);

-- Quality, 0 to 1. It is evidence from the map data, not a rating by people:
--   peaks and volcanoes: how far the nearest higher named peak is (a peak that stands alone has the wide view)
--   waterfalls: the mapped height, when there is one
--   other kinds: a fixed base for the kind
--   every kind: more when there is a photo we are allowed to show
-- "known" marks the famous ones (5 or more Wikipedia languages), so search can prefer the hidden ones.
create function private.score_places(r text) returns int
language plpgsql security definer set search_path = '' as $$
declare n int;
begin
  update public.places p set isolation_km = s.iso
  from (select a.id,
               coalesce((select min(extensions.st_distance(a.geo, b.geo)) from public.places b
                         where b.kind in ('peak','volcano') and b.ele_m > a.ele_m
                           and extensions.st_dwithin(a.geo, b.geo, 30000)), 30000) / 1000 as iso
        from public.places a
        where a.region = r and a.kind in ('peak','volcano') and a.ele_m is not null) s
  where p.id = s.id;

  update public.places p set
    known = coalesce(p.sitelinks, 0) >= 5,
    quality = least(1, greatest(0,
      case
        when p.kind in ('peak','volcano') then
          case when p.isolation_km is null then 0.20 else 0.25 + 0.50 * sqrt(least(p.isolation_km, 30) / 30.0) end
        when p.kind = 'waterfall' then
          case when (p.tags->>'height') ~ '^[0-9]+(\.[0-9]+)?' then 0.40 + 0.35 * least(1, substring(p.tags->>'height' from '^[0-9]+(\.[0-9]+)?')::numeric / 60.0)
               else 0.45 end
        when p.kind = 'geyser' then 0.65
        when p.kind in ('hot_spring','arch') then 0.60
        when p.kind in ('view','lighthouse') then 0.55
        when p.kind = 'beach' then 0.50
        else 0.45
      end + case when p.photo_file is not null then 0.20 else 0 end))::real,
    updated_at = now()
  where p.region = r;
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function private.score_places(text) from public, anon, authenticated;

-- q: a name or part of one, typos tolerated. near_lat / near_lon: where you are. kinds: filter.
-- hidden_first: prefer places that are not famous. photo_only: only places with a photo we can show.
create function public.search_places(
  q text default null, near_lat double precision default null, near_lon double precision default null,
  radius_km double precision default 100, kinds text[] default null, hidden_first boolean default false,
  photo_only boolean default false, lim int default 20)
returns table (id text, kind text, name text, lat double precision, lon double precision, ele_m double precision,
               region text, quality real, known boolean, photo_file text, photo_author text, photo_license text,
               distance_km double precision, score double precision)
language plpgsql security definer set search_path = '' set pg_trgm.word_similarity_threshold = 0.45 as $$
#variable_conflict use_column
declare
  uid uuid := auth.uid();
  qn text := nullif(regexp_replace(lower(btrim(left(coalesce(q, ''), 80))), '[%_\\]', '', 'g'), '');
  pt extensions.geography;
  r_m double precision := least(greatest(coalesce(radius_km, 100), 1), 500) * 1000;
  n int := least(greatest(coalesce(lim, 20), 1), 30);
begin
  if uid is null then raise exception 'not signed in'; end if;
  if qn is not null and char_length(qn) < 2 then qn := null; end if;
  if qn is null and (near_lat is null or near_lon is null) then
    raise exception 'give at least two letters or a position';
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
                when lower(p.name) like qn || '%' then 0.9::double precision
                when lower(p.name) like '%' || qn || '%' then 0.8::double precision
                else extensions.word_similarity(qn, lower(p.name))::double precision end as match
    from public.places p
    where (kinds is null or p.kind = any (kinds))
      and (not coalesce(photo_only, false) or p.photo_file is not null)
      and (pt is null or qn is not null or extensions.st_dwithin(p.geo, pt, r_m))
      and (qn is null or qn operator(extensions.<%) lower(p.name) or lower(p.name) like '%' || qn || '%')
  )
  select c.id, c.kind, c.name, c.lat, c.lon, c.ele_m, c.region, c.quality, c.known, c.photo_file, c.photo_author, c.photo_license,
         round(c.dist_km::numeric, 1)::double precision as distance_km,
         (case when qn is null then 0.65 * c.quality + 0.35 * (1 - c.dist_km * 1000 / r_m)
               else 0.55 * c.match + 0.25 * c.quality
                    + 0.20 * coalesce(greatest(0, 1 - c.dist_km / 500), 0.5) end
          + case when coalesce(hidden_first, false) and not c.known then 0.08 else 0 end)::double precision as score
  from c order by score desc, c.id limit n;
end $$;
revoke all on function public.search_places(text, double precision, double precision, double precision, text[], boolean, boolean, int) from public, anon;
grant execute on function public.search_places(text, double precision, double precision, double precision, text[], boolean, boolean, int) to authenticated;

-- Places by id, for saved places and plans (50 at most).
create function public.get_places(ids text[])
returns table (id text, kind text, name text, lat double precision, lon double precision, ele_m double precision,
               region text, quality real, known boolean, photo_file text, photo_author text, photo_license text)
language sql stable security definer set search_path = '' as $$
  select p.id, p.kind, p.name, p.lat, p.lon, p.ele_m, p.region, p.quality, p.known, p.photo_file, p.photo_author, p.photo_license
  from public.places p
  where (select auth.uid()) is not null and p.id = any (ids[1:50]);
$$;
revoke all on function public.get_places(text[]) from public, anon;
grant execute on function public.get_places(text[]) to authenticated;

select cron.unschedule('cursive-cleanup');
select cron.schedule('cursive-cleanup', '*/10 * * * *', $job$
  delete from public.plan_locations l using public.plans p
    where p.id = l.plan_id and (l.updated_at < now() - interval '30 minutes' or p.starts_at < now() - interval '18 hours');
  delete from private.join_attempts where at < now() - interval '1 day';
  delete from private.search_calls where at < now() - interval '1 hour';
$job$);
