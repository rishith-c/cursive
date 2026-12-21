#!/usr/bin/env python3
"""Pull California peaks (with height), viewpoints and waterfalls from OpenStreetMap through an Overpass mirror,
in 1-degree tiles with polite pauses, and write SQL insert files under 900 KB each.

Python standard library only. Data: (c) OpenStreetMap contributors, ODbL: the app must show that credit.
Usage: python3 pull_ca_places.py OUTDIR
"""
import json, os, re, sys, time, urllib.parse, urllib.request

MIRRORS = ["https://overpass-api.de/api/interpreter", "https://maps.mail.ru/osm/tools/overpass/api/interpreter",
           "https://overpass.openstreetmap.fr/api/interpreter", "https://overpass.private.coffee/api/interpreter",
           "https://overpass.kumi.systems/api/interpreter"]
AGENT = "Cursive-prototype/0.1 (one-off California import; polite tiles)"
SOUTH, NORTH, WEST, EAST = 32, 42, -125, -114
LIMIT = 900 * 1024

def query(s, w, n, e):
    b = f"({s},{w},{n},{e})"
    return f"""[out:json][timeout:120];
area["ISO3166-2"="US-CA"]->.ca;
(node["natural"="peak"]["ele"]["name"](area.ca){b};
 node["tourism"="viewpoint"]["name"](area.ca){b};
 node["natural"="waterfall"]["name"](area.ca){b};
 node["waterway"="waterfall"]["name"](area.ca){b};);
out body qt;"""

def fetch(q, log):
    for attempt in range(8):
        url = MIRRORS[attempt % len(MIRRORS)]
        try:
            req = urllib.request.Request(url, data=urllib.parse.urlencode({"data": q}).encode(), headers={"User-Agent": AGENT})
            with urllib.request.urlopen(req, timeout=180) as r:
                body = r.read()
            j = json.loads(body)
            if "error" in (j.get("remark") or "").lower():
                raise RuntimeError(j["remark"][:160])
            return j["elements"], url
        except Exception as ex:
            log.append(f"{url}: {str(ex)[:160]}")
            time.sleep(min(60, 5 * 2 ** (attempt // len(MIRRORS))))
    return None, None

def metres(v):
    if not v: return None
    s = v.strip().lower()
    feet = "ft" in s or "'" in s
    s = re.sub(r"(?<=\d),(?=\d{3}\b)", "", s).replace(",", ".")
    m = re.match(r"-?\d+(\.\d+)?", s)
    if not m: return None
    x = float(m.group())
    return round(x * 0.3048 if feet else x, 1)

def kind(t):
    if t.get("natural") == "peak": return "peak"
    if t.get("tourism") == "viewpoint": return "view"
    return "waterfall"

def sql(v):
    if v is None: return "null"
    if isinstance(v, (int, float)): return repr(v)
    return "'" + str(v).replace("'", "''") + "'"

def main(out):
    os.makedirs(out, exist_ok=True)
    rows, log, tiles = {}, [], []
    for s in range(SOUTH, NORTH):
        for w in range(WEST, EAST):
            tiles.append((s, w, s + 1, w + 1))
    for i, (s, w, n, e) in enumerate(tiles):
        els, used = fetch(query(s, w, n, e), log)
        if els is None:
            print(f"tile {i+1}/{len(tiles)} {s},{w}: every mirror refused", flush=True)
            if i < 3 and not rows:
                print("Stopping: every mirror refuses.\n" + "\n".join(log[-10:])); sys.exit(2)
            continue
        for el in els:
            t = el.get("tags", {})
            keep = {k: t[k] for k in ("name", "ele", "prominence", "wikipedia", "wikidata", "wikimedia_commons", "image") if k in t}
            rows[f"osm:node/{el['id']}"] = (kind(t), t.get("name"), el["lat"], el["lon"], metres(t.get("ele")), keep)
        print(f"tile {i+1}/{len(tiles)} {s},{w}: {len(els)} from {used.split('/')[2]}, {len(rows)} total", flush=True)
        time.sleep(4)
    head = "insert into places (id, kind, name, lat, lon, ele_m, tags) values\n"
    tail = "\non conflict (id) do nothing;\n"
    part, size, n, files = [], 0, 1, []
    def flush():
        nonlocal part, size, n
        if not part: return
        path = os.path.join(out, f"places_{n:03d}.sql")
        with open(path, "w") as f:
            for k in range(0, len(part), 400):
                f.write(head + ",\n".join(part[k:k+400]) + tail)
        files.append(path); part, size, n = [], 0, n + 1
    for pid, (k, name, lat, lon, ele, tags) in sorted(rows.items()):
        line = f"({sql(pid)},{sql(k)},{sql(name)},{lat},{lon},{sql(ele)},{sql(json.dumps(tags, ensure_ascii=False))}::jsonb)"
        if size + len(line.encode()) + 400 > LIMIT * 0.97: flush()
        part.append(line); size += len(line.encode()) + 2 + (len(head) + len(tail)) / 400
    flush()
    kinds = {}
    for r in rows.values(): kinds[r[0]] = kinds.get(r[0], 0) + 1
    print(json.dumps({"places": len(rows), "kinds": kinds, "files": [os.path.basename(f) for f in files],
                      "largest_kb": max((os.path.getsize(f) // 1024 for f in files), default=0), "refusals": len(log)}))

if __name__ == "__main__":
    main(sys.argv[1] if len(sys.argv) > 1 else ".")
