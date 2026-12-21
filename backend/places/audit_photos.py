#!/usr/bin/env python3
"""Draw a fixed random sample of admitted pictures, spread over admit rules and kinds of place, and print what a
reader needs to judge "does this picture really show the place": the place, the file's title, its categories
and its description, all as Wikimedia Commons answered find_photos.py (read from its --cache file; no new calls).

Usage: python3 audit_photos.py OUT CACHE [N=30] [SEED=1]
"""
import collections, html, json, os, random, re, sys
from enrich_photos import load
from find_photos import old_file, read_rows, read_wiki

def main():
    out, cache = sys.argv[1], sys.argv[2]
    n, seed = int(sys.argv[3]) if len(sys.argv) > 3 else 30, int(sys.argv[4]) if len(sys.argv) > 4 else 1
    p2 = json.load(open(os.path.join(out, "photos2.json")))
    rows = {r["id"]: r for r in read_rows(out) + read_wiki(out)}
    pages = {}
    for l in open(cache):
        for pg in ((json.loads(l)[1].get("query") or {}).get("pages") or {}).values():
            if pg.get("imageinfo"): pages[pg["title"][5:]] = pg["imageinfo"][0].get("extmetadata") or {}
    groups = collections.defaultdict(list)                       # (rule, kind) -> [(place id, picture)]
    for pid, pics in sorted(p2.items()):
        for i, p in enumerate(pics): groups[(p["rule"], rows[pid]["kind"])].append((pid, i, p))
    rng, picked = random.Random(seed), []
    for k in sorted(groups): rng.shuffle(groups[k])
    if "new" in sys.argv[5:]:                                    # plain random: the picture the app would show, for places that had none
        wd, ph = load(os.path.join(out, "wikidata.json")), load(os.path.join(out, "photos.json"))
        firsts = [(pid, 0, pics[0]) for pid, pics in sorted(p2.items()) if pics and not old_file(rows[pid], wd, ph)]
        picked, groups = rng.sample(firsts, min(n, len(firsts))), {}
    while len(picked) < n and any(groups.values()):               # one from each group in turn
        for k in sorted(groups):
            if groups[k] and len(picked) < n: picked.append(groups[k].pop())
    text = lambda v: re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", v or ""))).strip()
    for j, (pid, i, p) in enumerate(picked, 1):
        r, em = rows[pid], pages.get(p["file"], {})
        print(f"\n{j}. {r['name']} ({r['kind']}, {r['region']}, {r['lat']:.4f},{r['lon']:.4f}, {r['tags'].get('wikidata', 'no Qid')})  rule: {p['rule']}  place's picture #{i + 1}")
        print(f"   file: {p['file']}  ({p['width']}x{p['height']}, {p['license']}, {p['author']})\n   page: {p['page']}")
        print(f"   categories: {text((em.get('Categories') or {}).get('value')).replace('|', ' | ')[:400]}")
        print(f"   description: {text((em.get('ImageDescription') or {}).get('value'))[:400]}")

if __name__ == "__main__":
    main()
