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
  twice    a place the OSM pull already holds is not added again: its row gets the Wikipedia language count and, where the
           name is shared, the label with the town. An OSM reload puts both back, so load 001_wiki again after one. "Already
           holds" = the mapped feature that let it in is a loaded OSM row, or a loaded OSM row of the same mapped kind
           has the same name within 1 km (the rule of drop_duplicates)
  region   US-CA and the like: the state of most of the three nearest loaded OSM rows (within about 20 km), else the
           state in the title of the nearest town with a Wikipedia article ("Milpitas, California"), else the row is left
           out. Within a few km of a state line this can name the neighbour. A place whose nearest town is in a Canadian
           province or a Mexican state is left out (the radius around Detroit reaches Ontario); one just across a
           border river from a US town is not caught.
  name     the name; where two or more places share it, the label with the town ("Buttermilk Falls (Walpack Township)"),
           and the bare name goes to alt_names, so a search for it still finds every one
  quality  0.15 + 0.55 kind + 0.05 mentions, minus 0.05 with a fee: the kind and mentions parts of the finder's score, on
           the scale of score_places() (a bare viewpoint there is 0.40, a beach 0.50, a lighthouse 0.55). A park with no
           mapped reason comes out at 0.37 to 0.42, a nature reserve at 0.59 to 0.64, a viewpoint at 0.70 to 0.75. Not in
           it: "hidden" (search adds its own bonus) and the picture (score_places gives its 0.20 only for a licensed
           photo_file, and these rows have none until the photo step has run on them).
  tags     wikidata (so the photo and other-name steps can use the row), osm (the mapped feature), near (the nearest
           town), fee, was, why (the park reasons), mentions
"""
import glob, hashlib, json, math, os, re, sys
from build_sql import base, drop_duplicates, junk, lit
from enrich_photos import load
from find_places_wiki import RAW_CLASS, STATES, kind_value

KIND = {"hill": "peak"}                                             # finder kind -> table kind; the rest keep their name
OLD_KINDS = ["peak", "volcano", "view", "waterfall", "hot_spring", "geyser", "arch", "cave", "beach", "lighthouse"]
NEW_KINDS = ["park", "nature_reserve", "garden", "trail", "pier", "bridge", "historic_site", "island", "lake", "wetland", "cape", "canyon",
             "river", "spring"]
COLS = "(id, source, kind, name, lat, lon, region, tags, sitelinks, known, quality, alt_names)"
UPSERT = ("\non conflict (id) do update set source = excluded.source, kind = excluded.kind, name = excluded.name, lat = excluded.lat, "
          "lon = excluded.lon, region = excluded.region, tags = excluded.tags, sitelinks = excluded.sitelinks, known = excluded.known, "
          "quality = excluded.quality, alt_names = excluded.alt_names, updated_at = now();\n")

def quality(r):
    n = 2 + ("wikivoyage" in r["mentions"]) if r["was"] else r["n_mentions"]            # as in the finder's score()
    return round(min(1, max(0, 0.15 + 0.55 * kind_value(r) + 0.05 * min(1, max(0, (n - 1) / 3)) - (0.05 if r["fee"] == "yes" else 0))), 3)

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

def rows_for_load(out):
    """(the rows to insert, [(id of the OSM row that already is the place, its Wikipedia language count)])."""
    with open(os.path.join(out, "wiki_places.jsonl")) as f: rows = [json.loads(l) for l in f]
    osm = loaded_osm(out)
    cell, names = {}, {}
    for r in osm.values():
        cell.setdefault((round(r["lat"] * 10), round(r["lon"] * 10)), []).append(r)
        names.setdefault((RAW_CLASS[r["kind"]], base(r["name"])), []).append(r)
    def region(lat, lon):
        a, b = round(lat * 10), round(lon * 10); near = []
        for i in range(a - 2, a + 3):
            for j in range(b - 2, b + 3): near += cell.get((i, j), [])
        near = sorted(near, key=lambda o: (math.hypot((lat - o["lat"]) * 111.0, (lon - o["lon"]) * 111.0 * math.cos(math.radians(lat))), o["id"]))[:3]
        votes = {}
        for o in near: votes[o["region"]] = votes.get(o["region"], 0) + 1
        return max(sorted(votes), key=votes.get) if votes else None
    def twin(r):
        """The loaded OSM row that is this place, or None."""
        if "osm:" + r["osm"]["id"] in osm: return osm["osm:" + r["osm"]["id"]]
        for o in names.get((r["osm"]["class"], base(r["name"])), []):
            if math.hypot((r["lat"] - o["lat"]) * 111.0, (r["lon"] - o["lon"]) * 111.0 * math.cos(math.radians(r["lat"]))) < 1.0: return o
        return None
    new, merged, abroad, nowhere = [], [], [], []
    for r in sorted(rows, key=lambda r: r["id"]):
        o = twin(r)
        if o:                                                       # already a place: the language count and the town label go over
            merged.append((o["id"], r["langs"], o["name"], r["label"] if r["label"] != r["name"] and o["name"].lower() == r["name"].lower() else None))
            continue
        if r["state"] and r["state"] not in STATES: abroad.append(r["name"]); continue
        reg = region(r["lat"], r["lon"]) or (r["state"] and "US-" + STATES[r["state"]])
        if not reg: nowhere.append(r["name"]); continue
        tags = {k: v for k, v in (("wikidata", r["qid"]), ("osm", r["osm"]["id"]), ("near", r["locality"]), ("fee", r["fee"]), ("was", r["was"]),
                                  ("why", ", ".join(r["signals"]) or None), ("mentions", r["n_mentions"])) if v is not None}
        alt = " | ".join(dict.fromkeys(n.lower() for n in (r["name"] if r["label"] != r["name"] else None, r["wikidata_name"]) if n)) or None
        new.append({"id": r["id"], "kind": KIND.get(r["kind"], r["kind"]), "name": r["label"][:200], "lat": r["lat"], "lon": r["lon"],
                    "region": reg, "tags": tags, "sitelinks": r["langs"], "known": r["langs"] >= 5,
                    "quality": quality(r), "alt_names": alt})
    return new, merged, len(rows), abroad, nowhere

def main():
    out = sys.argv[1]
    migrations = sys.argv[2] if len(sys.argv) > 2 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "supabase", "migrations")
    new, merged, n_read, abroad, nowhere = rows_for_load(out)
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
                "kinds": dict(sorted(kinds.items())), "left_out_outside_the_us": abroad, "left_out_no_state_found": nowhere, "files": files}
    with open(os.path.join(out, "manifest_wiki.json"), "w") as f: json.dump(manifest, f, indent=1)
    print(json.dumps(manifest))

if __name__ == "__main__":
    main()
