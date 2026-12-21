#!/usr/bin/env python3
"""Second source of places: scenic outdoor places near a point, found through Wikipedia, Wikidata and Wikivoyage
and admitted only when OpenStreetMap shows a public feature of that name. A place must be one spot you can go to:
a river, valley or ridge comes in as the mapped park, trail or viewpoint named after it; long trails, offshore
lighthouses and islands with no way across are held. Facts only (names, coordinates, ids,
kinds, counts); no article text and no pictures are stored, in the output or in the cache.

Python standard library only. Batched, with pauses (one Wikimedia call every 13 s); can be stopped and started
again (finished steps are read from CACHE). Stops on a 403 or on a second 429 and says so.
Usage: python3 find_places_wiki.py OUT CACHE [city ...] [--radius=100]   find places; cities are keys of CITIES, default all
       python3 find_places_wiki.py OUT CACHE --top [city ...]            print the top 8 "hidden first" for each city
Reads OUT/raw/US-*.jsonl (from pull_places.py). Writes OUT/wiki_places.jsonl (admitted) and OUT/wiki_held.jsonl (held,
each with its reason); everything else it keeps is in CACHE. Nothing here touches the database.
An admitted row also says whether it is good enough to load: "bar" is null, or "rule: why" for the first rule of the
bar it fails (section 4b); "at" holds what the map shows there, "country" and "region" what Wikidata says (asked only
for rows that pass the other rules, in at most 15 calls, one a minute; kept in CACHE/wd_where.json).
OUT/wiki_review.jsonl lists, best first, the places a later round with outlines and car parks should look at again.
With --cache-only Wikidata is not asked: a place whose country is not in the cache stays below the bar.
Data: Wikipedia, Wikivoyage (CC BY-SA), Wikidata (CC0), (c) OpenStreetMap contributors (ODbL).
"""
import glob, gzip, http.client, json, math, os, re, sys, time, unicodedata, urllib.error, urllib.parse, urllib.request

AGENT = "places-lookup/0.3 (batched, with pauses)"
WP, WV = "https://en.wikipedia.org/w/api.php", "https://en.wikivoyage.org/w/api.php"
SPARQL = "https://query.wikidata.org/sparql"
# The main Overpass server first. The second is asked only when the first cannot be reached at all (no HTTP answer);
# after a 403 or 429 nothing else is tried.
OVERPASS = ["https://overpass-api.de/api/interpreter", "https://overpass.openstreetmap.fr/api/interpreter"]
# Wikimedia allows a client with no contact in its User-Agent 10 requests a minute, and this Mac shares that with
# another job: one call every 13 s, counted over all Wikimedia hosts together. Overpass: 30 s between calls.
PAUSE = {"wikimedia": 13, "overpass-api.de": 30, "overpass.openstreetmap.fr": 30}
STATE = {"last": {}, "count": {}, "refusals": [], "cache": None}

class Refused(Exception):
    """A server said no: a 403, or a second 429 (the first is waited out). The run stops, and so does the next one."""

class NoAnswer(Exception):
    """A server could not be reached, or kept failing with a 5xx."""

def load(p, default=None):
    return json.load(open(p)) if os.path.exists(p) else ({} if default is None else default)

def save(p, d):
    with open(p + ".part", "w") as f: json.dump(d, f, ensure_ascii=False)
    os.replace(p + ".part", p)

def save_counts():
    if STATE["cache"]:
        save(os.path.join(STATE["cache"], "requests.json"), {k: STATE[k] for k in ("count", "refusals", "last")})

def request(url, params, post=False, accept=None, timeout=180, tries=5):
    """One polite request: the pause, gzip, maxlag waits, back-off on 5xx. Returns the body as text."""
    host = urllib.parse.urlsplit(url).netloc
    slot = "wikimedia" if host.endswith((".wikipedia.org", ".wikivoyage.org", ".wikidata.org", ".wikimedia.org")) else host
    body = urllib.parse.urlencode(params)
    head = {"User-Agent": AGENT, "Accept-Encoding": "gzip"}
    if accept: head["Accept"] = accept
    why = ""
    for attempt in range(tries):
        if any(r["code"] == 403 for r in STATE["refusals"]) or sum(1 for r in STATE["refusals"] if not r.get("before_limit")) >= 2:
            raise Refused("stopped earlier on a refusal (see requests.json); not asking again")
        wait = PAUSE[slot] - (time.time() - STATE["last"].get(slot, 0))
        if wait > 0: time.sleep(wait)
        STATE["count"][host] = STATE["count"].get(host, 0) + 1; STATE["last"][slot] = time.time()
        try:
            req = urllib.request.Request(url if post else url + "?" + body, data=body.encode() if post else None, headers=head)
            with urllib.request.urlopen(req, timeout=timeout) as r:
                raw = r.read(); lag = r.headers.get("Retry-After")
                if r.headers.get("Content-Encoding") == "gzip": raw = gzip.decompress(raw)
            text = raw.decode("utf-8", "replace")
            if text.startswith('{"error":{"code":"maxlag"'):          # the servers are busy: wait, this is not a refusal
                why = "maxlag"; time.sleep(min(60, int(lag or 5) + 1)); continue
            return text
        except urllib.error.HTTPError as ex:
            why = f"HTTP {ex.code}"
            if ex.code in (403, 429):
                after = ex.headers.get("Retry-After")
                STATE["refusals"].append({"host": host, "code": ex.code, "at": time.strftime("%Y-%m-%d %H:%M:%S"), "retry_after": after})
                save_counts()
                if ex.code == 403: raise Refused(f"403 from {host}")
                if sum(1 for r in STATE["refusals"] if not r.get("before_limit")) >= 2: raise Refused(f"second 429, from {host}")
                time.sleep(min(900, max(120, int(after) if (after or "").isdigit() else 0))); continue
            if ex.code < 500: raise
            time.sleep(20 * (attempt + 1))
        except (urllib.error.URLError, TimeoutError, ConnectionError, http.client.HTTPException) as ex:
            why = str(getattr(ex, "reason", ex))[:80] or type(ex).__name__; time.sleep(5 * (attempt + 1))
    raise NoAnswer(f"{host}: {why} ({tries} tries)")

def api(url, **params):
    return json.loads(request(url, dict(params, format="json", formatversion=2, maxlag=5)))

def sparql(q, tries=5):
    j = json.loads(request(SPARQL, {"query": q, "format": "json"}, post=True, accept="application/sparql-results+json", tries=tries))
    return [{k: v["value"] for k, v in b.items()} for b in j["results"]["bindings"]]

# Wikidata classes. A place is kept when one of its "instance of" classes is, or is a subclass of, an ALLOW class
# and none is, or is a subclass of, a DENY class. Every id below was checked against its English label on
# 2026-12-21. The order of ALLOW decides the kind when several fit (first wins); a class that is itself in the
# list keeps its own kind. Wikidata puts "urban park" under "garden", so plain gardens come after parks.
ALLOW = [
    ("waterfall", "Q34038 waterfall"), ("view", "Q6017969 scenic viewpoint"), ("beach", "Q40080 beach"), ("pier", "Q863454 pier"),
    ("lighthouse", "Q39715 lighthouse"),
    ("garden", "Q167346 botanical garden|Q272231 arboretum|Q1759852 sculpture garden|Q135900309 art park"),
    ("trail", "Q628179 trail|Q2143825 hiking trail|Q2116321 rail trail|Q249565 greenway|Q11111030 boardwalk|Q93338609 boardwalk|"
              "Q88372 esplanade|Q787113 promenade|Q3352369 footpath|Q13405588 long-distance trail|Q12670591 shared-use path|"
              "Q2293148 sculpture trail"),
    ("park", "Q22698 park|Q22746 urban park|Q1761072 state park|Q46169 national park|Q5177940 county park|Q6063204 regional park|"
             "Q6553474 linear park|Q338112 recreation area|Q113033132 state recreation area|Q22652 urban green space"),
    ("nature_reserve", "Q179049 nature reserve|Q1377575 wildlife refuge|Q2714144 bird sanctuary|"
                       "Q8001309 wildlife management area|Q936257 conservation area|Q4421 forest|Q2324919 state forest|"
                       "Q194281 prairie|Q1006733 grassland|Q16761700 nature center"),
    ("garden", "Q1107656 garden"),
    ("wetland", "Q170321 wetland|Q166735 swamp|Q30198 marsh|Q29925 salt marsh|Q47053 estuary"),
    ("hill", "Q54050 hill|Q8502 mountain|Q107679 cliff|Q740445 mountain ridge|Q25391 dune|Q8072 volcano"),
    ("cape", "Q185113 cape|Q191992 headland|Q34763 peninsula"),
    ("canyon", "Q150784 canyon|Q39816 valley|Q2042028 ravine"),
    ("cave", "Q35509 cave|Q1052919 sea cave"), ("arch", "Q954501 natural arch"), ("spring", "Q124714 spring|Q177380 hot spring"),
    ("island", "Q23442 island"),
    ("lake", "Q23397 lake|Q131681 reservoir|Q12719646 pond|Q187223 lagoon|Q39594 bay|Q209333 oxbow lake"),
    ("river", "Q4022 river|Q47521 stream|Q812585 bayou|Q1437299 creek|Q12284 canal"),
    ("bridge", "Q12280 bridge"),
    ("historic_site", "Q839954 archaeological site|Q4895508 battlefield|Q1785071 fort|Q109607 ruins|Q1081138 historic site|Q1584134 mound"),
    ("nature_reserve", "Q473972 protected area"),                   # last: a national historic site is a historic site first
]
# DENY rules a thing out whatever else it is. SOFT rules it out only when it has no clean scenic class of its own:
# Fort Tryon Park is an "urban park", a former "military base" and a "historic district", and stays a park.
DENY = ("Q1048525 golf course|Q1137210 country club|Q3681673 private club|Q1855011 yacht club|Q1236680 gentlemen's club|Q988108 club|"
        "Q194195 amusement park|Q2416723 theme park|Q43501 zoo|Q740326 water park|Q27686 hotel|Q11707 restaurant|Q187456 bar|"
        "Q212198 pub|Q622425 nightclub|Q11315 shopping center|Q31374404 shopping mall|Q3914 school|Q3918 university|Q189004 college|"
        "Q2385804 educational institution|Q39614 cemetery|Q177305 observation deck|Q1440300 observation tower|Q11303 skyscraper|"
        "Q133215 casino|Q1248784 airport|Q40357 prison|Q1777138 race track|Q130003 ski resort|Q875157 resort|Q12323 dam|"
        "Q152810 landfill|Q721207 marina|Q4830453 business")
SOFT = ("Q1076486 sports venue|Q483110 stadium|Q245016 military base|Q33506 museum|Q909906 skatepark|Q11875349 playground|"
        "Q38516 dog park|Q15243209 historic district|Q2087181 historic house museum")
ROOT_KIND = [(x.split()[0], k) for k, ids in ALLOW for x in ids.split("|")]                # in order: (root id, kind)
KIND_OF = dict(ROOT_KIND)
ORDER = {r: n for n, (r, _) in enumerate(ROOT_KIND)}
DENIED = {x.split()[0]: x.split(" ", 1)[1] for x in (DENY + "|" + SOFT).split("|")}       # root id -> label
HARD = {x.split()[0] for x in DENY.split("|")}
ROOTS = sorted(set(KIND_OF) | set(DENIED))
BROAD = "Q473972"                                                   # a thing that is only this takes its kind from the map
# Areas and lines, not spots: a valley, a ridge, a peninsula, a bay, an estuary, and every river or canyon. Such a thing
# is let in only as the mapped park, trail or viewpoint that carries its name, under that feature's name and kind.
REGION = frozenset("Q39816 Q740445 Q34763 Q39594 Q47053".split())
MUSEUM = frozenset("Q33506 Q2087181".split())

#                 city centre           English Wikipedia articles whose Wikivoyage twins (and their sub-pages) are read
CITIES = {
    "houston": (29.76, -95.37, ["Houston"]), "dallas": (32.78, -96.80, ["Dallas"]),
    "new-york": (40.71, -74.01, ["New York City", "Manhattan", "Brooklyn", "Queens", "The Bronx", "Staten Island"]),
    "san-francisco": (37.77, -122.42, ["San Francisco"]), "chicago": (41.88, -87.63, ["Chicago"]),
    "miami": (25.77, -80.19, ["Miami", "Miami Beach, Florida"]), "kansas-city": (39.10, -94.58, ["Kansas City, Missouri"]),
    "indianapolis": (39.77, -86.16, ["Indianapolis"]), "oklahoma-city": (35.47, -97.52, ["Oklahoma City"]),
    "new-orleans": (29.95, -90.07, ["New Orleans"]), "columbus": (39.96, -83.00, ["Columbus, Ohio"]),
    "detroit": (42.33, -83.05, ["Detroit"]),
}

def km(lat1, lon1, lat2, lon2):
    p1, p2 = math.radians(lat1), math.radians(lat2)
    h = math.sin((p2 - p1) / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(math.radians(lon2 - lon1) / 2) ** 2
    return 12742.0 * math.asin(math.sqrt(h))

def qid(uri):
    return uri.rsplit("/", 1)[1]

def values(ids):
    return " ".join("wd:" + q for q in ids)

# ---- 1. Wikipedia articles near the point -------------------------------------------------------------------------
def articles(city, lat, lon, radius, cache, log):
    """Every thing within radius km that has an English Wikipedia article: ({Qid: [title, lat, lon]}, {Qid: [class ids]}).
    Asked of Wikidata in one query (its coordinates, its "instance of", its English Wikipedia title). Wikipedia's own
    geosearch gives the same set but covers 10 km a call: about 200 calls a city, which the request limit does not allow.
    If the one query times out, the area is asked again as four boxes."""
    path = os.path.join(cache, f"geo_{city}_{int(radius)}.json")
    if os.path.exists(path): g = load(path)
    else:
        dy, dx = radius / 111.2, radius / (111.2 * math.cos(math.radians(lat)))
        tail = ('?s schema:about ?i; schema:isPartOf <https://en.wikipedia.org/>; schema:name ?t . ?i wdt:P31 ?c }')
        try:
            rows = sparql('SELECT ?i ?co ?t ?c WHERE { SERVICE wikibase:around { ?i wdt:P625 ?co . bd:serviceParam wikibase:center '
                          '"Point(%.4f %.4f)"^^geo:wktLiteral; wikibase:radius "%d" } ' % (lon, lat, radius) + tail, tries=1)
        except NoAnswer as ex:
            log(f"  {city}: the one-query form failed ({ex}); asking four boxes"); rows = []
            for sy, sx in ((-1, -1), (-1, 0), (0, -1), (0, 0)):
                rows += sparql('SELECT ?i ?co ?t ?c WHERE { SERVICE wikibase:box { ?i wdt:P625 ?co . bd:serviceParam wikibase:cornerSouthWest '
                               '"Point(%.4f %.4f)"^^geo:wktLiteral; wikibase:cornerNorthEast "Point(%.4f %.4f)"^^geo:wktLiteral } '
                               % (lon + sx * dx, lat + sy * dy, lon + (sx + 1) * dx, lat + (sy + 1) * dy) + tail, tries=2)
        g = {"pages": {}, "p31": {}}
        for r in rows:
            m = re.match(r"Point\(([-\d.]+) ([-\d.]+)\)", r["co"]); q = qid(r["i"])
            if not m or "/entity/Q" not in r["c"] or km(lat, lon, float(m.group(2)), float(m.group(1))) > radius: continue
            g["pages"].setdefault(q, [r["t"], round(float(m.group(2)), 5), round(float(m.group(1)), 5)])
            if qid(r["c"]) not in g["p31"].setdefault(q, []): g["p31"][q].append(qid(r["c"]))
        save(path, g); save_counts()
    return g["pages"], g["p31"]

# ---- 2. Wikivoyage See and Do listings -----------------------------------------------------------------------------
def listings(text, page):
    """The See and Do listings of one Wikivoyage page: name, coordinates, Wikidata id, type. Nothing else is read."""
    out = []
    for m in re.finditer(r"\{\{\s*(see|do|listing|marker)\s*\|", text, re.I):
        parts, cur, depth, i = [], [], 0, m.end()
        while i < len(text):
            two = text[i:i + 2]
            if two in ("{{", "[["): depth += 1; cur.append(two); i += 2; continue
            if two == "}}" and depth == 0: break
            if two in ("}}", "]]") and depth > 0: depth -= 1; cur.append(two); i += 2; continue
            if text[i] == "|" and depth == 0: parts.append("".join(cur)); cur = []
            else: cur.append(text[i])
            i += 1
        parts.append("".join(cur))
        p = {k.strip().lower(): v.strip() for k, eq, v in (x.partition("=") for x in parts) if eq}
        kind = m.group(1).lower() if m.group(1).lower() in ("see", "do") else p.get("type", "").lower()
        name = re.sub(r"\[\[(?:[^\]|]*\|)?([^\]]*)\]\]", r"\1", p.get("name", ""))
        name = re.sub(r"'{2,}|<[^>]*>|\{\{[^}]*\}\}", "", name).strip()
        if kind not in ("see", "do") or not name: continue
        try: la, lo = round(float(p.get("lat", "")), 5), round(float(p.get("long", "")), 5)
        except ValueError: la = lo = None
        q = p.get("wikidata", "") if re.fullmatch(r"Q\d+", p.get("wikidata", "")) else None
        if la is not None or q: out.append({"name": name[:120], "lat": la, "lon": lo, "qid": q, "type": kind, "page": page})
    return out

def wikitexts(**params):
    """(title, wikitext) of Wikivoyage pages, as many a call as the API gives."""
    more = {}
    while True:
        j = api(WV, action="query", prop="revisions", rvprop="content", rvslots="main", **params, **more)
        for p in j.get("query", {}).get("pages", []):
            for r in p.get("revisions", []): yield p["title"], r["slots"]["main"]["content"]
        more = j.get("continue") or {}
        if not more: break

def voyage(city, titles, cache, log):
    path = os.path.join(cache, f"wv_{city}.json")
    if os.path.exists(path): return load(path)["listings"]
    # the Wikivoyage article is found through the Wikidata entry of the Wikipedia article, never by a guessed title
    rows = sparql("SELECT ?t WHERE { VALUES ?n { %s } ?a schema:name ?n; schema:isPartOf <https://en.wikipedia.org/>; schema:about ?i . "
                  "?s schema:about ?i; schema:isPartOf <https://en.wikivoyage.org/>; schema:name ?t }" % " ".join(json.dumps(t) + "@en" for t in titles))
    roots = sorted({r["t"] for r in rows}); pages, out, subs = [], [], set()
    for title, text in (wikitexts(titles="|".join(roots)) if roots else []):
        pages.append(title); out += listings(text, title)                     # read in memory; the text is not kept
        subs |= {m.strip().replace("_", " ") for m in re.findall(r"\[\[\s*(%s/[^\]|#]+)" % re.escape(title), text)   # its district pages:
                 + re.findall(r"region\d+name\s*=\s*\[\[([^\]|#]+)", text)}                                          # sub-pages and the district list
    subs = sorted(subs - set(pages))
    for i in range(0, len(subs), 25):
        for title, text in wikitexts(titles="|".join(subs[i:i + 25]), redirects=1):
            pages.append(title); out += listings(text, title)
    log(f"  {city}: Wikivoyage {len(pages)} pages ({', '.join(roots)}), {len(out)} See/Do listings with a position or id")
    save(path, {"pages": pages, "listings": out}); save_counts()
    return out

# ---- 3. Wikidata: what each thing is, then the facts for the scenic ones --------------------------------------------
def classes_of(ids, cache, log):
    """{Qid: [class ids]} from "instance of"."""
    path = os.path.join(cache, "p31.json"); c = load(path)
    todo = sorted(set(ids) - set(c))
    for i in range(0, len(todo), 300):
        batch = todo[i:i + 300]
        for q in batch: c[q] = []
        for r in sparql("SELECT ?i ?c WHERE { VALUES ?i { %s } ?i wdt:P31 ?c }" % values(batch)):
            if "/entity/Q" in r["c"]: c[qid(r["i"])].append(qid(r["c"]))
        save(path, c); save_counts()
    return c

def roots_of(cache):
    """{class id: [ALLOW and DENY ids it is, or is a subclass of]}: every subclass of every listed class, asked 16 listed
    classes a call. Kept with the list it was asked for, so a changed list is asked again."""
    path = os.path.join(cache, "roots.json"); c = load(path)
    if c.get("roots") != ROOTS: c = {"roots": ROOTS, "asked": [], "of": {}}
    for i in range(0, len(ROOTS), 16):
        batch = [r for r in ROOTS[i:i + 16] if r not in c["asked"]]
        if not batch: continue
        for r in sparql("SELECT ?c ?r WHERE { VALUES ?r { %s } ?c wdt:P279* ?r }" % values(batch)):
            if "/entity/Q" in r["c"] and qid(r["r"]) not in c["of"].setdefault(qid(r["c"]), []): c["of"][qid(r["c"])].append(qid(r["r"]))
        c["asked"] += batch; save(path, c); save_counts()
    return c["of"]

def kind_of(classes, roots):
    """(kind, None), or (None, the DENY or SOFT label that ruled it out), or (None, None) when it is not a scenic outdoor
    kind. A ruled-out class that an ALLOW class of the thing itself sits under does not count (Wikidata files
    "sculpture garden" under "museum")."""
    kinds, soft = [], []
    for c in classes:
        hit = set(roots.get(c, []))
        shield = {d for a in hit if a in KIND_OF for d in roots.get(a, []) if d in DENIED}
        bad = sorted(d for d in hit if d in DENIED and (c in DENIED or d not in shield))
        hard = [DENIED[d] for d in bad if d in HARD]
        if hard: return None, hard[0]
        if bad: soft.append(DENIED[bad[0]])
        elif c in KIND_OF: kinds.append((ORDER[c] - len(ORDER), KIND_OF[c]))     # itself listed: before any subclass hit
        else: kinds += [(ORDER[r], KIND_OF[r]) for r in sorted(hit & set(ORDER), key=ORDER.get)][:1]
    return (min(kinds)[1], None) if kinds else (None, soft[0] if soft else None)

def facts(ids, cache, log):
    """{Qid: {name, lat, lon, area_km2, p18, commons, gone, langs, en, voyage}} for the scenic ones. Counts and
    yes/no only: no file name, no description."""
    path = os.path.join(cache, "wd.json"); c = load(path)
    todo = sorted(set(ids) - set(c))
    for i in range(0, len(todo), 400):
        batch = todo[i:i + 400]; got = {q: {"sites": set()} for q in batch}
        for r in sparql("SELECT DISTINCT ?i ?l ?co ?a ?img ?cat ?end ?site WHERE { VALUES ?i { %s } { "
                        "OPTIONAL { ?i rdfs:label ?l FILTER(LANG(?l) = 'en') } OPTIONAL { ?i wdt:P625 ?co } "
                        "OPTIONAL { ?i p:P2046/psn:P2046/wikibase:quantityAmount ?a } "
                        "OPTIONAL { ?i wdt:P18 ?x } OPTIONAL { ?i wdt:P373 ?y } OPTIONAL { ?i wdt:P576 ?z } "
                        "BIND(BOUND(?x) AS ?img) BIND(BOUND(?y) AS ?cat) BIND(BOUND(?z) AS ?end) "
                        "} UNION { ?s schema:about ?i; schema:isPartOf ?site } }" % values(batch)):
            d = got[qid(r["i"])]
            if "site" in r: d["sites"].add(r["site"]); continue
            d.setdefault("name", r.get("l")); d["p18"], d["commons"], d["gone"] = r["img"] == "true", r["cat"] == "true", r["end"] == "true"
            m = re.match(r"Point\(([-\d.]+) ([-\d.]+)\)", r.get("co", ""))
            if m and "lat" not in d: d["lat"], d["lon"] = round(float(m.group(2)), 5), round(float(m.group(1)), 5)
            if r.get("a"): d["area_km2"] = round(float(r["a"]) / 1e6, 4)                  # the normalised value is in square metres
        for q, d in got.items():
            sites = d.pop("sites")
            d["langs"] = sum(1 for s in sites if re.fullmatch(r"https://[a-z\-]+\.wikipedia\.org/", s))    # Wikipedia editions only
            d["en"] = "https://en.wikipedia.org/" in sites; d["voyage"] = any(".wikivoyage.org/" in s for s in sites)
            d["commons"] = d.get("commons", False) or "https://commons.wikimedia.org/" in sites
            c[q] = d
        save(path, c); save_counts(); log(f"  facts: {min(i + 400, len(todo))}/{len(todo)}")
    return c

# ---- 4. OpenStreetMap: is there a public feature of that name there? ------------------------------------------------
# Words that name the unit around a feature, not another feature: "White Rock Lake" and "White Rock Lake Park" are
# taken as one place, "Bear" and "Bear Creek Park" are not.
WORDS = frozenset("park parks state county city regional national municipal metropolitan nature natural preserve reserve reservation "
                  "area recreation recreational wildlife refuge sanctuary management conservation trail trails greenway path walk "
                  "walkway promenade boardwalk esplanade historic historical site monument public open space unit wilderness "
                  "bikeway bike hike hiking pedestrian loop overlook viewpoint vista lookout scenic access".split())
BLOCKED = frozenset("private no customers permit members residents military restricted delivery agricultural forestry unknown".split())
REACH = {"park": 2, "garden": 2, "pier": 2, "view": 2, "beach": 2, "bridge": 2, "lighthouse": 2, "waterfall": 2, "cave": 2,
         "arch": 2, "spring": 2, "river": 10, "trail": 10, "canyon": 10}                  # km; other kinds 5
STREET = re.compile(r"\b(street|avenue|road|boulevard|drive|lane|way|highway|st|ave|blvd|rd)\b\.?$", re.I)
PLAIN = frozenset("beach lake river creek pier garden gardens bridge island hill fountain memorial".split())
NAMED_AFTER = ("park", "nature_reserve", "garden", "hill", "view", "beach", "trail")
BY = ("wikidata", "name", "name+unit", "contains")
LAND = ("park", "nature_reserve", "garden", "view", "beach", "trail", "historic_site", "bridge")
LONG_KM = 10                                                        # a trail whose named ways stretch further has no one spot
OLD_HOUSE = re.compile(r"\b(church|chapel|cathedral|house|mansion|homestead|birthplace|headquarters|historic site|"
                       r"historical park|memorial|battlefield|mill)\b", re.I)
ISLE, CROSSING = frozenset("island islands isle key keys".split()), frozenset("bridge ferry causeway connector".split())
HIST_SITE = re.compile(r"\b(historic site|historical park|battlefield)\b", re.I)
LOOKS_AT = re.compile(r"\b(overlook|viewpoint|lookout|vista|view)\b", re.I)
RAW_CLASS = {"peak": "hill", "volcano": "hill", "view": "view", "waterfall": "waterfall", "hot_spring": "spring", "geyser": "spring",
             "arch": "arch", "cave": "cave", "beach": "beach", "lighthouse": "lighthouse"}

def words(name):
    s = unicodedata.normalize("NFKD", name or "").encode("ascii", "ignore").decode().lower()
    s = re.sub(r"\(.*?\)", " ", s).replace("&", " and ").replace("'", "")
    s = re.sub(r"\bst\b\.?", "saint", s); s = re.sub(r"\bmt\b\.?", "mount", s); s = re.sub(r"\bft\b\.?", "fort", s)
    return [w for w in re.findall(r"[a-z0-9]+", s) if w not in ("the", "and", "of", "at", "in")]

def tokens(name):
    return frozenset(words(name))

def plain(name):
    """The name without a bracket or a ", Town" tail: "China Beach, San Francisco" -> "China Beach"."""
    n = re.sub(r"\s*\(.*?\)\s*$", "", name).strip()
    head, _, tail = n.partition(", ")
    return head if tail and len(head) > 3 and len(tail.split()) <= 3 and " and " not in tail else n

# A street, a housing estate or a club that carries a lake's or a park's name is not that place.
BORROWED = re.compile(r"\b(avenue|street|road|boulevard|estates?|sub|association|clubhouse|amphitheat(er|re)|classroom)\b", re.I)

def inside(a, b):
    """The words of a (two or more, not unit words only) stand together inside the longer b: "Twin Peaks" in
    "Twin Peaks Ridge Trail"."""
    n = len(a)
    return n >= 2 and len(b) > n and bool(set(a) - WORDS) and any(b[i:i + n] == a for i in range(len(b) - n + 1))

def same(a, b):
    """2: the same words. 1: one name is the other plus unit words only. 0: different."""
    if a == b: return 2
    return 1 if (a < b or b < a) and (a ^ b) <= WORDS and (a & b) - WORDS else 0

def overpass_query(lat, lon, radius):
    dy, dx = radius / 111.2, radius / (111.2 * math.cos(math.radians(lat)))
    return (f"[out:json][timeout:300][maxsize:1073741824][bbox:{lat - dy:.4f},{lon - dx:.4f},{lat + dy:.4f},{lon + dx:.4f}];\n(\n"
            ' nwr["leisure"~"^(park|nature_reserve|garden)$"]["name"];\n nwr["boundary"~"^(protected_area|national_park)$"]["name"];\n'
            ' nwr["natural"="beach"]["name"];\n nwr["tourism"="viewpoint"]["name"];\n nwr["man_made"="pier"]["name"];\n'
            ' nwr["historic"~"^(archaeological_site|battlefield|fort|ruins|monument)$"]["name"];\n rel["route"~"^(hiking|foot)$"]["name"];\n'
            ' way["highway"~"^(path|cycleway|pedestrian|bridleway)$"]["name"];\n'
            ' way["highway"="footway"]["name"]["footway"!~"^(sidewalk|crossing|traffic_island)$"];\n'
            ' way["bridge"]["bridge"!="no"]["name"]["foot"~"^(yes|designated|permissive)$"];\n'
            ' way["bridge"]["bridge"!="no"]["name"]["sidewalk"~"^(both|left|right|yes|separate)$"];\n);\nout center tags qt;')

def osm_class(t):
    if t.get("leisure") == "park": return "park"
    if t.get("leisure") == "nature_reserve" or t.get("boundary") in ("protected_area", "national_park"): return "nature_reserve"
    if t.get("leisure") == "garden": return "garden"
    if t.get("tourism") == "viewpoint": return "view"
    if t.get("man_made") == "pier": return "pier"
    if t.get("natural") == "beach": return "beach"
    if t.get("highway") in ("path", "footway", "cycleway", "pedestrian", "bridleway") or t.get("route"): return "trail"
    if t.get("bridge", "no") != "no": return "bridge"                   # only bridges with mapped foot access are asked for
    return "historic_site" if t.get("historic") else None

def osm_features(city, lat, lon, radius, raw, cache, log):
    """Named public-looking features around the city, private ones included so a "no" is seen: one Overpass request,
    then the rows pull_places.py already has. A row: [id, name, lat, lon, class, access, fee, wikidata]."""
    path = os.path.join(cache, f"osm_{city}_{int(radius)}.json")
    if os.path.exists(path): rows = load(path)
    else:
        j = None
        for url in OVERPASS:
            try: j = json.loads(request(url, {"data": overpass_query(lat, lon, radius)}, post=True, timeout=420, tries=2)); break
            except (NoAnswer, ValueError) as ex: log(f"  {city}: no usable answer from {url.split('/')[2]}: {str(ex)[:100]}")
        if j is None or "elements" not in j or "error" in (j.get("remark") or "").lower():
            raise NoAnswer("Overpass: " + ((j or {}).get("remark") or "no elements")[:160])
        seen, rows = set(), []
        for e in j["elements"]:
            t = e.get("tags") or {}; c = osm_class(t); name = (t.get("name") or "").strip()
            la, lo = e.get("lat", (e.get("center") or {}).get("lat")), e.get("lon", (e.get("center") or {}).get("lon"))
            if not c or not name or la is None or len(name) > 200: continue
            access = t.get("access") or (t.get("foot") if t.get("foot") in ("no", "private") else None)
            if c == "garden" and t.get("garden:type") in ("residential", "private"): access = "private"
            key = (name, c, access, round(la, 2), round(lo, 2))            # a trail is hundreds of ways: one row per ~1 km
            if key in seen: continue
            seen.add(key); rows.append([f"{e['type']}/{e['id']}", name, round(la, 5), round(lo, 5), c, access, t.get("fee"), t.get("wikidata")])
        save(path, rows); save_counts(); log(f"  {city}: Overpass {len(j['elements'])} features, {len(rows)} kept")
    rows = rows + [[r["id"][4:], r["name"], r["lat"], r["lon"], RAW_CLASS[r["kind"]], None, None, r["tags"].get("wikidata")]
                   for r in raw if km(lat, lon, r["lat"], r["lon"]) <= radius + 20]
    m = {"q": {}, "word": {}, "name": {}, "grid": {}}
    for r in rows:
        w = words(r[1])
        f = {"id": r[0], "name": r[1], "w": w, "t": frozenset(w), "lat": r[2], "lon": r[3], "class": r[4], "access": r[5], "fee": r[6]}
        if r[7]: m["q"].setdefault(r[7], []).append(f)
        for x in f["t"] - WORDS: m["word"].setdefault(x, []).append(f)
        m["name"].setdefault((f["t"], f["class"]), []).append(f)
        m["grid"].setdefault((int(f["lat"] * 50), int(f["lon"] * 50)), []).append(f)
    return m

def near(m, lat, lon, r):
    """(km, feature) for the mapped features within r km, nearest first."""
    n = int(r / 1.4) + 1; a, b = int(lat * 50), int(lon * 50)
    out = [(km(lat, lon, f["lat"], f["lon"]), f) for i in range(a - n, a + n + 1) for j in range(b - n, b + n + 1) for f in m["grid"].get((i, j), ())]
    return sorted((x for x in out if x[0] <= r), key=lambda x: x[0])

def chain(m, f):
    """The map rows that carry this trail's name and hang together (links up to 3 km), f among them. The map is read
    as one row per name and ~1 km square, so a long trail is many rows and a short one is one."""
    rest = [g for g in m["name"].get((f["t"], "trail"), []) if g is not f]; got, todo = [f], [f]
    while todo:
        x = todo.pop(); hit = [g for g in rest if km(x["lat"], x["lon"], g["lat"], g["lon"]) <= 3]
        rest = [g for g in rest if g not in hit]; got += hit; todo += hit
    return got

def extent(m, f):
    """How far the rows of this trail stretch, km: the widest pair in its chain. Not its length: a trail on one row
    (under about 1 km, or mapped as one long way) gives 0."""
    c = chain(m, f)
    return max((km(x["lat"], x["lon"], y["lat"], y["lon"]) for x in c for y in c), default=0.0)

def matches(c, m):
    """Mapped features that are this place, best first: by Wikidata id, the same name, the name plus unit words, then
    a park, reserve, summit, viewpoint, beach or trail within 1 km whose name holds the whole name."""
    by_q, by_word = m["q"], m["word"]
    reach = min(20.0, max(REACH.get(c["kind"], 5), 1.5 * math.sqrt(c.get("area_km2") or 0)))
    found = [(0, km(c["lat"], c["lon"], f["lat"], f["lon"]), f) for f in by_q.get(c.get("qid"), [])]
    found = [x for x in found if x[1] <= max(6, 2 * reach)]
    core = c["t"] - WORDS
    if core:
        for f in by_word.get(min(core, key=lambda w: len(by_word.get(w, ()))), []):
            s, d = same(c["t"], f["t"]), km(c["lat"], c["lon"], f["lat"], f["lon"])
            if s and d <= (reach, 3 * reach)[s - 1]: found.append((3 - s, d, f))    # the same full name: three times as far
            elif not s and c["kind"] and d <= 1.0 and f["class"] in NAMED_AFTER and inside(c["w"], f["w"]) and not BORROWED.search(f["name"]): found.append((3, d, f))
    return sorted(found, key=lambda x: x[:2])

def judge(c, m):
    """(the mapped feature that lets it in, None) or (None, why it is held)."""
    ms = matches(c, m)
    if not ms: return None, "no mapped public feature of this name nearby"
    tier = [m for m in ms if m[0] == ms[0][0]]                      # the best kind of match decides: a path named after a closed
    ok = [m for m in tier if m[2]["access"] not in BLOCKED]         # place does not open it
    if not ok: return None, f"OpenStreetMap says access={tier[0][2]['access']}"
    if c["kind"] == "bridge":
        ok = [m for m in ok if m[2]["class"] in ("bridge", "trail", "pier")]
        if not ok: return None, "bridge with no mapped foot access"
    if c["kind"] is None:                                           # on Wikivoyage only: "The beach" or a street with a named footway is not a place
        ok = [m for m in ok if m[2]["class"] not in ("trail", "bridge") or not STREET.search(c["name"])]
        if not ok or not c["t"] - WORDS - PLAIN: return None, "a street or a plain word; no mapped park, reserve, viewpoint or the like"
    how, d, f = ok[0]
    if c["kind"] == "hill" and f["class"] not in ("hill", "view"):   # the summit or viewpoint of that name is the spot, not the park around it
        how, d, f = next((x for x in ms if x[2]["class"] in ("hill", "view") and x[2]["access"] not in BLOCKED and x[1] <= 1.0), ok[0])
    if c["kind"] == "view" and f["fee"] == "yes": return None, "viewpoint with an entry fee"
    return {"id": f["id"], "name": f["name"], "class": f["class"], "access": f["access"], "fee": f["fee"], "lat": f["lat"], "lon": f["lon"],
            "by": BY[how], "km": round(d, 2), "f": f}, None

# ---- 4b. The bar for loading ------------------------------------------------------------------------------------------
# An admitted place is real and open as far as the map says. The bar asks more: is it worth sending someone there,
# and can the cached map show a way in. evidence() reads the map around a place into r["at"]; bar() decides from the
# row alone, so each rule can be tested on a made-up row. The first rule a row fails is the one it is counted under.
#   island      it sits on an island whose own row is held
#   lighthouse  public mapped ground (park, reserve, garden, viewpoint, beach, trail, historic site) within 150 m of the light
#   reserve     for a refuge, wildlife area, sanctuary or wilderness (by name, whatever kind the map gives it): a public
#               mapped trail or viewpoint within its reach
#               (300 m of its mapped centre, more with a known area), or one within 5 km that carries its name. For a
#               research, marine, ecological or experimental reserve only one that carries its name counts: a path next
#               door does not open land kept for study. The cache has no outlines, car parks or visitor centres, so
#               one with neither is held: it may be closed land. Other reserves (state forests, nature preserves) pass.
#   listed      in LEFT_OUT: looked at by hand and not a place to send someone
#   park        a mapped viewpoint, summit, beach, pier, waterfall or garden, or a Wikidata lake, river or wetland (a
#               separate one beside the park, not the lake or creek the park is named after and came from), within
#               reach, or Wikipedia calls it a waterfall, beach or summit and the map a park, or 2 km2 and more. A word in the name or the state-park class is not enough. Plazas, squares,
#               playgrounds, boat ramps and sports grounds never. A community or school garden or a lawn is no reason.
#   trail       its rows on the map stretch 1.5 km or more, or a mapped viewpoint, waterfall or summit lies on it. Streets,
#               alleys, paseos and places never.
#   bridge, historic site   a mapped viewpoint within 150 m, or a Wikidata picture and a way to walk there: every
#               bridge in the cached map has mapped foot access or a sidewalk (a footbridge and a road bridge with a
#               sidewalk look the same in it), so a road bridge by its Wikidata class needs the viewpoint, unless
#               the class is also footbridge or covered bridge; a historic site must be mapped as or beside a park,
#               trail or garden
#   garden      community gardens and plazas never
#   country     in the United States by Wikidata (P17), with a state in its "located in" chain (P131)
# The first three are about access: a row that fails one is held. The others leave the row admitted, with "bar" set.
ACCESS_RULES = ("island", "lighthouse", "reserve")
ROAD_BRIDGE, FOOT_BRIDGE = "Q537127", {"Q1068842", "Q1825472"}       # Wikidata: road bridge; footbridge, covered bridge
LEFT_OUT = {
    "wd:Q3950666": "Duane Park: a small street triangle; its viewpoint is a skybridge over the next street",
    "wd:Q7191690": "Pier 11/Wall Street: a ferry terminal",
    "wd:Q4970000": "Queen Elizabeth II September 11th Garden: a small memorial garden in a square",
    "wd:Q6840655": "Mid-Beach: a neighbourhood, let in on its boardwalk",
    "wd:Q6660076": "Liz Christy Garden: a community garden",
    "wd:Q97358587": "Lower East Side Ecology Center: a community garden and compost site",
    "wd:Q49495795": "Green Oasis and Gilbert's Garden: a community garden",
    "wd:Q1575175": "Downtown Manhattan Heliport: a heliport on a pier",
    "wd:Q7191695": "Pier 41: a ferry terminal",
    "wd:Q6721719": "MacArthur Causeway: a six-lane highway causeway",
    "wd:Q6485346": "Lane Avenue Bridge: a road bridge",
    "wd:Q6433023": "Kosciuszko Bridge: a highway bridge",
    "wd:Q7961591": "Waldo Water Tower: a water tower in a small park",
    "wd:Q20979451": "Williamsbridge Oval: a neighbourhood ball field; its reservoir was drained",
    "wd:Q7191704": "Pier 63: a numbered working pier",
    "wd:Q66078528": "Pier 3: offices and a ferry landing",
    "wd:Q66080037": "Pier 45: a working fishing pier",
    "wd:Q66081065": "Pier 29: a warehouse pier",
    "wd:Q5567029": "Glass Beach: Wikipedia and the map put it 1.3 km apart; needs a look before anyone is sent there",
}
REACH_AT = 0.15                                                      # km: "at the place"
PARK_BAR = ("view (mapped)", "height (mapped)", "water (mapped)", "garden (mapped)", "water (wikidata)", "2 km2 or more")
NOT_A_TRAIL = re.compile(r"\b(alley|paseo|place|street|avenue|road|boulevard|lane|court|row|mews|arcade|concourse|quad|quadrangle|campus)\b", re.I)
DULL_PARK = re.compile(r"\b(access|boat (launch|ramp)|launch|ramp|sports complex|athletic|ball ?fields?|dog park)\b", re.I)
COMMUNITY = re.compile(r"\b(community garden|community farm|farm|allotments?)\b", re.I)
NOT_GROUND = re.compile(r"\b(coast guard|station|base|private|club|marina)\b", re.I)
WALKABLE = ("park", "garden", "nature_reserve", "trail", "beach", "view")
IN_WATER = re.compile(r"\b(reef|shoals?|ledge|rocks|stones|crib)\b", re.I)
REFUGE = re.compile(r"\b(refuge|wildlife|sanctuary|wilderness|game (area|lands?))\b", re.I)
STUDY = re.compile(r"\b(research|marine|ecological|experimental|biological|field station)\b", re.I)

def evidence(r, f, m, islands):
    """What the cached map shows at an admitted place, as names of the mapped features (None when there is none):
    view_at, ground_at, foot_at (within 150 m of the pin), trail_km and on_trail (for a mapped trail), access_at and
    access_own (for a reserve: a public trail or viewpoint in reach, and one carrying its name), island (the held
    island it is on)."""
    close = [g for d, g in near(m, r["lat"], r["lon"], REACH_AT) if g["id"] != f["id"] and g["access"] not in BLOCKED and not NOT_A_REASON.search(g["name"])]
    name = lambda rows, classes: next((g["name"] for g in rows if g["class"] in classes), None)
    at = {"view_at": name(close, ("view",)), "ground_at": name([g for g in close if not NOT_GROUND.search(g["name"])], LAND),
          "foot_at": name(close, WALKABLE), "trail_km": None, "on_trail": None, "access_at": None, "access_own": None, "island": None}
    if f["class"] == "trail":
        rows = chain(m, f); at["trail_km"] = round(max((km(x["lat"], x["lon"], y["lat"], y["lon"]) for x in rows for y in rows), default=0.0), 1)
        at["on_trail"] = next((g["name"] for x in rows for d, g in near(m, x["lat"], x["lon"], REACH_AT)
                               if g["class"] in ("view", "waterfall", "hill") and g["access"] not in BLOCKED and not NOT_A_REASON.search(g["name"])), None)
    if r["kind"] == "nature_reserve" or REFUGE.search(r["name"] + " " + (r["wikidata_name"] or "")):
        w = words(r["wikidata_name"] or r["name"]); reach = max(0.3, min(3.0, 0.6 * math.sqrt(r["area_km2"] or 0)))
        ways = [(d, g) for d, g in near(m, f["lat"], f["lon"], 5) if g["id"] != f["id"] and g["class"] in ("trail", "view")
                and g["access"] not in BLOCKED and not NOT_A_REASON.search(g["name"]) and not BORROWED.search(g["name"])]
        at["access_own"] = next((g["name"] for d, g in ways if inside(w, g["w"])), None)
        at["access_at"] = at["access_own"] or next((g["name"] for d, g in ways if d <= reach), None)
    t = tokens(r["wikidata_name"] or r["name"]) | tokens(r["name"])
    for i in islands:                                               # named after the island, or within the island's own size of its centre
        d = km(r["lat"], r["lon"], i["lat"], i["lon"])
        if (i["core"] and i["core"] <= t and d <= 3) or d <= max(0.2, 0.6 * math.sqrt(i["area_km2"] or 0)): at["island"] = i["name"]; break
    return at

def bar(r):
    """None when the place may be loaded, else (rule, why). See the list above."""
    at, k, name = r["at"], r["kind"], r["name"]
    if at["island"]: return "island", f"on {at['island']}, an island with no mapped way across"
    if k == "lighthouse" and not at["ground_at"] and r["osm"]["class"] not in LAND:
        return "lighthouse", "a lighthouse with no mapped public ground within 150 m of the light"
    both = name + " " + (r["wikidata_name"] or "")
    if k == "nature_reserve" and STUDY.search(both) and not at["access_own"]:
        return "reserve", "a research or marine reserve with no mapped public trail or viewpoint of its name: it may be closed land"
    if REFUGE.search(both) and not at["access_at"]:                 # whatever kind the map gives it: a park, a wetland
        return "reserve", "a refuge or wildlife area with no mapped public trail or viewpoint in it or at its edge: it may be closed land"
    if r["id"] in LEFT_OUT: return "listed", LEFT_OUT[r["id"]]
    if k == "park":
        if SQUARE.search(name): return "park", "a plaza, square or playground"
        if DULL_PARK.search(name): return "park", "a boat ramp, access site or sports ground"
        if not set(r["signals"]) & set(PARK_BAR) and r["wiki_kind"] not in SPOT: return "park", "a park with no mapped viewpoint, summit, water or garden, and under 2 km2"
    if k == "trail":
        if NOT_A_TRAIL.search(name): return "trail", "a street, alley, paseo or campus walk"
        if (at["trail_km"] or 0) < 1.5 and not at["on_trail"]: return "trail", "a trail whose rows on the map stretch under 1.5 km, with no mapped viewpoint, waterfall or summit on it"
    if k == "bridge" and ROAD_BRIDGE in r["classes"] and not FOOT_BRIDGE & set(r["classes"]) and not at["view_at"]:
        return "bridge", "a road bridge by its Wikidata class, with no mapped viewpoint at it"
    if k in ("bridge", "historic_site"):
        # a bridge is in the cached map only with mapped foot access or a sidewalk, so the map row itself is the way on
        foot = k == "bridge" or r["osm"]["access"] in ("yes", "permissive") or r["osm"]["class"] in WALKABLE or at["foot_at"]
        if not at["view_at"] and not (r["has_p18"] and not r["was"] and foot):
            return k, f"a {k.replace('_', ' ')} with no mapped viewpoint at it, and no picture with ground to walk on"
    if k == "garden" and (COMMUNITY.search(name) or SQUARE.search(name)): return "garden", "a community garden or a plaza"
    if "country" in r:
        if r["country"] == "?": return "country", "its country is not in the cache, and Wikidata was not asked"
        if r["country"] is None: return "country", "no country on Wikidata" if r["qid"] else "not on Wikidata, so no country"
        if r["country"] != "US": return "country", "not in the United States on Wikidata"
        if not r["region"]: return "country", "no state in its Wikidata 'located in' chain"
    return None

def where(ids, cache, log, most=15):
    """{Qid: {"c": [country codes], "s": [state codes]}} from Wikidata: the ISO code of its country (P17 -> P297) and
    of every state up to five steps up its "located in" chain (P131 -> P300, "US-CA"). One call a minute, one try
    each, 150 ids a call, plain joins (an open-ended P131* path for 400 ids ran into the server's time limit), and
    never more than `most` calls in all (counted in the file). A call
    that fails ends the step: the places not answered stay without a country, and so below the bar."""
    path = os.path.join(cache, "wd_where.json"); c = load(path); c.setdefault("calls", 0)
    todo = sorted(set(ids) - set(c))
    old = PAUSE["wikimedia"]; PAUSE["wikimedia"] = 60
    try:
        for i in range(0, len(todo), 150):
            if c["calls"] >= most: log(f"  where: no call left (limit {most}); {len(todo) - i} places stay without a country"); break
            batch = todo[i:i + 150]; c["calls"] += 1; save(path, c)                # counted before it is sent
            got = {q: {"c": set(), "s": set()} for q in batch}
            try:
                up = " UNION ".join("{ ?i %s ?s . ?s wdt:P300 ?iso }" % "/".join(["wdt:P131"] * n) for n in range(1, 6))
                rows = sparql("SELECT DISTINCT ?i ?c ?iso WHERE { VALUES ?i { %s } { ?i wdt:P17 ?cc . ?cc wdt:P297 ?c } UNION %s }"
                              % (values(batch), up), tries=1)
            except (NoAnswer, ValueError, urllib.error.HTTPError) as ex:        # ValueError: the answer broke off (the server's time limit)
                if isinstance(ex, urllib.error.HTTPError) and ex.code in (403, 429): raise
                log(f"  where: no usable answer ({str(ex)[:80]}); {len(todo) - i} places stay without a country"); save_counts(); break
            for r in rows:
                if "c" in r: got[qid(r["i"])]["c"].add(r["c"])
                if "iso" in r: got[qid(r["i"])]["s"].add(r["iso"])
            for q, v in got.items(): c[q] = {"c": sorted(v["c"]), "s": sorted(v["s"])}
            save(path, c); save_counts(); log(f"  where: {len(batch)} places asked, call {c['calls']} of at most {most}")
    finally: PAUSE["wikimedia"] = old
    return c

SPOT = ("waterfall", "beach", "hill")
def mapped_kind(kind, cls, after=False):
    """Where Wikipedia and the map disagree about a waterfall, a beach or a summit, the map wins: it is what one finds
    there. "Waterfall Glen Forest Preserve", mapped as a reserve, is a reserve. The other way round (a park the map
    draws as a beach) only when the map row is the place itself, not a feature named after it."""
    return cls if kind != cls and (kind in SPOT or cls in SPOT and not after) else kind

# ---- 5. One city ----------------------------------------------------------------------------------------------------
TOWN = {}
# Read off their member titles in the cache: ghost towns, former settlements, counties. Not a "near" anyone knows.
NOT_TOWN = frozenset("Q74047 Q22674925 Q13410438".split())

# "Milpitas, California" gives the state; "Windsor, Ontario" says the place is abroad; "Harlem, Manhattan" says neither.
STATES = dict(zip([x.replace("_", " ") for x in """Alabama Alaska Arizona Arkansas California Colorado Connecticut Delaware Florida Georgia Hawaii
Idaho Illinois Indiana Iowa Kansas Kentucky Louisiana Maine Maryland Massachusetts Michigan Minnesota Mississippi Missouri Montana Nebraska Nevada
New_Hampshire New_Jersey New_Mexico New_York North_Carolina North_Dakota Ohio Oklahoma Oregon Pennsylvania Rhode_Island South_Carolina South_Dakota
Tennessee Texas Utah Vermont Virginia Washington West_Virginia Wisconsin Wyoming""".split()],
    "AL AK AZ AR CA CO CT DE FL GA HI ID IL IN IA KS KY LA ME MD MA MI MN MS MO MT NE NV NH NJ NM NY NC ND OH OK OR PA RI SC SD TN TX UT VT VA WA WV WI WY".split()))
ABROAD = frozenset(["Ontario", "Quebec", "British Columbia", "Alberta", "Manitoba", "Saskatchewan", "New Brunswick", "Nova Scotia",
                    "Baja California", "Sonora", "Chihuahua", "Coahuila", "Nuevo León", "Tamaulipas"])

def town_classes(cache):
    """Wikidata classes whose articles are titled "Name, State" (85 in 100, of 30 or more): cities, towns, villages,
    townships, neighbourhoods. Found from the cached articles, so no class id is taken from memory."""
    if "c" not in TOWN:
        n, k = {}, {}
        for p in glob.glob(os.path.join(cache, "geo_*.json")):
            g = load(p)
            for q, v in g["pages"].items():
                for c in g["p31"].get(q, []):
                    n[c] = n.get(c, 0) + 1; k[c] = k.get(c, 0) + bool(re.search(r", [A-Z][A-Za-z .]+$", v[0]))
        TOWN["c"] = {c for c in n if n[c] >= 30 and k[c] >= 0.85 * n[c]} - NOT_TOWN
    return TOWN["c"]

# The junk words of build_sql.py: a pin named so is not a reason to send someone to the park around it.
NOT_A_REASON = re.compile(r"\b(landfill|trashmore|slag|sledding|snowboarding|webcam|substation|parking|interchange|terminal|spillway|launch|"
                          r"club|spa|palace|plaza|rooftop|lounge|hotel|casino|golf|sighting)\b", re.I)
PLAIN_GARDEN = re.compile(r"\b(community|school|lawn|playgarden|educational|children'?s?)\b", re.I)
VIEW_W = re.compile(r"\b(view|overlook|vista|lookout|point|heights|bluffs?|hills?|mount|mountain|summit|ridge|peak|cliffs?|palisades|knob|butte)\b", re.I)
WATER_W = re.compile(r"\b(lakes?|pond|beach|bay|harbor|harbour|river|creek|falls|shores?|cove|lagoon|island|pier|waterfront|riverside|"
                     r"riverfront|lakefront|lakeside|bayfront|canal|marsh|slough|bayou|reservoir|springs?|brook|dunes?|seashore|inlet)\b", re.I)
GARDEN_W = re.compile(r"\b(gardens?|arboretum|botanic|botanical|conservatory)\b", re.I)

def park_signals(r, own, big, m, waters):
    """{reason: what gave it}. Why a park is more than a lawn, from the map first: a mapped viewpoint, summit, beach,
    pier, waterfall or garden inside its reach, another Wikidata lake, river or wetland there, its class or size, then its
    name. The reach is 150 m from the park's centre (the map rows here carry no outline, and a viewpoint 300 m from a
    pocket park is not in it), more only where Wikidata gives the area: 0.6 x its square root, at most 1.5 km."""
    reach = max(0.15, min(1.5, 0.6 * math.sqrt(r["area_km2"] or 0))); got = {}
    for d, f in near(m, r["lat"], r["lon"], reach):
        s = {"view": "view (mapped)", "hill": "height (mapped)", "beach": "water (mapped)", "pier": "water (mapped)",
             "waterfall": "water (mapped)", "garden": "garden (mapped)"}.get(f["class"])
        if s and f["id"] != own and f["access"] not in BLOCKED and not NOT_A_REASON.search(f["name"]) \
                and not (f["class"] == "garden" and PLAIN_GARDEN.search(f["name"])): got.setdefault(s, f["name"])
    own = (r["wikidata_name"] or r["name"]) if r["was"] else None    # the lake or creek that became this park is no reason for it
    w = min(((km(r["lat"], r["lon"], la, lo), n) for la, lo, n in waters if abs(la - r["lat"]) < 0.02 and n != own), default=(99, None))   # the nearest
    if w[0] <= reach: got["water (wikidata)"] = w[1]
    if big: got["state or regional park"] = "its Wikidata class"
    if (r["area_km2"] or 0) >= 2: got["2 km2 or more"] = "its Wikidata area"       # a state park too: its size passes the bar, its class does not
    for rx, s in ((VIEW_W, "view (name)"), (WATER_W, "water (name)"), (GARDEN_W, "garden (name)")):
        if rx.search(r["name"]) and not any(k.startswith(s.split()[0]) for k in got): got[s] = "its name"
    return got

def city_places(city, radius, raw, cache, log):
    lat, lon, titles = CITIES[city]
    arts, p31 = articles(city, lat, lon, radius, cache, log)
    wv = [l for l in voyage(city, titles, cache, log) if l["lat"] is None or km(lat, lon, l["lat"], l["lon"]) <= radius]
    listed = {l["qid"]: l for l in wv if l["qid"]}
    p31 = {**classes_of(set(listed) - set(arts), cache, log), **p31}
    roots = roots_of(cache)
    kinds, ruled = {}, {}
    for q in set(arts) | set(listed):
        k, why = kind_of(p31[q], roots)
        if k: kinds[q] = k
        elif why: ruled[why] = ruled.get(why, 0) + 1
    wd = facts(kinds, cache, log)
    cands = []
    for q, k in kinds.items():
        d = wd[q]; title, la, lo = arts.get(q) or (None, d.get("lat"), d.get("lon"))
        if la is None or km(lat, lon, la, lo) > radius: continue
        name = plain(d.get("name") or title or "")
        if not name: continue
        up = {r for c in p31[q] for r in roots.get(c, [])} | set(p31[q])              # its classes and the listed classes above them
        cands.append({"id": "wd:" + q, "qid": q, "name": name, "kind": k, "lat": la, "lon": lo, "w": words(name), "t": tokens(name),
                      "langs": d["langs"], "area_km2": d.get("area_km2"), "has_p18": d.get("p18", False), "has_commons": d.get("commons", False),
                      "enwiki": title, "en": d["en"] or bool(title), "voyage": d["voyage"], "gone": d.get("gone", False), "listing": listed.get(q),
                      "region": k in ("river", "canyon") or bool(up & REGION), "broad": not any(r in ORDER and r != BROAD for r in up),
                      "museum": bool(up & MUSEUM), "big": bool(up & {"Q1761072", "Q46169", "Q6063204"}), "classes": sorted(p31[q])})
    by_word = {}
    for c in cands:
        for w in c["t"] - WORDS: by_word.setdefault(w, []).append(c)
    loose = {}
    for l in wv:                                                    # listings with no Wikidata id: join by name and distance
        if l["qid"] or l["lat"] is None: continue
        t = tokens(l["name"]); core = t - WORDS
        near_c = [c for w in core for c in by_word.get(w, []) if km(l["lat"], l["lon"], c["lat"], c["lon"]) <= (0, 2, 5)[same(t, c["t"])]]
        if near_c: min(near_c, key=lambda c: km(l["lat"], l["lon"], c["lat"], c["lon"]))["listing"] = l
        elif core: loose.setdefault((t, round(l["lat"], 2), round(l["lon"], 2)), l)
    for (t, _, _), l in loose.items():                              # on Wikivoyage only: the kind can only come from the map
        cands.append({"id": "wv:%s@%.4f,%.4f" % ("-".join(sorted(t)), l["lat"], l["lon"]), "qid": None, "name": l["name"], "kind": None,
                      "lat": l["lat"], "lon": l["lon"], "w": words(l["name"]), "t": t, "langs": 0, "area_km2": None, "has_p18": False,
                      "has_commons": False, "enwiki": None, "en": False, "voyage": False, "gone": False, "listing": l,
                      "region": False, "broad": False, "museum": False, "big": False, "classes": []})
    try: m = osm_features(city, lat, lon, radius, raw, cache, log)
    except NoAnswer as ex:                                          # no access check, so nothing is admitted
        log(f"  {city}: {ex}. Every place of this city is held until the map answers; run again later."); m = None
    tc = town_classes(cache)
    towns = [((t.split(",")[0], t.split(", ")[-1] if ", " in t else None), la, lo) for q, (t, la, lo) in arts.items()
             if tc & set(p31[q]) and not t.split(",")[0].endswith(" County")]
    waters = [(c["lat"], c["lon"], c["name"]) for c in cands if c["kind"] in ("lake", "river", "wetland")]
    admitted, held, taken, big, changed, feat = [], [], {}, {}, 0, {}
    for c in sorted(cands, key=lambda c: c["id"]):
        osm, why = judge(c, m) if m is not None else (None, "access not checked: the map server gave no answer")
        if c["gone"]: osm, why = None, "Wikidata says it no longer exists"
        name, kind, was, pin = c["name"], c["kind"], None, (c["lat"], c["lon"])
        if osm:
            f = osm.pop("f"); after = osm["by"] in ("name+unit", "contains")           # let in by a feature named after it
            if after: pin = (f["lat"], f["lon"])
            if kind is None: kind = osm["class"]
            elif c["region"] or (after and kind in ("lake", "wetland", "island")):      # an area or a line: it becomes the mapped spot
                name, kind, was, pin = (name if osm["by"] == "contains" else f["name"]), osm["class"], kind, (f["lat"], f["lon"]); changed += 1
            elif c["broad"]:                                        # only "protected area" on Wikidata: the map says what it is
                if osm["class"] in ("park", "garden", "historic_site", "beach", "view"): kind = osm["class"]
                if c["museum"] or re.search(r"\bmuseum\b", name, re.I): osm, why = None, "a museum, filed as a protected area"
                elif OLD_HOUSE.search(name): kind = "historic_site"
        if osm and osm["by"] == "wikidata" and osm["km"] > 2 and not same(c["t"], f["t"]):
            pin = (f["lat"], f["lon"])      # the map puts its Wikidata id on a feature of another name, far off: that feature is where to go
        if osm and kind in ("park", "nature_reserve") and HIST_SITE.search(name): kind = "historic_site"
        if osm and kind == "trail" and osm["class"] == "bridge": kind = "bridge"       # a footbridge is a "footpath" on Wikidata
        said = kind
        if osm: kind = mapped_kind(kind, osm["class"], after)
        if osm and f["class"] == "trail" and (kind == "trail" or not after):       # the trail is the place, not a way to it
            far = extent(m, f)
            if far > LONG_KM: osm, why = None, f"a trail whose named ways stretch over {LONG_KM} km: no single spot to go to"
            elif far == 0 and osm["id"].startswith("relation/"): osm, why = None, "a hiking route whose length the map rows here do not give"
        if osm and c["kind"] == "lighthouse" and f["class"] not in LAND and not any(
                g["class"] in LAND and g["access"] not in BLOCKED for _, g in near(m, pin[0], pin[1], 0.4)):
            osm, why = None, "a lighthouse with no mapped public land within 400 m (offshore, or closed ground)"
        if osm and c["kind"] == "island" and osm["class"] != "view" and not LOOKS_AT.search(f["name"]):
            core = c["t"] - WORDS - ISLE                              # a view of it stays; else there must be a way across
            if not any(g["access"] not in BLOCKED and (g["class"] in ("pier", "bridge") or g["t"] & CROSSING) and (d <= 0.3 or core and core <= g["t"])
                       for d, g in near(m, pin[0], pin[1], 3)):
                osm, why = None, "an island with no mapped foot bridge, causeway, ferry or pier of its name within 3 km or any within 300 m"
        l = c["listing"]
        mentions = (["wikipedia_en"] if c["en"] else []) + (["wikipedia_other"] if c["langs"] > (1 if c["en"] else 0) else []) \
            + (["wikivoyage"] if l or c["voyage"] else []) + (["wikidata"] if c["qid"] else []) + (["osm"] if osm else [])
        row = {"id": c["id"], "qid": c["qid"], "name": name, "kind": kind, "was": was, "wikidata_name": c["name"] if name != c["name"] else None,
               "lat": pin[0], "lon": pin[1], "city": city, "dist_km": round(km(lat, lon, *pin), 1), "langs": c["langs"], "area_km2": c["area_km2"],
               "has_p18": c["has_p18"], "has_commons": c["has_commons"], "mentions": mentions, "n_mentions": len(mentions),
               "wikivoyage": {"type": l["type"], "page": l["page"]} if l else None, "enwiki": c["enwiki"], "osm": osm,
               "wiki_kind": said if said != kind else None, "classes": c["classes"]}
        if osm: admitted.append(row); taken.setdefault(osm["id"], []).append(row); big[row["id"]] = c["big"]; feat[row["id"]] = f
        else: row["reason"] = why; held.append(row)

    def hold(r, keep, why):
        admitted.remove(r); r["reason"] = why + " " + keep["id"]; held.append(r)
        if r["wikivoyage"] and not keep["wikivoyage"]:              # the listing was about the kept place
            keep["wikivoyage"] = r["wikivoyage"]
            if "wikivoyage" not in keep["mentions"]: keep["mentions"].append("wikivoyage"); keep["n_mentions"] += 1
    for rows in taken.values():                                     # two entries let in by one mapped feature: keep the closer fit
        rows.sort(key=lambda r: (r["qid"] is None, BY.index(r["osm"]["by"]), r["osm"]["km"]))
        for r in rows[1:]: hold(r, rows[0], "same mapped feature as")
    for r in admitted:
        r["fee"] = r["osm"]["fee"]
        r["signal_from"] = park_signals(r, r["osm"]["id"], big[r["id"]], m, waters) if r["kind"] == "park" else {}
        r["signals"] = sorted(r["signal_from"])
        best = min(((km(r["lat"], r["lon"], la, lo), t) for t, la, lo in towns if abs(la - r["lat"]) < 0.25), default=(99, (None, None)))
        r["locality"] = best[1][0] if best[0] <= 25 else None
        r["state"] = best[1][1] if best[0] <= 25 and (best[1][1] in STATES or best[1][1] in ABROAD) else None
    islands = [{"name": r["name"], "lat": r["lat"], "lon": r["lon"], "area_km2": r["area_km2"], "core": tokens(r["name"]) - WORDS - ISLE}
               for r in held if r["reason"].startswith("an island with no")]
    for r in list(admitted):                                        # the access rules of the bar hold a row; the rest only mark it
        r["at"] = evidence(r, feat[r["id"]], m, islands); b = bar(r)
        if b and b[0] in ACCESS_RULES: admitted.remove(r); r["reason"], r["rule"] = b[1], b[0]; held.append(r)
    # Loaded OSM lights that may stand in the water. The cached map has no coastline, so this is two hints that agree:
    # no public mapped ground within 400 m, and a name that says reef, shoal, ledge, rocks or crib.
    lights = [{"id": "osm:" + g["id"], "name": g["name"], "lat": g["lat"], "lon": g["lon"], "city": city}
              for gs in (m["grid"].values() if m else ()) for g in gs if g["class"] == "lighthouse" and IN_WATER.search(g["name"])
              and not any(h["id"] != g["id"] and h["class"] in LAND and h["access"] not in BLOCKED for _, h in near(m, g["lat"], g["lon"], 0.4))]
    kept = {}                                                       # one place under two names ("X" and "X State Park"), 1.5 km apart or less
    for r in sorted(admitted, key=lambda r: (-score(r), r["id"])):
        t = tokens(r["name"]); core = t - WORDS
        twin = next((k for w in core for k, kt in kept.get(w, []) if same(t, kt) and km(r["lat"], r["lon"], k["lat"], k["lon"]) <= 1.5), None)
        # the same name and kind twice within 6 km is one place mapped in two pieces (often the park, and the river that became
        # the park named after it), unless each is a place in its own right with its own Wikipedia article
        again = next((k for w in core for k, kt in kept.get(w, []) if k["name"].lower() == r["name"].lower() and k["kind"] == r["kind"]
                      and km(r["lat"], r["lon"], k["lat"], k["lon"]) <= 6 and (k["was"] or r["was"] or not (k["enwiki"] and r["enwiki"] and k["enwiki"] != r["enwiki"]))), None)
        if twin: hold(r, twin, "same place under another name as")
        elif again: hold(r, again, "the same name and kind within 6 km of")
        else:
            for w in core: kept.setdefault(w, []).append((r, t))
    stats = {"articles": len(arts), "listings": len(wv), "scenic": len(kinds), "ruled_out": ruled, "admitted": len(admitted), "held": len(held),
             "became_the_mapped_feature": changed}
    save(os.path.join(cache, f"res_{city}.json"), {"radius": radius, "stats": stats, "admitted": admitted, "held": held,
                                                    "lights": sorted(lights, key=lambda g: g["id"])})
    log(f"{city}: {len(arts)} articles, {len(wv)} listings, {len(kinds)} scenic by class, {len(admitted)} admitted, {len(held)} held")

CHECK = {"island": "a ferry, bridge or causeway to the island", "lighthouse": "the outline of the ground at the light, a car park, a visitor centre",
         "reserve": "a car park, visitor centre or trailhead inside its outline", "park": "its outline, and what the map shows inside it"}

def write_outputs(out, cache):
    """The three files, from every finished city; a place in reach of two cities is written once, for the nearer. A name
    that two or more admitted places share gets its town beside it in "label"."""
    wh = load(os.path.join(cache, "wd_where.json")); res = [load(p) for p in sorted(glob.glob(os.path.join(cache, "res_*.json")))]
    done = {}
    for name, key in (("wiki_places.jsonl", "admitted"), ("wiki_held.jsonl", "held")):
        best = {}
        for c in res:
            for r in c[key]:
                if r["id"] not in best or r["dist_km"] < best[r["id"]]["dist_km"]: best[r["id"]] = r
        count = {}
        for r in best.values(): count[r["name"].lower()] = count.get(r["name"].lower(), 0) + 1
        done[key] = sorted(best.values(), key=lambda r: (r["city"], r["dist_km"], r["id"]))
        with open(os.path.join(out, name + ".part"), "w") as f:
            for r in done[key]:
                if key == "admitted":
                    t = re.search(r"\(([A-Z][^()]*)\)$|, ([A-Z][^,()]*)$", r["enwiki"] or "")     # "Memorial Park (Houston)"
                    t = t and (t.group(1) or t.group(2)).split(",")[0]
                    where = t if t and t.lower() not in r["name"].lower() else f"near {r['locality']}" if r["locality"] else None
                    r["label"] = f"{r['name']} ({where})" if count[r["name"].lower()] > 1 and where else r["name"]
                    r["score"] = score(r)
                    b = bar(r)                                      # rules 1 to 5 first: only a place that passes them was asked about
                    if not b:
                        w = wh.get(r["qid"]) if r["qid"] else None
                        us = sorted(x for x in (w or {}).get("s", []) if x.startswith("US-"))
                        r["country"] = "?" if r["qid"] and w is None else None if not w else "US" if "US" in w["c"] or us else (w["c"] or [None])[0]
                        named = "US-" + STATES[r["state"]] if r["state"] in STATES else None
                        r["region"] = None if not us else named if named in us else us[0]      # in two states: the nearest town's, if it is one of them
                        b = bar(r)
                    r["bar"] = f"{b[0]}: {b[1]}" if b else None
                f.write(json.dumps(r, ensure_ascii=False) + "\n")
        os.replace(os.path.join(out, name + ".part"), os.path.join(out, name))
    # For a later round that has outlines and car parks. Not let in now: the cached map cannot show a way in, or a
    # reason to go, but its class, a Wikivoyage listing, 5 and more Wikipedia languages, or Wikipedia calling it a beach,
    # waterfall or summit where the map draws a park, say it may well be worth it.
    look = [(r, "held", r["rule"]) for r in done["held"] if r.get("rule")] + \
           [(r, "below the bar", "park") for r in done["admitted"] if (r["bar"] or "").startswith("park: a park with no mapped")
            and ("state or regional park" in r["signals"] or r["wikivoyage"] or r["langs"] >= 5 or r["wiki_kind"])]
    rows = [{"id": r["id"], "name": r["name"], "kind": r["kind"], "lat": r["lat"], "lon": r["lon"], "city": r["city"], "n_mentions": r["n_mentions"],
             "langs": r["langs"], "status": status, "reason": r.get("reason") or r["bar"], "check": CHECK[rule]} for r, status, rule in look]
    rows.sort(key=lambda r: (-r["n_mentions"], -r["langs"], r["id"]))
    lights = {g["id"]: g for c in res for g in c.get("lights", [])}   # the other way round: in the app already, perhaps out of reach
    rows += [dict(g, kind="lighthouse", n_mentions=0, langs=0, status="loaded from OSM", check="the coastline: is the light on land",
                  reason="no public mapped ground within 400 m, and named for a reef, shoal, ledge, rocks or crib: it may stand in open water")
             for _, g in sorted(lights.items())]
    with open(os.path.join(out, "wiki_review.jsonl.part"), "w") as f:
        for r in rows: f.write(json.dumps(r, ensure_ascii=False) + "\n")
    os.replace(os.path.join(out, "wiki_review.jsonl.part"), os.path.join(out, "wiki_review.jsonl"))

# ---- 6. The "hidden first" list ---------------------------------------------------------------------------------------
# The aim: someone near would say "I did not know that was there, and I want to go". Distance is left to the search.
# score = 0.50 kind + 0.25 hidden + 0.10 mentions + 0.15 picture, minus 0.05 when the map says there is a fee
#   kind      KIND_SCORE below. A park is 0.40 unless the map gives a reason (PARK_WHY, the best one counts); a park or
#             garden named plaza, square, triangle, circle, playground, mall or courtyard is 0.30 unless a reason is mapped
#   hidden    1 with 0 to 2 Wikipedia languages, 0.7 with 3 or 4, 0.3 with 5 to 9, 0 from 10
#   mentions  (n - 1) / 3, at most 1; n = how many of Wikipedia en, another Wikipedia language, Wikivoyage, Wikidata,
#             OpenStreetMap carry it
#   picture   1 with a Wikidata picture, 0.5 with only a Commons category, else 0
# A row that became the mapped feature ("was" is set: the trail named after a creek) has no article of its own. The
# creek's picture does not count for it, and the creek's Wikipedia and Wikidata entries count as one mention together.
KIND_SCORE = {"view": 1.0, "waterfall": 1.0, "cave": 1.0, "arch": 1.0, "cape": 0.95, "canyon": 0.95, "beach": 0.9, "hill": 0.85, "island": 0.85,
              "nature_reserve": 0.8, "lighthouse": 0.8, "spring": 0.8, "trail": 0.75, "garden": 0.7, "pier": 0.7, "lake": 0.6, "wetland": 0.6,
              "park": 0.4, "bridge": 0.4, "historic_site": 0.35, "river": 0.3}
PARK_WHY = {"view (mapped)": 0.8, "height (mapped)": 0.65, "water (mapped)": 0.65, "water (wikidata)": 0.65, "state or regional park": 0.65,
            "2 km2 or more": 0.65, "garden (mapped)": 0.5, "view (name)": 0.65, "water (name)": 0.55, "garden (name)": 0.5}
SQUARE = re.compile(r"\b(plaza|square|triangle|circle|playground|mall|malls|courtyard)\b", re.I)

def kind_value(r):
    k = KIND_SCORE.get(r["kind"], 0.4)
    if r["kind"] == "trail":                                       # a viewpoint, waterfall or summit on it; else how far it runs
        k = 0.75 if r["at"]["on_trail"] else 0.65 if (r["at"]["trail_km"] or 0) >= 3 else 0.55
    if r["kind"] == "park": k = max([k] + [PARK_WHY[s] for s in r["signals"]])
    if r["kind"] in ("park", "garden") and SQUARE.search(r["name"]): k = 0.4 if any("(mapped)" in s for s in r["signals"]) else 0.3
    return k

def score(r):
    hidden = 1.0 if r["langs"] <= 2 else 0.7 if r["langs"] <= 4 else 0.3 if r["langs"] <= 9 else 0.0
    picture = 0.0 if r["was"] else 1.0 if r["has_p18"] else 0.5 if r["has_commons"] else 0.0
    n = 2 + ("wikivoyage" in r["mentions"]) if r["was"] else r["n_mentions"]
    return round(0.50 * kind_value(r) + 0.25 * hidden + 0.10 * min(1, max(0, (n - 1) / 3)) + 0.15 * picture
                 - (0.05 if r.get("fee") == "yes" else 0), 3)

def top(out, cities, n=8):
    rows = [json.loads(l) for l in open(os.path.join(out, "wiki_places.jsonl"))]
    for city in cities:
        print(f"\n{city}: top {n} hidden first of {sum(1 for r in rows if r['city'] == city)} admitted")
        ranked = sorted((r for r in rows if r["city"] == city), key=lambda r: (-r["score"], -r["n_mentions"], not r["wikivoyage"], r["dist_km"], r["id"]))
        for i, r in enumerate(ranked[:n], 1):
            print(f"{i}. {r['label']} ({r['kind']}" + (f", on Wikidata a {r['was']}" + (f" \"{r['wikidata_name']}\"" if r["wikidata_name"] else "") if r["was"] else "") + f", {r['dist_km']:.0f} km) "
                  f"{r['score']:.3f}: " + ("park with " + ", ".join(f"{k} [{v}]" for k, v in sorted(r["signal_from"].items())) + "; " if r["signals"] else "") + f"{r['langs']} Wikipedia language(s); "
                  f"{r['n_mentions']} of 5 sources" + ("; Wikivoyage listing" if r["wikivoyage"] else "") + "; "
                  + ("the picture is of its namesake" if r["was"] else "picture on Wikidata" if r["has_p18"] else "Commons category only" if r["has_commons"] else "no picture known")
                  + f"; mapped as {r['osm']['class']} \"{r['osm']['name']}\" ({r['osm']['by']})" + ("; fee" if r["fee"] == "yes" else ""))

def main():
    args = [a for a in sys.argv[1:] if not a.startswith("--")]
    out, cache, cities = args[0], args[1], args[2:] or list(CITIES)
    if "--top" in sys.argv: return top(out, cities)
    radius = float(next((a.split("=")[1] for a in sys.argv if a.startswith("--radius=")), 100))
    os.makedirs(cache, exist_ok=True); STATE["cache"] = cache
    old = load(os.path.join(cache, "requests.json"))
    STATE["count"], STATE["refusals"], STATE["last"] = old.get("count", {}), old.get("refusals", []), old.get("last", {})
    logf = open(os.path.join(cache, "find.log"), "a")
    def log(s):
        print(s, flush=True); logf.write(s + "\n"); logf.flush()
    raw = [json.loads(l) for p in sorted(glob.glob(os.path.join(out, "raw", "US-*.jsonl"))) for l in open(p)]
    code = 0
    try:
        for city in cities: city_places(city, radius, raw, cache, log)
    except Refused as ex:
        log(f"STOPPED, a server refused: {ex}. Nothing was retried elsewhere; finished cities are written."); code = 2
    try:
        if code == 0:
            rows = [r for p in sorted(glob.glob(os.path.join(cache, "res_*.json"))) for r in load(p)["admitted"]]
            where(sorted({r["qid"] for r in rows if r["qid"] and not bar(r)}), cache, log, most=0 if "--cache-only" in sys.argv else 15)
    except Refused as ex:
        log(f"STOPPED, a server refused: {ex}. Places not asked about stay without a country."); code = 2
    save_counts(); write_outputs(out, cache)
    log(f"requests so far: {STATE['count']}, refusals: {len(STATE['refusals'])}")
    sys.exit(code)

if __name__ == "__main__":
    main()
