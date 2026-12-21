#!/usr/bin/env python3
"""Turn the pulled places and their photo data into SQL files the Supabase command-line tool can load.
One file per state (split under 3 MB), each ending with the scoring call for that state. Loading a file twice is
safe: rows are updated in place.

Usage: python3 build_sql.py OUT   ->  OUT/sql/NN_US-XX[_k].sql and OUT/manifest.json
"""
import glob, json, math, os, re, sys, urllib.parse
from enrich_photos import commons_name, load

LIMIT = 3 * 1024 * 1024
COLS = "(id, kind, name, lat, lon, ele_m, region, tags, photo_file, photo_author, photo_license, sitelinks)"
UPSERT = ("\non conflict (id) do update set kind = excluded.kind, name = excluded.name, lat = excluded.lat, lon = excluded.lon, "
          "ele_m = excluded.ele_m, region = excluded.region, tags = excluded.tags, photo_file = excluded.photo_file, "
          "photo_author = excluded.photo_author, photo_license = excluded.photo_license, sitelinks = excluded.sitelinks, "
          "updated_at = now();\n")

def lit(v):
    if v is None: return "null"
    if isinstance(v, (int, float)): return repr(v)
    return "'" + str(v).replace("'", "''") + "'"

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
    os.makedirs(os.path.join(out, "sql"), exist_ok=True)
    for old in glob.glob(os.path.join(out, "sql", "*.sql")): os.replace(old, old + ".old")
    seen, manifest, n_file = set(), {"regions": {}, "kinds": {}, "with_photo": 0, "known": 0, "total": 0, "files": []}, 0
    for path in sorted(glob.glob(os.path.join(out, "raw", "*.jsonl"))):
        region = os.path.basename(path)[:-6]; vals = []
        raw = [json.loads(l) for l in open(path)]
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
                        lit(p["author"] if p else None), lit(p["license"] if p else None), lit(links)]) + ")")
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
            name = f"{n_file:03d}_{region}" + (f"_{k + 1}" if len(chunks) > 1 else "") + ".sql"
            body = f"delete from public.places where region = {lit(region)};\n" if k == 0 else ""
            for i in range(0, len(c), 500):
                body += f"insert into public.places {COLS} values\n" + ",\n".join(c[i:i + 500]) + UPSERT
            if k == len(chunks) - 1: body += f"select private.score_places({lit(region)});\n"
            open(os.path.join(out, "sql", name), "w").write(body); manifest["files"].append(name)
    for old in glob.glob(os.path.join(out, "sql", "*.old")): os.remove(old)
    json.dump(manifest, open(os.path.join(out, "manifest.json"), "w"), indent=1)
    print(json.dumps({k: manifest[k] for k in ("total", "duplicates_dropped", "with_photo", "known", "kinds")}), len(manifest["files"]), "files")

if __name__ == "__main__":
    main()
