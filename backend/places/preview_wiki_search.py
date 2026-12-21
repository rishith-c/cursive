#!/usr/bin/env python3
"""What search_places would return near each city, hidden first and with no words, before and after the load of the
Wikipedia/Wikidata/Wikivoyage places. Worked out from the files alone: it does not touch the database.

Usage: python3 preview_wiki_search.py OUT [city ...] [--top=10]      cities are keys of CITIES, default all

It follows the newest migration: quality as score_places() sets it for the OSM rows (a photo counts only with a
licensed file in photos.json), rank = 0.65 quality + 0.35 (1 - km / 100), +0.08 for a place not known, -0.10 for a
known one (5 or more Wikipedia languages), radius 100 km. "After" adds the rows build_sql_wiki.py would insert, and
gives the OSM rows it would update their language count and town label. If search_places changes, change this.
"""
import math, re, sys
import build_sql_wiki as b
from enrich_photos import commons_name, load
from find_places_wiki import CITIES, km

def num(v):
    m = re.match(r"[0-9]+(\.[0-9]+)?", v or ""); return float(m.group(0)) if m else None

def osm_quality(r, peaks, wd, ph, more_links):
    """(quality, known) of an OSM row, as score_places() gives them."""
    t = r["tags"]; w = wd.get(t.get("wikidata", ""), {})
    file = next((x for x in (w.get("file"), commons_name(t.get("wikimedia_commons")), commons_name(t.get("image"))) if x and ph.get(x)), None)
    links = max((w.get("links") if w else (1 if t.get("wikipedia") else None)) or 0, more_links)
    k = r["kind"]
    if k in ("peak", "volcano"):
        if r["ele_m"] is None: q = 0.20
        else:
            near = [(km(r["lat"], r["lon"], p["lat"], p["lon"]), p) for p in peaks if p is not r and abs(p["lat"] - r["lat"]) < 0.28]
            near = [(d, p) for d, p in near if d <= 30]
            iso = min([d for d, p in near if p["ele_m"] is not None and p["ele_m"] > r["ele_m"]], default=30)
            q = 0.25 + 0.50 * math.sqrt(min(iso, 30) / 30) * max(min(1, len(near) / 8), 1 if links >= 5 else 0, 1 if (num(t.get("prominence")) or 0) >= 150 else 0)
    elif k == "waterfall": q = 0.40 + 0.35 * min(1, num(t.get("height")) / 60) if num(t.get("height")) is not None else 0.45
    elif k == "geyser": q = 0.65
    elif k in ("hot_spring", "arch"): q = 0.60
    elif k == "lighthouse": q = 0.55
    elif k == "view": q = 0.40 + (0.10 if {"wikidata", "wikipedia", "description"} & set(t) else 0) + (0.05 if {"ele", "direction"} & set(t) else 0)
    elif k == "beach": q = 0.50
    else: q = 0.45
    return min(1, q + (0.20 if file else 0)), links >= 5

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out, cities = args[0], args[1:] or list(CITIES)
    top = int(next((a.split("=")[1] for a in sys.argv if a.startswith("--top=")), 10))
    new, merged = b.rows_for_load(out)[:2]
    links, label = {m[0]: m[1] for m in merged}, {m[0]: m[3] for m in merged if m[3]}
    osm = b.loaded_osm(out); wd, ph = load(out + "/wikidata.json"), load(out + "/photos.json")
    for city in cities:
        lat, lon, _ = CITIES[city]
        around = [r for r in osm.values() if abs(r["lat"] - lat) < 1.3 and km(lat, lon, r["lat"], r["lon"]) <= 135]
        peaks = [r for r in around if r["kind"] in ("peak", "volcano")]
        def rank(q, known, d): return 0.65 * q + 0.35 * (1 - d / 100) + (-0.10 if known else 0.08)
        before, after = [], []
        for r in around:
            d = km(lat, lon, r["lat"], r["lon"])
            if d > 100: continue
            q, known = osm_quality(r, peaks, wd, ph, 0); before.append((rank(q, known, d), " ", r["kind"], r["name"], d, q))
            q, known = osm_quality(r, peaks, wd, ph, links.get(r["id"], 0)); after.append((rank(q, known, d), " ", r["kind"], label.get(r["id"], r["name"]), d, q))
        n_osm = len(after)
        for r in new:
            d = km(lat, lon, r["lat"], r["lon"])
            if d <= 100: after.append((rank(r["quality"], r["known"], d), "+", r["kind"], r["name"], d, r["quality"]))
        before.sort(key=lambda x: -x[0]); after.sort(key=lambda x: -x[0])
        print(f"\n{city}: {n_osm} places within 100 km now, {len(after) - n_osm} more after the load; new ones (+) in the top {top}: "
              f"{sum(1 for x in after[:top] if x[1] == '+')}, in the top 30: {sum(1 for x in after[:30] if x[1] == '+')}")
        for title, rows in (("now", before), ("after", after)):
            print(f"  {title}:")
            for i, (s, mark, kind, name, d, q) in enumerate(rows[:top], 1): print(f"   {i:2}. {mark}{name} ({kind}, {d:.0f} km) quality {q:.2f} rank {s:.3f}")

if __name__ == "__main__":
    main()
