"""Per city: places with a picture before and after: python3 city_report.py OUT [KM=150] [BEST=10]
Counts the places the loader keeps plus the loaded Wikipedia places. "New" = no picture before, one found now."""
import os, sys
from enrich_photos import load
from build_sql import drop_duplicates, junk
from cities import CITIES
from find_photos import RULE, km, old_file, read_rows, read_wiki

def main():
    out, d, best = sys.argv[1], float(sys.argv[2]) if len(sys.argv) > 2 else 150.0, int(sys.argv[3]) if len(sys.argv) > 3 else 10
    wd, ph, p2 = load(os.path.join(out, "wikidata.json")), load(os.path.join(out, "photos.json")), load(os.path.join(out, "photos2.json"))
    done = set(load(os.path.join(out, "photos2.progress.json")).get("done", []))
    rows = drop_duplicates([r for r in read_rows(out) if not junk(r)], wd, ph) + read_wiki(out)
    rank = lambda r: (-RULE.get(p2[r["id"]][0]["rule"], 0), -p2[r["id"]][0]["width"] * p2[r["id"]][0]["height"])
    for name, lat, lon in CITIES:
        c = [r for r in rows if km(lat, lon, r["lat"], r["lon"]) <= d]
        had = [r for r in c if old_file(r, wd, ph)]; miss = [r for r in c if not old_file(r, wd, ph)]
        looked = [r for r in miss if r["id"] in done]; new = [r for r in looked if p2.get(r["id"])]
        if not looked: print(f"{name}: {len(c)} places, {len(had)} with a picture, not searched yet"); continue
        print(f"{name}: {len(c)} places; with a picture before {len(had)}, after {len(had) + len(new)}"
              f" ({len(looked)} of the {len(miss)} without one searched, {len(new)} found)")
        for r in sorted(new, key=rank)[:best]:
            p = p2[r["id"]][0]; print(f"    {r['name']} ({r['kind']}) | {p['file']} | {p['author']} | {p['license']} | {p['rule']}")

if __name__ == "__main__":
    main()
