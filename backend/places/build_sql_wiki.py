#!/usr/bin/env python3
"""Turn the places found by find_places_wiki.py into SQL files for the places table. It only writes files: it does
not touch the database, and nobody but the lead loads them.

Usage: python3 build_sql_wiki.py OUT [MIGRATIONS]   ->  OUT/sql_wiki/000_prepare_<hash>.sql, 001_wiki_<hash>.sql
       and OUT/manifest_wiki.json. MIGRATIONS is backend/supabase/migrations (the default, next to this folder).
Load order: 000_prepare once, then 001_wiki. Loading either twice is safe.

How the rows join the table (the same rules as build_sql.py where they apply):
  source   a new column, 'osm' for the rows already there and 'wiki' for these. Every delete names its source: this
           script deletes only source = 'wiki', build_sql.py only source = 'osm', so a reload of one never removes the
           other. score_places() is given the same limit, so an OSM reload does not rescore these rows either.
  id       wd:Q123 (a Wikidata item) or wv:... (on Wikivoyage only), as in wiki_places.jsonl
  kind     hill -> peak; the others keep their name, and the kind list of the table is widened by them
  twice    a place the OSM pull already holds is not added again: its row gets the Wikipedia language count. "Already
           holds" = the mapped feature that let it in is a loaded OSM row, or a loaded OSM row of the same mapped kind
           has the same name within 1 km (the rule of drop_duplicates)
  region   the state of the nearest loaded OSM row (about 10 km squares), so near a state line it can be the neighbour
  quality  the finder's score without its "hidden" part, on 0 to 1: (score - 0.25 hidden) / 0.75. Search adds its own
           bonus for hidden places, so it is not counted twice.
  tags     wikidata (so the photo and other-name steps can use the row), osm (the mapped feature), near (the nearest
           town), fee, was, why (the park reasons), mentions
"""
import glob, hashlib, json, math, os, re, sys
from build_sql import base, drop_duplicates, junk, lit
from enrich_photos import load
from find_places_wiki import RAW_CLASS, score

KIND = {"hill": "peak"}                                             # finder kind -> table kind; the rest keep their name
OLD_KINDS = ["peak", "volcano", "view", "waterfall", "hot_spring", "geyser", "arch", "cave", "beach", "lighthouse"]
NEW_KINDS = ["park", "nature_reserve", "garden", "trail", "pier", "bridge", "historic_site", "island", "lake", "wetland", "cape", "canyon",
             "river", "spring"]
COLS = "(id, source, kind, name, lat, lon, region, tags, sitelinks, known, quality, alt_names)"
UPSERT = ("\non conflict (id) do update set source = excluded.source, kind = excluded.kind, name = excluded.name, lat = excluded.lat, "
          "lon = excluded.lon, region = excluded.region, tags = excluded.tags, sitelinks = excluded.sitelinks, known = excluded.known, "
          "quality = excluded.quality, alt_names = excluded.alt_names, updated_at = now();\n")

def quality(r):
    hidden = 1.0 if r["langs"] <= 2 else 0.7 if r["langs"] <= 4 else 0.3 if r["langs"] <= 9 else 0.0
    return round(min(1, max(0, (score(r) - 0.25 * hidden) / 0.75)), 3)

def loaded_osm(out):
    """The OSM rows build_sql.py loads, by id: the same junk and duplicate rules, state by state."""
    wd, ph = load(os.path.join(out, "wikidata.json")), load(os.path.join(out, "photos.json")); rows = {}
    for path in sorted(glob.glob(os.path.join(out, "raw", "*.jsonl"))):
        for r in drop_duplicates([r for r in map(json.loads, open(path)) if not junk(r)], wd, ph): rows.setdefault(r["id"], r)
    return rows

def scoped_score(migrations):
    """score_places() as the newest migration defines it, with its last update limited to source = 'osm'. The text is
    taken from the migration, not copied here, so it cannot drift; if the function has changed shape, this stops."""
    files = [p for p in sorted(glob.glob(os.path.join(migrations, "*.sql"))) if "function private.score_places" in open(p).read()]
    if not files: raise SystemExit(f"no migration in {migrations} defines private.score_places; nothing written")
    text = open(files[-1]).read()
    m = re.search(r"create (?:or replace )?function private\.score_places\(r text\).*?\nend \$\$;\n", text, re.S)
    old = "\n  where p.region = r;\n"
    if not m or m.group(0).count(old) != 1: raise SystemExit(f"score_places in {files[-1]} is not the shape expected; nothing written")
    body = m.group(0).replace(old, "\n  where p.region = r and p.source = 'osm';\n")
    return re.sub(r"^create function", "create or replace function", body), os.path.basename(files[-1])

def prepare(migrations):
    fn, src = scoped_score(migrations)
    kinds = ",".join("'" + k + "'" for k in OLD_KINDS + NEW_KINDS)
    return ("-- Before the first load of the Wikipedia/Wikidata/Wikivoyage places. Safe to run again.\n"
            "alter table public.places add column if not exists source text not null default 'osm';\n"
            "alter table public.places drop constraint if exists places_source_check;\n"
            "alter table public.places add constraint places_source_check check (source in ('osm','wiki'));\n"
            "alter table public.places drop constraint if exists places_kind_check;\n"
            f"alter table public.places add constraint places_kind_check check (kind in ({kinds}));\n"
            f"-- score_places() from {src}, unchanged but for one line: it scores only source = 'osm'.\n" + fn
            + "revoke all on function private.score_places(text) from public, anon, authenticated;\n")

def main():
    out = sys.argv[1]
    migrations = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "supabase", "migrations")
    with open(os.path.join(out, "wiki_places.jsonl")) as f: rows = [json.loads(l) for l in f]
    osm = loaded_osm(out)
    cell, names = {}, {}
    for r in osm.values():
        c = cell.setdefault((round(r["lat"] * 10), round(r["lon"] * 10)), {}); c[r["region"]] = c.get(r["region"], 0) + 1
        names.setdefault((RAW_CLASS[r["kind"]], base(r["name"])), []).append(r)
    def region(lat, lon):
        a, b = round(lat * 10), round(lon * 10)
        for n in range(3):                                          # the square itself, then one and two rings out (about 20 km)
            got = {}
            for i in range(a - n, a + n + 1):
                for j in range(b - n, b + n + 1):
                    for k, v in cell.get((i, j), {}).items(): got[k] = got.get(k, 0) + v
            if got: return max(sorted(got), key=got.get)
        return None
    def twin(r):
        """The loaded OSM row that is this place, or None."""
        if "osm:" + r["osm"]["id"] in osm: return osm["osm:" + r["osm"]["id"]]
        for o in names.get((r["osm"]["class"], base(r["name"])), []):
            if math.hypot((r["lat"] - o["lat"]) * 111.0, (r["lon"] - o["lon"]) * 111.0 * math.cos(math.radians(r["lat"]))) < 1.0: return o
        return None
    vals, merges, kinds, no_region = [], [], {}, 0
    for r in sorted(rows, key=lambda r: r["id"]):
        o = twin(r)
        if o:                                                       # already a place: only the language count goes over
            if r["langs"]: merges.append(f"update public.places set sitelinks = {r['langs']}, known = {'true' if r['langs'] >= 5 else 'false'}, "
                                         f"updated_at = now() where id = {lit(o['id'])} and source = 'osm' and coalesce(sitelinks, 0) < {r['langs']};\n")
            continue
        kind = KIND.get(r["kind"], r["kind"]); reg = region(r["lat"], r["lon"]); no_region += reg is None
        tags = {k: v for k, v in (("wikidata", r["qid"]), ("osm", r["osm"]["id"]), ("near", r["locality"]), ("fee", r["fee"]), ("was", r["was"]),
                                  ("why", ", ".join(r["signals"]) or None), ("mentions", r["n_mentions"])) if v is not None}
        alt = (r["wikidata_name"] or "").lower() or None
        vals.append("(" + ", ".join([lit(r["id"]), lit("wiki"), lit(kind), lit(r["name"][:200]), lit(r["lat"]), lit(r["lon"]), lit(reg),
                                     lit(json.dumps(tags, ensure_ascii=False)) + "::jsonb", lit(r["langs"]), "true" if r["langs"] >= 5 else "false",
                                     lit(quality(r)), lit(alt)]) + ")")
        kinds[kind] = kinds.get(kind, 0) + 1
    assert set(kinds) <= set(OLD_KINDS + NEW_KINDS), sorted(set(kinds) - set(OLD_KINDS + NEW_KINDS))
    body = "delete from public.places where source = 'wiki';\n"      # a full replace of this source, and of nothing else
    for i in range(0, len(vals), 500):
        body += f"insert into public.places {COLS} values\n" + ",\n".join(vals[i:i + 500]) + UPSERT
    body += "".join(merges)
    os.makedirs(os.path.join(out, "sql_wiki"), exist_ok=True)
    for old in glob.glob(os.path.join(out, "sql_wiki", "*.sql")): os.remove(old)
    files = []
    for n, (stem, text) in enumerate((("prepare", prepare(migrations)), ("wiki", body))):
        # the content hash is in the name: the Supabase tool skips a changed file it has seen under the same name
        name = f"{n:03d}_{stem}_{hashlib.sha256(text.encode()).hexdigest()[:8]}.sql"
        with open(os.path.join(out, "sql_wiki", name), "w") as f: f.write(text)
        files.append(name)
    manifest = {"read": len(rows), "inserted": len(vals), "already_an_osm_row": len(rows) - len(vals), "language_count_updates": len(merges),
                "kinds": dict(sorted(kinds.items())), "without_region": no_region, "files": files}
    with open(os.path.join(out, "manifest_wiki.json"), "w") as f: json.dump(manifest, f, indent=1)
    print(json.dumps(manifest))

if __name__ == "__main__":
    main()
