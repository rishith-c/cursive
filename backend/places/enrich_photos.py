#!/usr/bin/env python3
"""For the pulled places that have a Wikidata entry: look up its photo (Wikidata P18) and how many Wikipedia
languages write about it, then read each photo's licence and author from Wikimedia Commons. Keeps only photos
whose licence allows use with credit (public domain, CC0, CC BY, CC BY-SA) and that are at least 1000 px wide.
Batched, with pauses; can be stopped and started again.

Python standard library only. Usage: python3 enrich_photos.py OUT
Writes OUT/wikidata.json {Qid: {"file": name or null, "links": n}} and OUT/photos.json {file: {author, license, width}}.
"""
import glob, html, json, os, re, sys, time, urllib.parse, urllib.request

AGENT = "Cursive-places/0.2 (photo lookup, batched, with pauses)"
OK_LICENSE = re.compile(r"^(public domain|pd\b|cc0|cc[ -]by([ -]sa)?[ -]\d)", re.I)

def get(url, data=None, accept=None):
    h = {"User-Agent": AGENT}
    if accept: h["Accept"] = accept
    for attempt in range(6):
        try:
            with urllib.request.urlopen(urllib.request.Request(url, data=data, headers=h), timeout=90) as r:
                return json.loads(r.read())
        except Exception as ex:
            print(f"  retry {attempt + 1}: {str(ex)[:100]}", flush=True); time.sleep(8 * (attempt + 1))
    return None

def load(p):
    return json.load(open(p)) if os.path.exists(p) else {}

def save(p, d):
    with open(p + ".part", "w") as f: json.dump(d, f, ensure_ascii=False)
    os.replace(p + ".part", p)

def commons_name(v):
    """A wikimedia_commons or image tag -> a Commons file name, or None."""
    if not v: return None
    v = urllib.parse.unquote(v.strip())
    m = re.search(r"(?:^|/)File:(.+)$", v)
    return m.group(1).replace("_", " ") if m else None

def main():
    out = sys.argv[1]
    rows = [json.loads(l) for f in sorted(glob.glob(os.path.join(out, "raw", "*.jsonl"))) for l in open(f)]
    wd_path, ph_path = os.path.join(out, "wikidata.json"), os.path.join(out, "photos.json")
    wd, ph = load(wd_path), load(ph_path)

    qids = sorted({r["tags"]["wikidata"] for r in rows if re.fullmatch(r"Q\d+", r["tags"].get("wikidata", ""))} - set(wd))
    print(f"{len(rows)} places, {len(qids)} Wikidata entries to look up", flush=True)
    for i in range(0, len(qids), 250):
        batch = qids[i:i + 250]
        q = ("SELECT ?item (SAMPLE(?img) AS ?image) ?links WHERE { VALUES ?item { " + " ".join("wd:" + x for x in batch)
             + " } OPTIONAL { ?item wdt:P18 ?img } ?item wikibase:sitelinks ?links } GROUP BY ?item ?links")
        j = get("https://query.wikidata.org/sparql", urllib.parse.urlencode({"query": q, "format": "json"}).encode(),
                "application/sparql-results+json")
        if j is None: print("  Wikidata batch failed; run again later", flush=True); break
        seen = set()
        for b in j["results"]["bindings"]:
            qid = b["item"]["value"].rsplit("/", 1)[1]; seen.add(qid)
            img = b.get("image", {}).get("value")
            name = urllib.parse.unquote(img.rsplit("/Special:FilePath/", 1)[1]).replace("_", " ") if img and "/Special:FilePath/" in img else None
            wd[qid] = {"file": name, "links": int(b["links"]["value"])}
        for qid in batch:
            if qid not in seen: wd[qid] = {"file": None, "links": 0}
        save(wd_path, wd); print(f"  Wikidata {min(i + 250, len(qids))}/{len(qids)}", flush=True); time.sleep(2)

    files = {v["file"] for v in wd.values() if v.get("file")}
    for r in rows:
        for k in ("wikimedia_commons", "image"):
            n = commons_name(r["tags"].get(k))
            if n: files.add(n)
    todo = sorted(files - set(ph))
    print(f"{len(files)} photos named, {len(todo)} to check on Commons", flush=True)
    for i in range(0, len(todo), 50):
        batch = todo[i:i + 50]
        url = "https://commons.wikimedia.org/w/api.php?" + urllib.parse.urlencode({
            "action": "query", "format": "json", "prop": "imageinfo", "iiprop": "extmetadata|size|mime",
            "iiextmetadatafilter": "LicenseShortName|Artist", "titles": "|".join("File:" + n for n in batch)})
        j = get(url)
        if j is None: print("  Commons batch failed; run again later", flush=True); break
        norm = {n["to"]: n["from"] for n in j["query"].get("normalized", [])}
        got = set()
        for p in j["query"].get("pages", {}).values():
            title = norm.get(p.get("title", ""), p.get("title", ""))
            name = title[5:] if title.startswith("File:") else title
            got.add(name)
            ii = (p.get("imageinfo") or [None])[0]
            if not ii: ph[name] = None; continue
            em = ii.get("extmetadata") or {}
            lic = (em.get("LicenseShortName") or {}).get("value", "").strip()
            artist = re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", (em.get("Artist") or {}).get("value", "")))).strip()[:80]
            ok = bool(OK_LICENSE.match(lic)) and ii.get("width", 0) >= 1000 and ii.get("mime") in ("image/jpeg", "image/png")
            ph[name] = {"author": artist or "Unknown", "license": lic, "width": ii.get("width")} if ok else None
        for n in batch:
            if n not in got: ph[n] = None
        save(ph_path, ph); print(f"  Commons {min(i + 50, len(todo))}/{len(todo)}", flush=True); time.sleep(1.5)
    usable = sum(1 for v in ph.values() if v)
    print(f"DONE wikidata {len(wd)}, photos checked {len(ph)}, usable {usable}", flush=True)

if __name__ == "__main__":
    main()
