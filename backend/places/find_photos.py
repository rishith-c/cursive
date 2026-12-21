#!/usr/bin/env python3
"""The picture finder (docs/how-it-works.md 3.8): up to five pictures a place, best first, from keyless public
APIs. A picture is kept only when all four hold:
  1. licence is public domain, CC0, CC BY or CC BY-SA (the OK_LICENSE gate of enrich_photos.py);
  2. it is at least 1000 px wide;
  3. it is a photograph: JPEG, and neither its title nor a category says map, sign, plaque, scan, postcard ...;
  4. its title, a category or a "depicts" statement NAMES the place. Being near the point never admits a picture.

Where candidates come from, and the rule written on each kept picture:
  wikidata-image    the place's one Wikidata photo (P18), exactly as enrich_photos.py kept it (JPEG or PNG)
  depicts           Commons search haswbstatement:P180=<the place's Qid>, confirmed on the file's own statements
  category          the file sits in the place's own Commons category: the map's wikimedia_commons tag, or
                    Category:<name> whose Wikidata item is the place's Qid, or a category that is exactly the
                    place's name on a picture already admitted by another rule
  title+near        Commons search "<name>" nearcoord:<R km>: the title names the place and the camera is within R
  category+near     same search: a category names the place and the camera is within R
  article+title, article+category   a picture used in the Wikipedia article about the place (the map's wikipedia
                    tag, or an article within 3 km whose title is the name and whose Wikidata item is the place's,
                    or for a place with no Qid is not a settlement), and its own title or category names the place
A rule ending in " (view from)" means the words say "from <place>": it shows the view, not the place. For
viewpoints that is the point; for every other kind it ranks last so the loader can drop it.
R by kind: peak and volcano 12 km (they are photographed from far off), lighthouse 3, beach 2, waterfall and arch
1.5, the rest 1. A one-word or all-kind-word name ("Lookout", "The Beach"): 3 km for peaks, 0.5 km otherwise. In
every near rule the picture goes only to the nearest place of that name among all 50 states' places.

Ranking, best first, by this sum: rule (wikidata-image 40, depicts 35, category 25 and +10 when the title also
names the place, article+title 22, title+near 20, article+category 15, category+near 12; "view from" -30 unless
the place is a viewpoint) + Commons assessment (featured 25, quality 15, valued 10) + shape (landscape 1.2 to 2.4
wide: 10; 1.0 to 1.2 or 2.4 to 3.5: 5; portrait or a longer strip: 0) + size (5 at 12 megapixels and up, less in
proportion below). Ties by file name. At most two pictures of one numbered series per place.

Stores only: file, page, author, license, width, height, rule. No image file is ever downloaded.
Batched (50 titles a call), one call at a time with a pause, maxlag=5. Stops and says so on a 403, on a 429 or
"too busy" three times running, or when the servers stay lagged. Run it again and it goes on where it stopped.

Python standard library only.
Usage: python3 find_photos.py OUT [--near LAT,LON,KM ...] [--regions US-CA,US-TX] [--limit N] [--wikivoyage]
       python3 find_photos.py OUT --report [--near LAT,LON,KM,NAME ...]
With no --near and no --regions: every place. Places given by --near come first.
Reads OUT/raw/*.jsonl, OUT/wikidata.json, OUT/photos.json, OUT/aliases.json.
Writes OUT/photos2.json {place id: [pictures]} and OUT/photos2.progress.json.
"""
import argparse, collections, glob, html, json, math, os, re, sys, time, unicodedata, urllib.error, urllib.parse, urllib.request
from enrich_photos import OK_LICENSE, commons_name, load, save
from build_sql import KIND_WORDS, drop_duplicates, junk

AGENT = "places-photo-lookup/0.3 (batched, with pauses)"
COMMONS, WIKI, VOYAGE = "commons.wikimedia.org", "en.wikipedia.org", "en.wikivoyage.org"
PAUSE, CHUNK, CELL = 0.2, 40, 0.09
EM = "LicenseShortName|Artist|Categories|Assessments"

RADIUS = {"peak": 12, "volcano": 12, "lighthouse": 3, "beach": 2, "waterfall": 1.5, "arch": 1.5}
RULE = {"wikidata-image": 40, "depicts": 35, "category": 25, "article+title": 22, "title+near": 20,
        "article+category": 15, "category+near": 12}
FROM = " (view from)"

# ---------------------------------------------------------------- names

FOLD = {"mt": "mount", "mtn": "mountain", "mtns": "mountains", "st": "saint", "pt": "point", "pk": "peak", "ft": "fort"}
# A name followed by one of these is the name of another thing ("Eagle Peak Road", "Bear Mountain Bridge").
AFTER = set("""road rd trail trailhead street avenue ave drive dr highway hwy way lane blvd boulevard sign signs
 parking lot campground camp lodge inn hotel motel resort school church cemetery station bridge dam reservoir
 lake lakes pond creek river canyon valley wilderness forest park state national county regional preserve reserve
 recreation monument memorial museum visitor visitors center centre ranger picnic marina harbor harbour pier wharf
 golf ranch mine fire wildfire quadrangle district estates village town city township apartments mall plaza winery
 vineyard vineyards brewery elementary high middle college university library airport hospital tunnel fault
 peak mountain mountains hill hills butte mesa ridge rock rocks dome falls fall waterfall beach cove bay point cape
 head island islands spring springs gulch pass gap meadow meadows flat flats basin glacier cave caves cavern caverns
 arch lighthouse light lookout overlook vista viewpoint house hall tower building farm mill club""".split())
# ... unless it only repeats what kind of place this is ("Alamere Falls waterfall").
KIND_OK = {"waterfall": {"waterfall"}, "cave": {"cave", "caves", "cavern", "caverns"}, "arch": {"arch"},
           "volcano": {"volcano", "crater"}, "geyser": {"geyser"}}
# A name with one of these before it is the name of another place ("Little Bear Peak", "Lake Tahoe").
BEFORE = set("""little big north south east west northeast northwest southeast southwest upper lower middle old new
 great grand lesser greater inner outer mount lake point cape fort camp port san santa el la los las de del saint
 twin""".split())
COMMON = KIND_WORDS | set("""peak hill mountain rock rocks falls fall cave arch spring springs hot lighthouse summit
 bench north south east west upper lower big little old sunset sunrise top end bluff cliff cliffs trail park""".split())

def tokens(text):
    """Lower-case words of a title or name: accents and apostrophes gone, CamelCase split, Mt -> mount."""
    text = "".join(c for c in unicodedata.normalize("NFKD", text) if not unicodedata.combining(c))
    text = re.sub(r"\.(jpe?g|png|tiff?|gif|svg|pdf|webp)$", "", text.strip(), flags=re.I)
    text = re.sub(r"(?<=[a-z])(?=[A-Z])", " ", text)
    return [FOLD.get(t, t) for t in re.findall(r"[a-z0-9]+", re.sub(r"['’`]", "", text).lower())]

def key(name):
    return " ".join(tokens(name))

def all_names(name, kind, other=()):
    """The names a picture may use for the place: its name, its other names, and for a lighthouse the usual forms."""
    out = [name] + [n for n in other if n]
    if kind == "lighthouse":
        core = re.sub(r"\s+(light ?house|light station|light|station)$", "", name, flags=re.I)
        if core != name and len(tokens(core)) >= 2: out += [core + " Lighthouse", core + " Light"]
    return out

def names_place(text, name, kind=None):
    """Does this title or category name the place? Returns "plain", "from" (it says "from <place>") or None.
    The name must stand as whole words in order, and must not be part of the name of another thing."""
    t, n = tokens(text), tokens(name)
    if not n or len(n) > len(t): return None
    best = None
    for i in range(len(t) - len(n) + 1):
        if t[i:i + len(n)] != n: continue
        after = t[i + len(n)] if i + len(n) < len(t) else None
        before = t[i - 1] if i else None
        if after in AFTER and after not in KIND_OK.get(kind, ()): continue
        if before in BEFORE: continue
        back = t[max(0, i - 5):i]
        if "from" in back and all(w in ("the", "top", "of", "summit", "a", "atop") for w in back[len(back) - back[::-1].index("from"):]):
            best = best or "from"
        else:
            return "plain"
    return best

def is_name(text, name):
    """Is this category or article title exactly the place's name, give or take "(...)" and ", somewhere"?"""
    return tokens(re.sub(r"\s*\(.*?\)|,.*$", "", text)) == tokens(name) != []

def common_name(name):
    """One word, or only words for a kind of place: a name too common to trust far from the point."""
    t = tokens(name)
    return len(t) < 2 or all(w in COMMON for w in t)

def radius_km(kind, name):
    if common_name(name): return 3.0 if kind in ("peak", "volcano") else 0.5
    return RADIUS.get(kind, 1.0)

NOT_PHOTO = set("""map maps logo diagram chart sign signs signage plaque plaques marker markers poster drawing painting
 engraving illustration sketch lithograph postcard postcards scan scanned newspaper brochure topo topographic
 quadrangle locator icon screenshot stamp flag label document blueprint satellite landsat sentinel modis kiosk
 placard photochrom stereograph stereoview""".split())
NOT_PHOTO_CAT = re.compile(r"\b(maps?|signs?|plaques?|markers|postcards?|paintings?|drawings?|engravings?|logos?|diagrams?|"
                           r"satellite pictures|documents|illustrations|lithographs|photochroms?|stereo cards|coats of arms|"
                           r"historic american (buildings|engineering) survey|detroit publishing|black and white photographs)\b", re.I)

def is_photo(title, cats, mime, names=()):
    """A photograph, as far as title, categories and file type can tell. Words of the place's own name don't count
    against it ("Sign Hill", "Map Rock")."""
    if mime != "image/jpeg": return False
    own = {w for n in names for w in tokens(n)}
    if any(w in NOT_PHOTO and w not in own for w in tokens(title)): return False
    return not any(NOT_PHOTO_CAT.search(c) and not any(names_place(c, n) for n in names) for c in cats)

def km(a, b, c, d):
    p, q = math.radians(a), math.radians(c)
    h = math.sin((q - p) / 2) ** 2 + math.cos(p) * math.cos(q) * math.sin(math.radians(d - b) / 2) ** 2
    return 12742.0 * math.asin(math.sqrt(h))

def nearest_owner(place, at, same):
    """Of all places with this name, is this one the nearest to where the picture was taken? (A twin less than
    1 km further off counts too: the map often holds one place twice.)"""
    mine = km(place["lat"], place["lon"], *at)
    return all(mine <= km(lat, lon, *at) + 1.0 for lat, lon in same)

# ---------------------------------------------------------------- ranking

def score(m, rule, title_names, kind):
    s = RULE[rule.replace(FROM, "")]
    if rule == "category" and title_names: s += 10
    if rule.endswith(FROM) and kind != "view": s -= 30
    a = m["assess"]
    s += 25 if "featured" in a else 15 if "quality" in a else 10 if "valued" in a else 0
    shape = m["w"] / max(m["h"], 1)
    s += 10 if 1.2 <= shape <= 2.4 else 5 if 1.0 <= shape <= 3.5 else 0
    return s + 5 * min(m["w"] * m["h"] / 12e6, 1.0)

def series(file):
    """"Alamere Falls (8483493648).jpg" and "Alamere Falls (8483487232).jpg" are one series."""
    return re.sub(r"[\s_\-.,]*[\(\[]?\d*[\)\]]?$", "", re.sub(r"\.\w+$", "", file)).lower()

def pick(scored, n=5):
    """[(score, picture)] -> the best n, at most two of one numbered series."""
    out, seen = [], collections.Counter()
    for s, p in sorted(scored, key=lambda x: (-x[0], x[1]["file"])):
        if seen[series(p["file"])] >= 2: continue
        seen[series(p["file"])] += 1; out.append(p)
        if len(out) == n: break
    return out

# ---------------------------------------------------------------- requests

class Stop(Exception):
    pass

class Api:
    def __init__(self, counts=None, refusals=None):
        self.counts, self.refusals, self.soft = collections.Counter(counts or {}), list(refusals or []), 0

    def refused(self, what, limit=3):
        self.soft += 1; self.refusals.append(f"{time.strftime('%H:%M:%S')} {what}"); print(f"  refused: {what}", flush=True)
        if self.soft >= limit: raise Stop(f"{what}, {self.soft} times running")
        time.sleep(15 * 3 ** (self.soft - 1))

    def get(self, host, what, **p):
        """One API call. Returns the answer, or None for an error that concerns only this one question."""
        p.update(format="json", maxlag=5)
        q = urllib.parse.urlencode(p)
        url, data = (f"https://{host}/w/api.php", q.encode()) if len(q) > 3000 else (f"https://{host}/w/api.php?{q}", None)
        lagged = broken = 0
        while True:
            time.sleep(PAUSE); self.counts[what] += 1
            try:
                with urllib.request.urlopen(urllib.request.Request(url, data=data, headers={"User-Agent": AGENT}), timeout=60) as r:
                    j = json.loads(r.read())
            except urllib.error.HTTPError as ex:
                if ex.code == 403: self.refusals.append(f"403 {host} {what}"); raise Stop(f"403 from {host} on {what}")
                if ex.code == 429: self.refused(f"429 from {host} on {what}"); continue
                broken += 1
                if broken >= 5: raise Stop(f"HTTP {ex.code} from {host}, 5 times")
                time.sleep(8 * broken); continue
            except Exception as ex:
                broken += 1
                if broken >= 5: raise Stop(f"no answer from {host}: {str(ex)[:80]}")
                time.sleep(8 * broken); continue
            code = (j.get("error") or {}).get("code") if isinstance(j, dict) else None
            if code is None: self.soft = 0; return j
            if code == "maxlag":
                lagged += 1; self.counts["lagged"] += 1
                if lagged >= 12: raise Stop(f"{host} stayed lagged")
                time.sleep(min(30, 5 * lagged)); continue
            if code == "ratelimited" or "too-busy" in code: self.refused(f"{code} from {host} on {what}"); continue
            self.counts["question errors"] += 1; print(f"  {what}: {code}", flush=True); return None

    def pages(self, host, what, **p):
        """A query, following "continue" for the properties (not for the generator). Returns the pages by title."""
        out, cont = {}, {}
        for _ in range(6):
            j = self.get(host, what, action="query", **p, **cont)
            if not j: break
            q = j.get("query") or {}
            back = {x["to"]: x["from"] for k in ("redirects", "normalized") for x in q.get(k, [])}
            for pg in (q.get("pages") or {}).values():
                t = pg.get("title", "")
                while t in back: pg.setdefault("asked", []).append(back[t]); t = back[t]
                old = out.setdefault(pg.get("title", ""), pg)
                for k, v in pg.items():
                    if isinstance(v, list) and old is not pg: old[k] = old.get(k, []) + [x for x in v if x not in old.get(k, [])]
                    else: old.setdefault(k, v)
            cont = j.get("continue") or {}
            if not cont or any(k[0] == "g" for k in cont if k != "continue"): break
        return out

def clean(v):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", "", v))).strip()[:80]

def meta(pg):
    """What we need to know of a Commons file, from one page of an imageinfo answer; None if it has no file."""
    ii = (pg.get("imageinfo") or [None])[0]
    if not ii or pg.get("imagerepository") == "": return None
    v = lambda k: ((ii.get("extmetadata") or {}).get(k) or {}).get("value", "") or ""
    co = (pg.get("coordinates") or [None])[0]
    return {"file": pg["title"][5:], "lic": v("LicenseShortName").strip(), "author": clean(v("Artist")) or "Unknown",
            "w": ii.get("width", 0), "h": ii.get("height", 0), "mime": ii.get("mime"),
            "cats": [c for c in v("Categories").split("|") if c], "assess": v("Assessments").lower(),
            "at": (co["lat"], co["lon"]) if co else None}

FILE_PROPS = dict(prop="imageinfo|coordinates", iiprop="extmetadata|size|mime", iiextmetadatafilter=EM, colimit=500)

class Finder:
    def __init__(self, api, wd, aliases, rows, voyage=False):
        self.api, self.wd, self.info, self.cat_files = api, wd, {}, {}
        self.hosts = [WIKI] + ([VOYAGE] if voyage else [])
        self.aliases = aliases
        self.same = collections.defaultdict(list)          # name -> every point of that name, all states
        for r in rows: self.same[key(r["name"])].append((r["lat"], r["lon"]))

    def learn(self, pages):
        for t, pg in pages.items():
            if not t.startswith("File:"): continue
            m = meta(pg)
            for name in [t[5:]] + [a[5:] for a in pg.get("asked", []) if a.startswith("File:")]:
                self.info[name] = m if m or name not in self.info else self.info[name]

    def names(self, r):
        return all_names(r["name"], r["kind"], self.aliases.get(r["tags"].get("wikidata"), []))

    def names_it(self, r, text):
        got = [names_place(text, n, r["kind"]) for n in self.names(r)]
        return "plain" if "plain" in got else "from" if "from" in got else None

    def category_files(self, cat):
        """The first 60 files of a Commons category."""
        if cat not in self.cat_files:
            pages = self.api.pages(COMMONS, "category files", generator="categorymembers", gcmtitle="Category:" + cat,
                                   gcmtype="file", gcmlimit=60, **FILE_PROPS)
            self.learn(pages); self.cat_files[cat] = [t[5:] for t in pages if t.startswith("File:")]
        return self.cat_files[cat]

    def depicts(self, places, cand):
        """Commons files whose "depicts" statement is a place's Wikidata entry."""
        by_q = collections.defaultdict(list)
        for r in places:
            if re.fullmatch(r"Q\d+", r["tags"].get("wikidata", "")): by_q[r["tags"]["wikidata"]].append(r)
        groups, cur = [], []
        for q in sorted(by_q):                                   # a search may be 300 characters long
            if len("haswbstatement:" + "|".join("P180=" + x for x in cur + [q])) > 290: groups.append(cur); cur = []
            cur.append(q)
        if cur: groups.append(cur)
        hits = {}
        def search(qs, limit):
            j = self.api.get(COMMONS, "depicts search", action="query", list="search", srnamespace=6, srlimit=limit, srprop="",
                             srsearch="haswbstatement:" + "|".join("P180=" + x for x in qs))
            s = (j or {}).get("query", {})
            for h in s.get("search", []): hits[h["pageid"]] = h["title"][5:]
            return s.get("searchinfo", {}).get("totalhits", 0)
        for g in groups:
            if search(g, 100) > 100 and len(g) > 1:              # one famous place crowds out the rest: ask one by one
                for q in g: search([q], 40)
        ids = sorted(hits)
        for i in range(0, len(ids), 50):
            j = self.api.get(COMMONS, "depicts read", action="wbgetentities", ids="|".join(f"M{x}" for x in ids[i:i + 50]), props="claims")
            for mid, e in ((j or {}).get("entities") or {}).items():
                st = e.get("statements") or {}
                for s in (st.get("P180", []) if isinstance(st, dict) else []):
                    q = ((s.get("mainsnak") or {}).get("datavalue") or {}).get("value", {}).get("id")
                    for r in by_q.get(q, []): cand[r["id"]].setdefault(hits[int(mid[1:])], "depicts")

    def own_categories(self, places, cand):
        """Files in the place's own category: the map's tag, or Category:<name> tied to the place's Wikidata entry."""
        ask = collections.defaultdict(list)
        for r in places:
            tag = urllib.parse.unquote(r["tags"].get("wikimedia_commons", "")).replace("_", " ").strip()
            if tag.startswith("Category:"): r["cat"] = tag[9:]; continue
            if re.fullmatch(r"Q\d+", r["tags"].get("wikidata", "")):
                for n in self.names(r)[:3]:
                    if not BAD_TITLE.search(n): ask["Category:" + n[:1].upper() + n[1:]].append(r)
        titles = sorted(ask)
        for i in range(0, len(titles), 50):
            pages = self.api.pages(COMMONS, "category check", titles="|".join(titles[i:i + 50]), prop="pageprops", ppprop="wikibase_item")
            for t, pg in pages.items():
                for a in [t] + pg.get("asked", []):
                    for r in ask.get(a, []):
                        if "missing" not in pg and (pg.get("pageprops") or {}).get("wikibase_item") == r["tags"]["wikidata"]:
                            r.setdefault("cat", t[9:])
        for r in places:
            if r.get("cat"):
                for f in self.category_files(r["cat"]): cand[r["id"]].setdefault(f, "category")

    def articles(self, places, soft):
        """Pictures used in the Wikipedia (or Wikivoyage) article about the place. They still have to name it."""
        for host in self.hosts:
            want = collections.defaultdict(list)             # article title -> [(place, trusted)]
            cells = collections.defaultdict(list)
            for r in places:
                w = r["tags"].get("wikipedia", "")
                if host == WIKI and w.startswith("en:") and not BAD_TITLE.search(w): want[urllib.parse.unquote(w[3:]).replace("_", " ")].append((r, True))
                cells[cell(r)].append(r)
            for (a, b), rs in sorted(cells.items()):
                j = self.api.get(host, "article geosearch", action="query", list="geosearch", gslimit=500, gsradius=10000,
                                 gscoord=f"{(a + 0.5) * CELL:.5f}|{(b + 0.5) * CELL:.5f}")
                for g in ((j or {}).get("query") or {}).get("geosearch", []):
                    for r in rs:
                        if km(r["lat"], r["lon"], g["lat"], g["lon"]) <= 3.0 and any(is_name(g["title"], n) for n in self.names(r)):
                            want[g["title"]].append((r, False))
            titles = sorted(want)
            for i in range(0, len(titles), 50):
                pages = self.api.pages(host, "article read", titles="|".join(titles[i:i + 50]), redirects=1, imlimit=500, pilimit=50,
                                       prop="pageprops|pageimages|description|images", ppprop="wikibase_item", piprop="name")
                for t, pg in pages.items():
                    files = ([pg["pageimage"].replace("_", " ")] if pg.get("pageimage") else []) + [x["title"][5:] for x in pg.get("images", [])]
                    files = [f for f in dict.fromkeys(files) if re.search(r"\.jpe?g$", f, re.I)][:25]
                    for a in [t] + pg.get("asked", []):
                        for r, trusted in want.get(a, []):
                            q, item = r["tags"].get("wikidata"), (pg.get("pageprops") or {}).get("wikibase_item")
                            about = trusted or (item == q if q else not settlement(pg.get("description")))
                            if about:
                                for f in files: soft[r["id"]].setdefault(f, "article")

    def near(self, r, cand):
        """Commons pictures taken near the point whose words hold the name. Kept only if title or category names it."""
        name = re.sub(r'["\\]', " ", r["name"]).strip()
        if len(key(name)) < 4: return
        rad = radius_km(r["kind"], r["name"])
        pages = self.api.pages(COMMONS, "near search", generator="search", gsrnamespace=6, gsrlimit=30, **FILE_PROPS,
                               gsrsearch=f'"{name}" nearcoord:{int(rad * 1000)}m,{r["lat"]:.5f},{r["lon"]:.5f} filemime:image/jpeg filew:>999')
        self.learn(pages)
        same = [p for n in self.names(r) for p in self.same.get(key(n), [])]
        for t in pages:
            m = self.info.get(t[5:])
            if not m or not m["at"] or km(r["lat"], r["lon"], *m["at"]) > rad or not nearest_owner(r, m["at"], same): continue
            how = self.names_it(r, m["file"])
            if how: cand[r["id"]].setdefault(m["file"], "title+near" + (FROM if how == "from" else "")); continue
            hows = [self.names_it(r, c) for c in m["cats"]]
            if "plain" in hows or "from" in hows:
                cand[r["id"]].setdefault(m["file"], "category+near" + ("" if "plain" in hows else FROM))

    def fetch(self, files):
        todo = sorted(f for f in set(files) if f not in self.info)
        for i in range(0, len(todo), 50):
            self.learn(self.api.pages(COMMONS, "file read", titles="|".join("File:" + f for f in todo[i:i + 50]), redirects=1, **FILE_PROPS))
            for f in todo[i:i + 50]: self.info.setdefault(f, None)

    def anchored_categories(self, places, cand):
        """A category that is exactly the place's name, found on a picture already admitted, brings its other files."""
        for r in places:
            if r.get("cat") or common_name(r["name"]) or not 0 < len(cand[r["id"]]) < 12: continue
            for f in list(cand[r["id"]]):
                m = self.info.get(f)
                if not m or not self.admit(r, f, cand[r["id"]][f]): continue
                cat = next((c for c in m["cats"] if any(is_name(c, n) for n in self.names(r))), None)
                if cat:
                    for g in self.category_files(cat): cand[r["id"]].setdefault(g, "category")
                    break

    def admit(self, r, f, rule):
        """The gate. Returns (score, picture) or None."""
        m = self.info.get(f)
        if not m or not OK_LICENSE.match(m["lic"]) or m["w"] < 1000: return None
        names = self.names(r)
        title = self.names_it(r, m["file"])
        if rule == "wikidata-image":
            if m["mime"] not in ("image/jpeg", "image/png"): return None
        else:
            if not is_photo(m["file"], m["cats"], m["mime"], names): return None
            if rule == "article":
                hows = [self.names_it(r, c) for c in m["cats"]]
                if title: rule = "article+title" + (FROM if title == "from" else "")
                elif "plain" in hows or "from" in hows: rule = "article+category" + ("" if "plain" in hows else FROM)
                else: return None
            elif rule in ("depicts", "category") and title == "from": rule += FROM
        pic = {"file": m["file"], "page": "https://commons.wikimedia.org/wiki/File:" + urllib.parse.quote(m["file"].replace(" ", "_")),
               "author": m["author"], "license": m["lic"], "width": m["w"], "height": m["h"], "rule": rule}
        return score(m, rule, title == "plain", r["kind"]), pic

    def find(self, places):
        """All sources for one chunk of places -> {place id: [pictures, best first]}."""
        cand = {r["id"]: {} for r in places}                 # file -> rule, strongest rule first
        soft = {r["id"]: {} for r in places}
        for r in places:
            f = self.wd.get(r["tags"].get("wikidata"), {}).get("file")
            if f: cand[r["id"]][f] = "wikidata-image"
        self.depicts(places, cand)
        self.own_categories(places, cand)
        self.articles(places, soft)
        for r in places: self.near(r, cand)
        self.fetch([f for d in (cand, soft) for v in d.values() for f in v])
        self.anchored_categories(places, cand)
        out = {}
        for r in places:
            both = dict(soft[r["id"]]); both.update(cand[r["id"]])
            got = {}
            for f, rule in both.items():
                a = self.admit(r, f, rule)
                if a and (a[1]["file"] not in got or got[a[1]["file"]][0] < a[0]): got[a[1]["file"]] = a
            if got: out[r["id"]] = pick(list(got.values()))
        if len(self.info) > 60000: self.info.clear(); self.cat_files.clear()
        return out

SETTLEMENT = re.compile(r"\b(city|town|village|community|census|unincorporated|neighbou?rhood|township|settlement|borough|hamlet|"
                        r"school|station|company|hotel|resort|church|album|film|ship|band|song|disambiguation)\b", re.I)

def settlement(description):
    """Is this Wikipedia short description about a town, a school, a film ... and not a landform? The words before
    "in" or "of" say what the thing is ("Unincorporated community in California"); no description counts as yes."""
    return not description or bool(SETTLEMENT.search(re.split(r"\b(?:in|of|on|near|at)\b|,", description)[0]))

BAD_TITLE = re.compile(r"[|#<>\[\]{}]")

def cell(r):
    return (math.floor(r["lat"] / CELL), math.floor(r["lon"] / CELL))

# ---------------------------------------------------------------- main

def read_rows(out):
    return [json.loads(l) for f in sorted(glob.glob(os.path.join(out, "raw", "US-*.jsonl"))) for l in open(f)]

def report(out, circles):
    """Coverage before (the one Wikidata photo) and after (photos2.json), counted on the rows the loader keeps."""
    wd, ph, p2 = load(os.path.join(out, "wikidata.json")), load(os.path.join(out, "photos.json")), load(os.path.join(out, "photos2.json"))
    done = set(load(os.path.join(out, "photos2.progress.json")).get("done", []))
    rows = drop_duplicates([r for r in read_rows(out) if not junk(r)], wd, ph)
    old = lambda r: bool(ph.get(wd.get(r["tags"].get("wikidata"), {}).get("file") or ""))
    def line(label, rs):
        n, b, s = len(rs), sum(old(r) for r in rs), [r for r in rs if r["id"] in done]
        a = sum(1 for r in s if p2.get(r["id"])); sb = sum(old(r) for r in s)
        pct = lambda x, y: f"{100 * x / y:5.1f}%" if y else "    - "
        print(f"{label:22} places {n:6}  before {b:5} {pct(b, n)}   searched {len(s):6}: before {sb:5} {pct(sb, len(s))}  after {a:5} {pct(a, len(s))}")
    print(f"{len(rows)} places the loader keeps, {len(done)} searched so far, {len(p2)} with pictures in photos2.json")
    for k in sorted({r["kind"] for r in rows}): line(k, [r for r in rows if r["kind"] == k])
    line("all kinds", rows)
    for reg in sorted({r["region"] for r in rows if r["id"] in done}): line(reg, [r for r in rows if r["region"] == reg])
    for lat, lon, d, name in circles:
        line(f"{name} {d:g} km", [r for r in rows if km(lat, lon, r["lat"], r["lon"]) <= d])
    rules = collections.Counter(p["rule"] for v in p2.values() for p in v)
    first = collections.Counter(v[0]["rule"] for v in p2.values() if v)
    print("pictures by rule:", dict(rules.most_common())); print("first picture by rule:", dict(first.most_common()))
    print("pictures per place with any:", round(sum(len(v) for v in p2.values()) / max(len(p2), 1), 2))

def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("out"); ap.add_argument("--near", action="append", default=[]); ap.add_argument("--regions", default="")
    ap.add_argument("--limit", type=int, default=0); ap.add_argument("--wikivoyage", action="store_true"); ap.add_argument("--report", action="store_true")
    a = ap.parse_args()
    circles = [(float(x[0]), float(x[1]), float(x[2]), x[3] if len(x) > 3 else f"{x[0]},{x[1]}") for x in (n.split(",") for n in a.near)]
    if a.report: return report(a.out, circles)
    rows = read_rows(a.out)
    p2_path, pr_path = os.path.join(a.out, "photos2.json"), os.path.join(a.out, "photos2.progress.json")
    p2, pr = load(p2_path), load(pr_path)
    done = set(pr.get("done", []))
    regions = set(filter(None, a.regions.split(",")))
    good = [r for r in rows if not junk(r)]
    order = lambda rs: sorted(rs, key=lambda r: (cell(r), r["id"]))
    first = order([r for r in good if any(km(lat, lon, r["lat"], r["lon"]) <= d for lat, lon, d, _ in circles)])
    rest = order([r for r in good if (r["region"] in regions or not (regions or circles))])
    todo = [r for r in dict((r["id"], r) for r in first + rest).values() if r["id"] not in done]
    if a.limit: todo = todo[:a.limit]
    api = Api(pr.get("requests"), pr.get("refusals"))
    finder = Finder(api, load(os.path.join(a.out, "wikidata.json")), load(os.path.join(a.out, "aliases.json")), rows, a.wikivoyage)
    print(f"{len(rows)} places read, {len(done)} done before, {len(todo)} to do now", flush=True)
    start, stopped = time.time(), None
    def keep():
        save(p2_path, p2)
        save(pr_path, {"done": sorted(done), "requests": dict(api.counts), "refusals": api.refusals, "stopped": stopped,
                       "updated": time.strftime("%Y-%m-%d %H:%M:%S")})
    for i in range(0, len(todo), CHUNK):
        chunk = [dict(r) for r in todo[i:i + CHUNK]]
        try:
            found = finder.find(chunk)
        except Stop as ex:
            stopped = str(ex); keep(); print(f"STOPPED: {stopped}. Progress is saved; nothing was pushed through.", flush=True); sys.exit(2)
        for r in chunk:
            done.add(r["id"]); p2.pop(r["id"], None)
        p2.update(found); keep()
        n = min(i + CHUNK, len(todo)); calls = sum(v for k, v in api.counts.items() if k not in ("lagged", "question errors"))
        print(f"  {n}/{len(todo)} places, {len(p2)} with pictures, {calls} calls, {(time.time() - start) / n:.2f} s a place", flush=True)
    keep(); print(f"DONE {len(done)} places searched, {len(p2)} with pictures. Calls: {dict(api.counts)}", flush=True)

if __name__ == "__main__":
    main()
