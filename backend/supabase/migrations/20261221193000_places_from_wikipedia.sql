-- Before the first load of the Wikipedia/Wikidata/Wikivoyage places. Safe to run again.
alter table public.places add column if not exists source text not null default 'osm';
alter table public.places drop constraint if exists places_source_check;
alter table public.places add constraint places_source_check check (source in ('osm','wiki'));
alter table public.places drop constraint if exists places_kind_check;
alter table public.places add constraint places_kind_check check (kind in ('peak','volcano','view','waterfall','hot_spring','geyser','arch','cave','beach','lighthouse','park','nature_reserve','garden','trail','pier','bridge','historic_site','island','lake','wetland','cape','canyon','river','spring'));
-- score_places() from 20261221090000_places_quality_and_aliases.sql, unchanged but for one line: it scores only source = 'osm'.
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
  where p.region = r and p.source = 'osm';
  get diagnostics n = row_count;
  return n;
end $$;
revoke all on function private.score_places(text) from public, anon, authenticated;
