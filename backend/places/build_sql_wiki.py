#!/usr/bin/env python3
"""Turn the places found by find_places_wiki.py into SQL files for the places table. It only writes files: it does
not touch the database, and nobody but the lead loads them.

Usage: python3 build_sql_wiki.py OUT [MIGRATIONS]   ->  OUT/sql_wiki/000_prepare_<hash>.sql, 001_wiki_<hash>.sql
       and OUT/manifest_wiki.json. MIGRATIONS is backend/supabase/migrations (the default, next to this folder).
Load order: 000_prepare once, then 001_wiki. Loading either twice is safe. They stay two files: the loader checks every
statement of a file before it runs any, and 001_wiki needs the "source" column that 000_prepare adds.

Only places that pass the bar are written: bar() in find_places_wiki.py, the "bar" field of each row. A place below
it stays in wiki_places.jsonl. The manifest counts, rule by rule, the rows not inserted, and lists the rows that fail
the bar but are in the table anyway because the OSM pull holds them: this load cannot take those out.

How the rows join the table (the same rules as build_sql.py where they apply):
  source   a new column, 'osm' for the rows already there and 'wiki' for these. Every delete names its source: this
           script deletes only source = 'wiki', build_sql.py only source = 'osm', so a reload of one never removes the
           other. score_places() is given the same limit, so an OSM reload does not rescore these rows either.
  id       wd:Q123 (a Wikidata item), as in wiki_places.jsonl. A place on Wikivoyage only has no country and is not loaded.
  kind     hill -> peak; the others keep their name, and the kind list of the table is widened by them. Where
           Wikipedia and the map disagree about a waterfall, beach or summit the finder has taken the mapped class.
  twice    a place the OSM pull already holds is not added again: its row gets the Wikipedia language count and, where the
           name is shared, the label with the town. An OSM reload puts both back, so load 001_wiki again after one. "Already
           holds" = the mapped feature that let it in is a loaded OSM row, or a loaded OSM row of the same mapped kind
           has the same name within 1 km (the rule of drop_duplicates)
  region   US-CA and the like, from Wikidata: the state in the place's "located in" chain (P131). Only places whose
           Wikidata country (P17) is the United States are loaded.
  name     the name; where two or more places share it, the label with the town ("Buttermilk Falls (Walpack Township)"),
           and the bare name goes to alt_names, so a search for it still finds every one
  quality  0.45 to 0.80: 0.45 + 0.35 x (0.85 x strength + 0.15 x mentions), minus 0.05 with a fee.
           strength is 0 for a place let in by the least the bar asks, 1 for the most the map can show there:
             park            0.6 for a mapped viewpoint, 0.2 for each further reason of the bar (the first is the way in)
             trail           half for its length (1.5 km 0, 10 km and more 0.5), half for a viewpoint, waterfall or
                             summit on it
             bridge, site    0.5 for a mapped viewpoint at it
             nature reserve  0.25, or 0.5 with a mapped public trail or viewpoint in it
             the others      by the kind alone, the bar has no rule for them: lake, wetland 0; garden, pier 0.25;
                             lighthouse, spring 0.5; hill 0.6; beach 0.75; viewpoint, waterfall, cave 1
           mentions is that part of the finder's score. Not in it: "hidden" (search adds its own bonus) and the picture
           (score_places gives its 0.20 only for a licensed photo_file, and these rows have none until the photo step
           has run on them).
  tags     wikidata (so the photo and other-name steps can use the row), osm (the mapped feature), near (the nearest
           town), fee, was, wiki_kind (what Wikipedia calls it where the map said otherwise and won), why (the park
           reasons), mentions
"""
import glob, hashlib, json, math, os, re, sys
from build_sql import base, drop_duplicates, junk, lit
from enrich_photos import load
from find_places_wiki import KIND_SCORE, PARK_BAR, RAW_CLASS

KIND = {"hill": "peak"}                                             # finder kind -> table kind; the rest keep their name
OLD_KINDS = ["peak", "volcano", "view", "waterfall", "hot_spring", "geyser", "arch", "cave", "beach", "lighthouse"]
NEW_KINDS = ["park", "nature_reserve", "garden", "trail", "pier", "bridge", "historic_site", "island", "lake", "wetland", "cape", "canyon",
             "river", "spring"]
COLS = "(id, source, kind, name, lat, lon, region, tags, sitelinks, known, quality, alt_names)"
UPSERT = ("\non conflict (id) do update set source = excluded.source, kind = excluded.kind, name = excluded.name, lat = excluded.lat, "
          "lon = excluded.lon, region = excluded.region, tags = excluded.tags, sitelinks = excluded.sitelinks, known = excluded.known, "
          "quality = excluded.quality, alt_names = excluded.alt_names, updated_at = now();\n")

def strength(r):
    """0 for a place let in by the least the bar asks, 1 for the most the map can show there."""
    k, at = r["kind"], r["at"]
    if k == "park":
        why = set(r["signals"]) & set(PARK_BAR)
        return min(1, 0.6 * ("view (mapped)" in why) + 0.2 * (len(why) - 1))
    if k == "trail": return 0.5 * bool(at["on_trail"]) + 0.5 * min(1, max(0, ((at["trail_km"] or 0) - 1.5) / 8.5))
    if k in ("bridge", "historic_site"): return 0.5 * bool(at["view_at"])
    if k == "nature_reserve": return 0.5 if at["access_at"] else 0.25
    return min(1, max(0, (KIND_SCORE.get(k, 0.6) - 0.6) / 0.4))

def quality(r):
    n = 2 + ("wikivoyage" in r["mentions"]) if r["was"] else r["n_mentions"]            # as in the finder's score()
    return round(0.45 + 0.35 * (0.85 * strength(r) + 0.15 * min(1, max(0, (n - 1) / 3))) - (0.05 if r["fee"] == "yes" else 0), 3)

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
    old, new = "\n  where p.region = r;\n", "\n  where p.region = r and p.source = 'osm';\n"
    if m and m.group(0).count(new) == 1: return m.group(0), os.path.basename(files[-1])     # already limited, since 2026-12-21
    if not m or m.group(0).count(old) != 1: raise SystemExit(f"score_places in {files[-1]} is not the shape expected; nothing written")
    body = m.group(0).replace(old, new)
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

def rows_for_load(out):
    """(rows to insert, [(id of the OSM row that already is the place, language count, its name, label or None)],
    rows read, {rule: [names not inserted]}, {rule: [(OSM id, name) that fail the bar but stay as OSM rows]})."""
    with open(os.path.join(out, "wiki_places.jsonl")) as f: rows = [json.loads(l) for l in f]
    osm = loaded_osm(out); names = {}
    for r in osm.values(): names.setdefault((RAW_CLASS[r["kind"]], base(r["name"])), []).append(r)
    def twin(r):
        """The loaded OSM row that is this place, or None."""
        if "osm:" + r["osm"]["id"] in osm: return osm["osm:" + r["osm"]["id"]]
        for o in names.get((r["osm"]["class"], base(r["name"])), []):
            if math.hypot((r["lat"] - o["lat"]) * 111.0, (r["lon"] - o["lon"]) * 111.0 * math.cos(math.radians(r["lat"]))) < 1.0: return o
        return None
    new, merged, out_, stays = [], [], {}, {}
    for r in sorted(rows, key=lambda r: r["id"]):
        o, rule = twin(r), (r["bar"] or "").split(":")[0]
        if o:                                                       # already a place: the language count and the town label go over
            merged.append((o["id"], r["langs"], o["name"], r["label"] if r["label"] != r["name"] and o["name"].lower() == r["name"].lower() else None))
            if rule and rule != "country": stays.setdefault(rule, []).append((o["id"], o["name"]))    # an OSM row has its own state
            continue
        if rule: out_.setdefault(rule, []).append(r["name"]); continue
        tags = {k: v for k, v in (("wikidata", r["qid"]), ("osm", r["osm"]["id"]), ("near", r["locality"]), ("fee", r["fee"]), ("was", r["was"]), ("wiki_kind", r["wiki_kind"]),
                                  ("why", ", ".join(r["signals"]) or None), ("mentions", r["n_mentions"])) if v is not None}
        alt = " | ".join(dict.fromkeys(n.lower() for n in (r["name"] if r["label"] != r["name"] else None, r["wikidata_name"]) if n)) or None
        new.append({"id": r["id"], "kind": KIND.get(r["kind"], r["kind"]), "name": r["label"][:200], "lat": r["lat"], "lon": r["lon"],
                    "region": r["region"], "tags": tags, "sitelinks": r["langs"], "known": r["langs"] >= 5,
                    "quality": quality(r), "alt_names": alt})
    with open(os.path.join(out, "wiki_held.jsonl")) as f: held = [json.loads(l) for l in f]
    for r in sorted(held, key=lambda r: r["id"]):                   # held by an access rule of the bar, yet an OSM row all the same
        if r.get("osm") and "osm:" + r["osm"]["id"] in osm:
            if r.get("rule"): stays.setdefault(r["rule"], []).append(("osm:" + r["osm"]["id"], osm["osm:" + r["osm"]["id"]]["name"]))
    return new, merged, len(rows), out_, stays

def main():
    out = sys.argv[1]
    migrations = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "supabase", "migrations")
    new, merged, n_read, below, stays = rows_for_load(out)
    vals = ["(" + ", ".join([lit(r["id"]), lit("wiki"), lit(r["kind"]), lit(r["name"]), lit(r["lat"]), lit(r["lon"]), lit(r["region"]),
                             lit(json.dumps(r["tags"], ensure_ascii=False)) + "::jsonb", lit(r["sitelinks"]), "true" if r["known"] else "false",
                             lit(r["quality"]), lit(r["alt_names"])]) + ")" for r in new]
    merges = [f"update public.places set sitelinks = {n}, known = {'true' if n >= 5 else 'false'}, updated_at = now() "
              f"where id = {lit(i)} and source = 'osm' and coalesce(sitelinks, 0) < {n};\n" for i, n, _, _ in merged if n]
    merges += [f"update public.places set name = {lit(label)}, alt_names = coalesce(alt_names || ' | ', '') || {lit(old.lower())}, updated_at = now() "
               f"where id = {lit(i)} and source = 'osm' and name = {lit(old)};\n"
               for i, _, old, label in merged if label]
    kinds = {}
    for r in new: kinds[r["kind"]] = kinds.get(r["kind"], 0) + 1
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
    manifest = {"read": n_read, "inserted": len(vals), "already_an_osm_row": len(merged), "updates_of_osm_rows": len(merges),
                "kinds": dict(sorted(kinds.items())), "below_the_bar_not_inserted": {k: len(v) for k, v in sorted(below.items())},
                "below_the_bar_but_an_osm_row": {k: v for k, v in sorted(stays.items())}, "files": files}
    with open(os.path.join(out, "manifest_wiki.json"), "w") as f: json.dump(manifest, f, indent=1)
    print(json.dumps(manifest))

if __name__ == "__main__":
    main()
