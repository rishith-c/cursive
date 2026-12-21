-- California places from OpenStreetMap (c) OpenStreetMap contributors, ODbL. The app shows that credit.
create table if not exists places (
  id text primary key,          -- osm:node/123
  kind text not null,           -- peak | view | waterfall
  name text,
  lat double precision not null,
  lon double precision not null,
  ele_m double precision,
  tags jsonb not null default '{}'
);
