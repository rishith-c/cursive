#!/usr/bin/env python3
"""Turn the pulled places and their photo data into SQL files the Supabase command-line tool can load.
One file per state (split under 3 MB), each ending with the scoring call for that state. Loading a file twice is
safe: rows are updated in place.

Usage: python3 build_sql.py OUT   ->  OUT/sql/NN_US-XX[_k].sql and OUT/manifest.json
The delete names source = 'osm', a column that OUT/sql_wiki/000_prepare (from build_sql_wiki.py) adds: load that first.
"""
import glob, hashlib, json, math, os, re, sys, urllib.parse
from enrich_photos import commons_name, load

LIMIT = 3 * 1024 * 1024
COLS = "(id, kind, name, lat, lon, ele_m, region, tags, photo_file, photo_author, photo_license, sitelinks, alt_names)"
UPSERT = ("\non conflict (id) do update set kind = excluded.kind, name = excluded.name, lat = excluded.lat, lon = excluded.lon, "
          "ele_m = excluded.ele_m, region = excluded.region, tags = excluded.tags, photo_file = excluded.photo_file, "
          "photo_author = excluded.photo_author, photo_license = excluded.photo_license, sitelinks = excluded.sitelinks, "
          "alt_names = excluded.alt_names, "
          "updated_at = now();\n")

def lit(v):
    if v is None: return "null"
    if isinstance(v, (int, float)): return repr(v)
    return "'" + str(v).replace("'", "''") + "'"

# Map entries that are not places anyone would call a gem. JUNK applies to every kind; SOFT only to viewpoints,
# beaches and hot springs, where the map holds many commercial or utility pins; a viewpoint or beach whose whole
# name is kind words ("Observation Deck", "Swim Beach") and that has no Wikidata entry is dropped too.
JUNK = re.compile(r"\b(landfill|trashmore|slag|sledding|snowboarding|webcam|substation)\b", re.I)
SOFT = re.compile(r"\b(parking|interchange|terminal|spillway|launch|club|spa|palace|plaza|rooftop|lounge|hotel|casino|golf|sighting)\b", re.I)
KIND_WORDS = set("the a no public swim swimming beach view views viewpoint overlook lookout vista scenic point observation "
                 "deck tourist area access photo spot".split())

def junk(r):
    name, soft = r["name"], r["kind"] in ("view", "beach", "hot_spring")
    if JUNK.search(name) or (soft and SOFT.search(name)): return True
    words = re.findall(r"[a-z]+", name.lower())
    return r["kind"] in ("view", "beach") and "wikidata" not in r["tags"] and all(w in KIND_WORDS for w in words)

def other_names(name, names):
    """Other English names, lower case, joined by " | ", or None."""
    seen, out = {re.sub(r"[^a-z0-9]+", " ", name.lower()).strip()}, []
    for n in names or []:
        k = re.sub(r"[^a-z0-9]+", " ", n.lower()).strip()
        if len(k) >= 3 and k not in seen: seen.add(k); out.append(k)
    return " | ".join(out) or None

def base(name):
    return re.sub(r"\s*\(.*?\)\s*", " ", name).strip().lower()

def drop_duplicates(rows, wd, ph):
    """The map often holds one place twice (a node and an outline, or a sub-area in brackets). Of places of the same
    kind with the same name less than 1 km apart, keep one: with a photo first, then with a Wikidata entry."""
    def rank(r):
        t = r["tags"]; f = wd.get(t.get("wikidata", ""), {}).get("file")
        return (0 if (f and ph.get(f)) else 1, 0 if "wikidata" in t else 1, len(r["name"]), r["id"])
    kept, groups = [], {}
    for r in sorted(rows, key=rank):
        g = groups.setdefault((r["kind"], base(r["name"])), [])
        near = any(math.hypot((r["lat"] - k["lat"]) * 111.0, (r["lon"] - k["lon"]) * 111.0 * math.cos(math.radians(r["lat"]))) < 1.0 for k in g)
        if not near: g.append(r); kept.append(r)
    return kept

def main():
    out = sys.argv[1]
    wd, ph = load(os.path.join(out, "wikidata.json")), load(os.path.join(out, "photos.json"))
    al = load(os.path.join(out, "aliases.json"))
    os.makedirs(os.path.join(out, "sql"), exist_ok=True)
    for old in glob.glob(os.path.join(out, "sql", "*.sql")): os.replace(old, old + ".old")
    seen, manifest, n_file = set(), {"regions": {}, "kinds": {}, "with_photo": 0, "known": 0, "total": 0, "files": []}, 0
    for path in sorted(glob.glob(os.path.join(out, "raw", "*.jsonl"))):
        region = os.path.basename(path)[:-6]; vals = []
        every = [json.loads(l) for l in open(path)]
        raw = [r for r in every if not junk(r)]
        manifest["junk_dropped"] = manifest.get("junk_dropped", 0) + len(every) - len(raw)
        rows = drop_duplicates(raw, wd, ph)
        manifest["duplicates_dropped"] = manifest.get("duplicates_dropped", 0) + len(raw) - len(rows)
        for r in rows:
            if r["id"] in seen: continue
            seen.add(r["id"]); t = r["tags"]
            w = wd.get(t.get("wikidata", ""), {})
            file = next((f for f in (w.get("file"), commons_name(t.get("wikimedia_commons")), commons_name(t.get("image"))) if f and ph.get(f)), None)
            p = ph.get(file) if file else None
            links = w.get("links") if w else (1 if t.get("wikipedia") else None)
            vals.append("(" + ", ".join([lit(r["id"]), lit(r["kind"]), lit(r["name"]), lit(r["lat"]), lit(r["lon"]), lit(r["ele_m"]),
                        lit(r["region"]), lit(json.dumps(t, ensure_ascii=False)) + "::jsonb", lit(file),
                        lit(p["author"] if p else None), lit(p["license"] if p else None), lit(links),
                        lit(other_names(r["name"], al.get(t.get("wikidata", ""))))]) + ")")
            manifest["other_names"] = manifest.get("other_names", 0) + bool(other_names(r["name"], al.get(t.get("wikidata", ""))))
            manifest["kinds"][r["kind"]] = manifest["kinds"].get(r["kind"], 0) + 1
            manifest["with_photo"] += bool(file); manifest["known"] += (links or 0) >= 5
        manifest["regions"][region] = len(vals); manifest["total"] += len(vals)
        chunks, cur, size = [], [], 0
        for v in vals:
            if size + len(v.encode()) > LIMIT and cur: chunks.append(cur); cur, size = [], 0
            cur.append(v); size += len(v.encode()) + 2
        if cur: chunks.append(cur)
        for k, c in enumerate(chunks):
            n_file += 1
            # only this source's rows: places from other sources (build_sql_wiki.py) live in the same regions
            body = f"delete from public.places where region = {lit(region)} and source = 'osm';\n" if k == 0 else ""
            for i in range(0, len(c), 500):
                body += f"insert into public.places {COLS} values\n" + ",\n".join(c[i:i + 500]) + UPSERT
            if k == len(chunks) - 1: body += f"select private.score_places({lit(region)});\n"
            # the content hash is in the name: the Supabase tool skips a changed file it has seen under the same name
            name = (f"{n_file:03d}_{region}" + (f"_{k + 1}" if len(chunks) > 1 else "") + "_"
                    + hashlib.sha256(body.encode()).hexdigest()[:8] + ".sql")
            open(os.path.join(out, "sql", name), "w").write(body); manifest["files"].append(name)
    for old in glob.glob(os.path.join(out, "sql", "*.old")): os.remove(old)
    json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=1)
    print(json.dumps({k: manifest[k] for k in ("total", "junk_dropped", "duplicates_dropped", "with_photo", "known", "other_names", "kinds")}), len(manifest["files"]), "files")

if __name__ == "__main__":
    main()
