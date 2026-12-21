#!/usr/bin/env python3
"""Other English names for the pulled places that have a Wikipedia article (Wikidata "also known as"), so a search
for an older or second name finds the place: "Clingmans Dome" finds Kuwohi. Batched, with pauses; can be stopped
and started again.

Python standard library only. Usage: python3 enrich_aliases.py OUT    (after enrich_photos.py)
Writes OUT/aliases.json {Qid: [name, ...]} (at most 6 names of 3 to 60 characters each).
"""
import os, re, sys, time, urllib.parse
from enrich_photos import get, load, save

def main():
    out = sys.argv[1]
    wd, path = load(os.path.join(out, "wikidata.json")), os.path.join(out, "aliases.json")
    al = load(path)
    qids = sorted(q for q, v in wd.items() if (v.get("links") or 0) >= 1 and q not in al)
    print(f"{len(qids)} Wikidata entries to look up", flush=True)
    for i in range(0, len(qids), 250):
        batch = qids[i:i + 250]
        q = ('SELECT ?item (GROUP_CONCAT(DISTINCT ?alt; separator="|") AS ?alts) WHERE { VALUES ?item { '
             + " ".join("wd:" + x for x in batch) + ' } ?item skos:altLabel ?alt FILTER(LANG(?alt) = "en") } GROUP BY ?item')
        j = get("https://query.wikidata.org/sparql", urllib.parse.urlencode({"query": q, "format": "json"}).encode(),
                "application/sparql-results+json")
        if j is None: print("  batch failed; run again later", flush=True); break
        for x in batch: al[x] = []
        for b in j["results"]["bindings"]:
            names = [re.sub(r"\s+", " ", n).strip() for n in b["alts"]["value"].split("|")]
            al[b["item"]["value"].rsplit("/", 1)[1]] = [n for n in names if 3 <= len(n) <= 60 and re.search(r"[A-Za-z]{3}", n)][:6]
        save(path, al); print(f"  {min(i + 250, len(qids))}/{len(qids)}", flush=True); time.sleep(2)
    print("DONE", sum(1 for v in al.values() if v), "places with other names", flush=True)

if __name__ == "__main__":
    main()
