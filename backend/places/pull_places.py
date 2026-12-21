#!/usr/bin/env python3
"""Pull named outdoor places for every US state from OpenStreetMap through Overpass mirrors: one request a state,
with pauses. Writes OUT/raw/US-XX.jsonl (one place a line) and can be stopped and started again: finished states
are skipped.

Python standard library only. Data: (c) OpenStreetMap contributors, ODbL: the app must show that credit.
Usage: python3 pull_places.py OUT [US-CA US-OR ...]
"""
import json, os, re, sys, time, urllib.parse, urllib.request

MIRRORS = ["https://overpass-api.de/api/interpreter", "https://overpass.private.coffee/api/interpreter",
           "https://maps.mail.ru/osm/tools/overpass/api/interpreter", "https://overpass.openstreetmap.fr/api/interpreter"]
AGENT = "Cursive-places/0.2 (one request a state, with pauses)"
STATES = ("CA OR WA NV AZ UT ID MT WY CO NM HI AK TX OK KS NE SD ND MN IA MO AR LA MS AL TN KY IL WI MI IN OH WV VA "
          "NC SC GA FL PA NY NJ DE MD CT RI MA VT NH ME").split()
# kind -> the OpenStreetMap filter that defines it. Named features only.
KINDS = {
    "peak": '["natural"="peak"]', "volcano": '["natural"="volcano"]', "view": '["tourism"="viewpoint"]',
    "waterfall": '["natural"="waterfall"]', "waterfall2": '["waterway"="waterfall"]',
    "hot_spring": '["natural"="hot_spring"]', "geyser": '["natural"="geyser"]', "arch": '["natural"="arch"]',
    "cave": '["natural"="cave_entrance"]', "beach": '["natural"="beach"]', "lighthouse": '["man_made"="lighthouse"]',
}
KEEP = ("name", "ele", "prominence", "height", "wikidata", "wikipedia", "wikimedia_commons", "image", "direction",
        "access", "description")

def query(state):
    parts = "".join(f' nwr{f}["name"](area.a);\n' for f in KINDS.values())
    return f'[out:json][timeout:600][maxsize:1073741824];\narea["ISO3166-2"="US-{state}"]["admin_level"="4"]->.a;\n(\n{parts});\nout center tags qt;'

def fetch(q, log):
    for attempt in range(8):
        url = MIRRORS[attempt % len(MIRRORS)]
        try:
            req = urllib.request.Request(url, data=urllib.parse.urlencode({"data": q}).encode(), headers={"User-Agent": AGENT})
            with urllib.request.urlopen(req, timeout=660) as r:
                j = json.loads(r.read())
            if "error" in (j.get("remark") or "").lower():
                raise RuntimeError(j["remark"][:160])
            return j["elements"], url
        except Exception as ex:
            log(f"  refused by {url.split('/')[2]}: {str(ex)[:120]}")
            time.sleep(min(90, 10 * (attempt + 1)))
    return None, None

def metres(v):
    if not v: return None
    s = v.strip().lower()
    feet = "ft" in s or "'" in s or "feet" in s
    s = re.sub(r"(?<=\d),(?=\d{3}\b)", "", s).replace(",", ".")
    m = re.match(r"-?\d+(\.\d+)?", s)
    if not m: return None
    x = float(m.group())
    x = x * 0.3048 if feet else x
    return round(x, 1) if -500 < x < 9000 else None

def kind(t):
    if t.get("natural") == "volcano": return "volcano"
    if t.get("natural") == "peak": return "peak"
    if t.get("natural") == "waterfall" or t.get("waterway") == "waterfall": return "waterfall"
    if t.get("natural") == "hot_spring": return "hot_spring"
    if t.get("natural") == "geyser": return "geyser"
    if t.get("natural") == "arch": return "arch"
    if t.get("natural") == "cave_entrance": return "cave"
    if t.get("natural") == "beach": return "beach"
    if t.get("man_made") == "lighthouse": return "lighthouse"
    if t.get("tourism") == "viewpoint": return "view"
    return None

def main():
    out = sys.argv[1]; states = [s.replace("US-", "") for s in sys.argv[2:]] or STATES
    os.makedirs(os.path.join(out, "raw"), exist_ok=True)
    logf = open(os.path.join(out, "pull.log"), "a")
    def log(s):
        print(s, flush=True); logf.write(s + "\n"); logf.flush()
    total = 0
    for i, st in enumerate(states, 1):
        path = os.path.join(out, "raw", f"US-{st}.jsonl")
        if os.path.exists(path):
            n = sum(1 for _ in open(path)); total += n; log(f"state {i}/{len(states)} US-{st}: {n} (already pulled)"); continue
        els, url = fetch(query(st), log)
        if els is None:
            log(f"state {i}/{len(states)} US-{st}: FAILED, run again later"); continue
        rows = []
        for e in els:
            t = e.get("tags") or {}; k = kind(t); name = (t.get("name") or "").strip()
            lat = e.get("lat", (e.get("center") or {}).get("lat")); lon = e.get("lon", (e.get("center") or {}).get("lon"))
            if not k or not name or lat is None or lon is None or len(name) > 200: continue
            if t.get("access") in ("private", "no"): continue          # never send people onto closed land
            tags = {x: t[x][:300] for x in KEEP if x in t and x != "name"}
            rows.append({"id": f"osm:{e['type']}/{e['id']}", "kind": k, "name": name, "lat": round(lat, 6), "lon": round(lon, 6),
                         "ele_m": metres(t.get("ele")), "region": f"US-{st}", "tags": tags})
        with open(path + ".part", "w") as f:
            for r in rows: f.write(json.dumps(r, ensure_ascii=False) + "\n")
        os.replace(path + ".part", path)
        total += len(rows); log(f"state {i}/{len(states)} US-{st}: {len(rows)} from {url.split('/')[2]}, {total} total")
        time.sleep(6)
    log(f"DONE {total} places")

if __name__ == "__main__":
    main()
