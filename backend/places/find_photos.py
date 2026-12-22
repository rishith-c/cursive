#!/usr/bin/env python3
"""The picture finder (docs/how-it-works.md 3.8): up to five pictures a place, best first, from keyless public
APIs. A picture is kept only when all four hold:
  1. licence is public domain, CC0, CC BY or CC BY-SA (the OK_LICENSE gate of enrich_photos.py);
  2. it is at least 1000 px wide;
  3. it is a photograph of a place: JPEG, no more than four times as wide as high (that drops banner crops), and
     neither its title nor a category says map, sign, plaque, scan, postcard, banner, town hall ..., and neither
     those nor the start of its description say its subject is an animal, a plant or people (a sanderling "at
     Ocean Beach" is in the beach's category and names the beach, and is still a picture of a bird);
  4. its title, a category or a "depicts" statement NAMES the place. Being near the point never admits a picture.

Where candidates come from, and the rule written on each kept picture:
  wikidata-image    the place's one Wikidata photo (P18), exactly as enrich_photos.py kept it (JPEG or PNG)
  depicts           Commons search haswbstatement:P180=<the place's Qid>, confirmed on the file's own statements:
                    the place is the only thing depicted or is marked prominent, or the title names it too
  category          the file sits in the place's own Commons category: the map's wikimedia_commons tag, or
                    Category:<name> whose Wikidata item is the place's Qid, or a category that is exactly the
                    place's name on a picture already admitted by another rule. A file there whose title
                    has a word for this kind of place but not this place's name is left out: it is titled
                    after another one ("Mile Rocks Lighthouse" in Point Bonita Lighthouse's category; the same
                    goes for depicts). In every case the category's
                    own parent categories must say it is this kind of place ("Beaches of Texas" for a beach)
                    and must not say it is a town: "Surfside Beach" the beach is not "Surfside Beach" the city
  title+near        Commons files with coordinates within R of the point (one 10 km search is shared by the places
                    inside it, so a place is covered out to at least min(R, 5 km); the nearest 500 only): the title names the
                    place, at its start or after "at", "of", "from" and the like (and, for a one-word or
                    all-kind-word name, also has a word for its kind). (A text search with nearcoord: would also reach names held only in a category, but
                    it answered "too busy" every second time, so it is not used.)
  article+title, article+category   a picture used in the Wikipedia article about the place (the map's wikipedia
                    tag, or the article titled with the place's name when its Wikidata item is the place's or, for
                    a place with no Qid, its coordinates are within 3 km and it is not about a settlement), and
                    the picture's own title or category names the place
A rule ending in " (view from)" means the words say "from <place>": it shows the view, not the place. For
viewpoints that is the point; for every other kind it ranks last so the loader can drop it.
R by kind: peak and volcano 10 km (they are photographed from far off; 10 is the API's limit), lighthouse 3,
beach 2, waterfall and arch 1.5, the rest 1. A one-word or all-kind-word name ("Lookout", "The Beach"): 3 km for peaks, 0.5 km otherwise. In
the near rule the picture goes only to the nearest place of that name among all 50 states' places.

Ranking, best first, by this sum: rule (wikidata-image 40, depicts 35, category 25 and +10 when the title also
names the place, article+title 22, title+near 20, article+category 15; "view from" -30 unless the place is a
viewpoint) + Commons assessment (featured 25, quality 15, valued 10) + shape (landscape 1.2 to 2.4
wide: 10; 1.0 to 1.2 or 2.4 to 3.5: 5; portrait or a longer strip: 0) + size (5 at 12 megapixels and up, less in
proportion below). Ties by file name. At most two pictures of one numbered series per place.

Stores only: file, page, author, license, width, height, rule. No image file is ever downloaded.
Requests: the User-Agent carries no contact, so Wikimedia allows 10 requests a minute (200 with a contact; see
mediawiki.org/wiki/Wikimedia_APIs/Rate_limits). So: one call every --gap seconds (7) across all hosts, 50 titles
a call where the API allows, maxlag=5. On a 429 it waits out Retry-After once; a second 429 on the same day (the
progress file remembers), any 403, or servers that stay lagged stop the run, and it says so. A search answered "too busy" is tried once more a minute later,
then left out and counted; five of those stop the run too. Run it again and it goes on where it stopped.
--cache FILE keeps every answer, so a rule can be changed and the same places judged again (--redo) with no new
calls; --offline makes sure of it: a question that is not in the cache gets no answer and no call is made. Places are taken in a fixed shuffled order, so any run cut short is a fair sample of what it was given.

Python standard library only.
--missing: only places the loader gives no picture. --wiki: also the loaded Wikipedia places. --again: judge every
place done before once more with the current rules (answers come from --cache).
Usage: python3 find_photos.py OUT [--near LAT,LON,KM ...] [--regions US-CA,US-TX] [--limit N] [--gap SECONDS] [--cache FILE]
                                  [--redo] [--offline] [--wikivoyage]
       python3 find_photos.py OUT --report [--near LAT,LON,KM,NAME ...]
With no --near and no --regions: every place. Places given by --near come first. --limit N: the first N of them.
Reads OUT/raw/*.jsonl, OUT/wikidata.json, OUT/photos.json, OUT/aliases.json.
Writes OUT/photos2.json {place id: [pictures]} and OUT/photos2.progress.json.
"""
import argparse, collections, glob, hashlib, html, json, math, os, re, sys, time, unicodedata, urllib.error, urllib.parse, urllib.request
from enrich_photos import OK_LICENSE, commons_name, load, save
from build_sql import KIND_WORDS, drop_duplicates, junk

AGENT = "places-photo-lookup/0.3 (batched, with pauses)"
COMMONS, WIKI, VOYAGE = "commons.wikimedia.org", "en.wikipedia.org", "en.wikivoyage.org"
GAP, CHUNK = 7.0, 40                                         # seconds between calls; places worked on together
EM = "LicenseShortName|Artist|Categories|Assessments|ImageDescription"

RADIUS = {"peak": 10, "volcano": 10, "hill": 10, "lighthouse": 3, "beach": 2, "waterfall": 1.5, "arch": 1.5,
          "nature_reserve": 3, "trail": 3, "lake": 2, "park": 1.5}
RULE = {"wikidata-image": 40, "depicts": 35, "category": 25, "article+title": 22, "title+near": 20,
        "article+category": 15}
FROM = " (view from)"

# ---------------------------------------------------------------- names

FOLD = {"mt": "mount", "mtn": "mountain", "mtns": "mountains", "st": "saint", "pt": "point", "pk": "peak", "ft": "fort"}
# Reading 60 admitted pictures showed that a list of words that must NOT follow a name never ends ("Mt. Vaca
# Doppler Radar weather station", "Communications Hill Stairs", "One Rincon Hill, North Tower"). So it is the other
# way round: the name must stand alone. Before it: the start, punctuation, a number or one of BEFORE_OK. After it:
# the end, punctuation, a number, one of AFTER_OK, or a word that only repeats the kind ("Alamere Falls waterfall").
STATES = set("""alabama alaska arizona arkansas california colorado connecticut delaware florida georgia hawaii idaho
 illinois indiana iowa kansas kentucky louisiana maine maryland massachusetts michigan minnesota mississippi missouri
 montana nebraska nevada ohio oklahoma oregon pennsylvania tennessee texas utah vermont virginia washington wisconsin
 wyoming al ak az ar ca co ct de fl ga hi id il ia ks ky la me md ma mi mn ms mo ne nv nh nj nm ny nc nd oh ok
 or pa ri sc sd tn tx ut vt va wa wv wi wy usa us""".split())
BEFORE_OK = STATES | set("at of from near on in the atop above below to toward towards and over behind by around along".split())
AFTER_OK = STATES | set("""from in at on near seen viewed summit top panorama pano sunset sunrise aerial and with looking
 during after before winter summer spring autumn snow as is by january february march april may june july august
 september october november december""".split())
KIND_OK = {"waterfall": {"waterfall"}, "cave": {"cave", "caves", "cavern", "caverns"}, "arch": {"arch"},
           "volcano": {"volcano", "crater"}, "geyser": {"geyser"}}
PUNCT = re.compile(r"[,;:()\[\]{}/|–—.\-]")
# A one-word or all-kind-word name ("Montara", "Lookout") is trusted in a title only beside a word for its kind.
KIND_TITLE = {"view": "view viewpoint overlook lookout vista point scenic", "peak": "peak mountain mount summit hill butte ridge dome rock",
              "volcano": "peak mountain mount summit hill butte crater volcano cone", "beach": "beach cove", "waterfall": "falls fall waterfall cascade",
              "cave": "cave caves cavern caverns", "arch": "arch bridge", "lighthouse": "lighthouse light", "hot_spring": "spring springs",
              "geyser": "geyser",
              # the kinds of the places that came from Wikipedia
              "hill": "peak mountain mount summit hill butte ridge dome rock", "park": "park", "garden": "garden gardens arboretum conservatory",
              "nature_reserve": "preserve reserve refuge sanctuary park forest", "trail": "trail greenway path", "bridge": "bridge",
              "lake": "lake pond reservoir", "pier": "pier wharf", "wetland": "marsh wetland wetlands swamp", "spring": "spring springs",
              "historic_site": ""}
COMMON = KIND_WORDS | set("""peak hill mountain rock rocks falls fall cave arch spring springs hot lighthouse summit
 bench north south east west upper lower big little old sunset sunrise top end bluff cliff cliffs trail park""".split())

def words(text):
    """[(word, text between it and the word before)] of a title or name: lower case, accents and apostrophes gone,
    CamelCase split, Mt -> mount."""
    text = "".join(c for c in unicodedata.normalize("NFKD", text) if not unicodedata.combining(c))
    text = re.sub(r"\.(jpe?g|png|tiff?|gif|svg|pdf|webp)$", "", text.strip(), flags=re.I)
    text = re.sub(r"['’`]", "", re.sub(r"(?<=[a-z])(?=[A-Z])", " ", text)).lower()
    out, end = [], 0
    for m in re.finditer(r"[a-z0-9]+", text):
        out.append((FOLD.get(m.group(), m.group()), text[end:m.start()])); end = m.end()
    return out

def tokens(text):
    return [w for w, _ in words(text)]

def key(name):
    return " ".join(tokens(name))

def all_names(name, kind, other=()):
    """The names a picture may use for the place: its name, its other names, and for a lighthouse the usual forms."""
    out = [name] + [n for n in other if n]
    if kind == "lighthouse":
        core = re.sub(r"\s+(light ?house|light station|light|station)$", "", name, flags=re.I)
        if core != name and len(tokens(core)) >= 2: out += [core + " Lighthouse", core + " Light"]
    return out

def names_place(text, name, kind=None, head=False):
    """Does this title or category name the place? Returns "plain", "from" (it says "from <place>") or None.
    The name must stand as whole words in order, and alone: not as part of the name of another thing.
    head=True also wants it at the start or after a word like "at" or "of", not after a dash or comma, where a
    name is often only the town the picture was taken in ("Bean Creek - Mount Hermon,CA")."""
    w, n = words(text), tokens(name)
    t = [x for x, _ in w]
    if not n or len(n) > len(t): return None
    best = None
    for i in range(len(t) - len(n) + 1):
        if t[i:i + len(n)] != n: continue
        j = i + len(n)
        if j < len(t) and not (PUNCT.search(w[j][1]) or t[j].isdigit() or t[j] in AFTER_OK or t[j] in KIND_OK.get(kind, ())): continue
        if i and not ((PUNCT.search(w[i][1]) and not head) or all(x.isdigit() for x in t[:i]) or t[i - 1] in BEFORE_OK): continue
        back = t[max(0, i - 7):i]
        if "from" in back and all(x in ("the", "top", "of", "summit", "a", "atop", "just", "below", "near") for x in back[len(back) - back[::-1].index("from"):]):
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
 placard photochrom stereograph stereoview banner
 office townhall hall ems police firehouse school church store shop restaurant cafe hotel motel apartments condos
 condominium cemetery bank mall library citizens mayor council parade festival concert wedding portrait selfie""".split())
NOT_PHOTO_CAT = re.compile(r"\b(maps?|signs?|plaques?|markers|postcards?|paintings?|drawings?|engravings?|logos?|diagrams?|"
                           r"satellite pictures|banners|documents|illustrations|lithographs|photochroms?|stereo cards|coats of arms|"
                           r"historic american (buildings|engineering) survey|detroit publishing|black and white photographs|"
                           r"national archives|digital public library of america|library of congress|fictional|photomontages?|internet archive book images|aerial photographs from airplanes|"
                           r"manipulated|digital art)\b", re.I)

# What the picture is of, when it is not the place: seen in the title, a category or the start of the description.
SUBJECT = set("""bird birds shorebirds gull gulls pelican pelicans crow crows animal animals mammal mammals wildlife fauna
 whale whales seal seals dog dogs horse horses deer elk coyote snake snakes lizard lizards fish crab crabs jellyfish
 insect insects butterfly butterflies flower flowers wildflowers plant plants flora fungi mushroom mushrooms lichen
 people person men women man woman boy girl child children family scouts hikers climbers surfers swimmers tourists
 crowd selfie carcass dead graffiti litter trash car cars automobile automobiles vehicle vehicles aircraft
 helicopter protest demonstration ship ships uss shipwreck shipwrecks wreck disaster disasters""".split())

def is_photo(title, cats, mime, names=(), description=""):
    """A photograph of a place, as far as title, categories, description and file type can tell: not a map, a sign
    or a scan, not the town hall or the post office, and not a bird, a plant or people who happen to be there.
    Words of the place's own name don't count against it ("Sign Hill", "Seal Rocks")."""
    if mime != "image/jpeg": return False
    own = {w for n in names for w in tokens(n)}
    if any(w in NOT_PHOTO | SUBJECT and w not in own for w in tokens(title)): return False
    if any(w in SUBJECT and w not in own for w in tokens(description)[:20]): return False
    for c in cats:
        rest = [w for w in tokens(c) if w not in own]
        if NOT_PHOTO_CAT.search(" ".join(rest)) or any(w in SUBJECT for w in rest) or species(c): return False
    return True

NOT_LATIN = set("area vista sierra mesa lava tundra panorama plaza delta marina campus status museum stadium album aquarium "
                "tennis analysis oasis ski taxi data media peninsula caldera cordillera savanna".split())

def species(category):
    """Is this category the Latin name of a species ("Calidris alba", "Aurelia labiata")? Then the picture is of it."""
    m = re.fullmatch(r"[A-Z][a-z]{3,} ([a-z]{4,})(?: \(.*\)| in .*| (?:subsp|var)\. .*)?", category)
    return bool(m) and m.group(1) not in NOT_LATIN and bool(re.search(r"(a|us|um|is|ae|i|ii|ensis|oides)$", m.group(1)))

TOWN_CAT = re.compile(r"\b(cities|towns|villages|census-designated|unincorporated|communities|populated places|"
                      r"neighbou?rhoods|municipalities|boroughs|hamlets|suburbs|districts)\b", re.I)
HIGH = r"\b(mountains?|hills?|peaks?|summits?|volcano(es)?|buttes?|mesas?|ridges?|rock formations|inselbergs|domes|landforms|cinder cones|calderas|craters|monoliths)\b"
KIND_CAT = {k: re.compile(v, re.I) for k, v in {
    "peak": HIGH, "volcano": HIGH, "beach": r"\b(beaches|coves)\b", "waterfall": r"\b(waterfalls|cascades)\b",
    "lighthouse": r"\b(lighthouses|light stations)\b", "cave": r"\b(caves|caverns|lava tubes|grottoes)\b",
    "arch": r"\b(arches|natural bridges|rock formations)\b", "view": r"\b(viewpoints|overlooks|vistas|lookouts|observation)\b",
    "hot_spring": r"\b(springs|geothermal)\b", "geyser": r"\b(geysers|geothermal)\b", "hill": HIGH,
    "park": r"\b(parks|gardens|squares|plazas|preserves|forests|recreation areas|open spaces?|greenways|waterfronts?|playgrounds)\b",
    "garden": r"\b(gardens|arboreta|arboretums|conservatories|parks)\b",
    "nature_reserve": r"\b(reserves|preserves|parks|refuges|wilderness|forests|protected areas|natural areas|sanctuaries|wetlands|"
                      r"marshes|open spaces?|landmarks|islands|recreation areas|seashores|lakeshores)\b",
    "trail": r"\b(trails|greenways|paths|walks|parks|linear parks|footpaths|cycleways|boardwalks|esplanades|promenades)\b",
    "bridge": r"\bbridges\b", "lake": r"\b(lakes|reservoirs|ponds|lagoons)\b", "pier": r"\b(piers|wharves|jetties)\b",
    "wetland": r"\b(wetlands|marshes|swamps|bogs|sloughs)\b", "spring": r"\bsprings\b",
    "historic_site": r"\b(historic|historical|history|monuments|memorials|forts|fortifications|landmarks|ruins|museums|"
                     r"buildings|houses|heritage|archaeological|battlefields|cemeteries|missions|mills|castles)\b"}.items()}

def category_is_kind(parents, kind):
    """Do a category's parent categories say it is about this kind of place, and not about a town?"""
    return not any(TOWN_CAT.search(p) for p in parents) and (kind not in KIND_CAT or any(KIND_CAT[kind].search(p) for p in parents))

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
    """"Alamere Falls (8483493648).jpg" and "Alamere Falls (8483487232).jpg" are one series: the title less its numbers."""
    return " ".join(re.findall(r"[a-z]+", re.sub(r"\.\w+$", "", file).lower()))

def pick(scored, n=5):
    """[(score, picture)] -> the best n, at most two of one numbered series."""
    out, seen = [], collections.Counter()
    for s, p in sorted(scored, key=lambda x: (-x[0], x[1]["file"])):
        if seen[series(p["file"])] >= 2: continue
        seen[series(p["file"])] += 1; out.append(p)
        if len(out) == n: break
    return out

# ---------------------------------------------------------------- requests

CALLS = ("depicts search", "depicts read", "category check", "category files", "article read", "near search", "file read")

class Stop(Exception):
    pass

class Api:
    def __init__(self, counts=None, refusals=None, cache=None, offline=False):
        self.counts, self.refusals, self.offline = collections.Counter(counts or {}), list(refusals or []), offline
        self.last, self.cache_path, self.cache = 0.0, cache, {}
        self.limited = sum(1 for x in self.refusals if x.startswith(time.strftime("%Y-%m-%d")) and " 429 " in x + " ")
        if cache and os.path.exists(cache):
            for l in open(cache):
                k, v = json.loads(l); self.cache[k] = v

    def has(self, host, **p):
        """Is the answer to this question already in the cache?"""
        p.update(format="json", maxlag=5)
        return hashlib.sha1(f"{host}?{urllib.parse.urlencode(sorted(p.items()))}".encode()).hexdigest() in self.cache

    def get(self, host, what, **p):
        """One API call, paced. Returns the answer, or None for an error that concerns only this one question."""
        p.update(format="json", maxlag=5)
        q = urllib.parse.urlencode(sorted(p.items()))
        k = hashlib.sha1(f"{host}?{q}".encode()).hexdigest()
        if k in self.cache: self.counts["from cache"] += 1; return self.cache[k]
        if self.offline: self.counts["not in cache"] += 1; return None
        url, data = (f"https://{host}/w/api.php", q.encode()) if len(q) > 3000 else (f"https://{host}/w/api.php?{q}", None)
        lagged = broken = busy = 0
        while True:
            time.sleep(max(0.0, self.last + GAP - time.time()))
            self.last = time.time(); self.counts[what] += 1
            code, wait = None, 60
            try:
                with urllib.request.urlopen(urllib.request.Request(url, data=data, headers={"User-Agent": AGENT}), timeout=60) as r:
                    j = json.loads(r.read())
                code = (j.get("error") or {}).get("code") if isinstance(j, dict) else None
            except urllib.error.HTTPError as ex:
                if ex.code == 403: self.refusals.append(f"{time.strftime('%H:%M:%S')} 403 {host} {what}"); raise Stop(f"403 from {host} on {what}")
                if ex.code != 429:
                    broken += 1
                    if broken >= 4: raise Stop(f"HTTP {ex.code} from {host}, 4 times")
                    time.sleep(30 * broken); continue
                code = "429"; wait = int(ex.headers.get("Retry-After") or 60) if (ex.headers.get("Retry-After") or "60").isdigit() else 60
            except Exception as ex:
                broken += 1
                if broken >= 4: raise Stop(f"no answer from {host}: {str(ex)[:80]}")
                time.sleep(30 * broken); continue
            if code is None:
                self.cache[k] = j
                if self.cache_path:
                    with open(self.cache_path, "a") as f: f.write(json.dumps([k, j], ensure_ascii=False) + "\n")
                return j
            if code in ("429", "ratelimited"):
                self.limited += 1; self.refusals.append(f"{time.strftime('%Y-%m-%d %H:%M:%S')} 429 {host} {what}, retry after {wait} s")
                print(f"  refused: 429 from {host} on {what}", flush=True)
                if self.limited >= 2: raise Stop(f"429 from {host} on {what}, the second today")
                time.sleep(wait + 30); continue
            if code == "maxlag":
                lagged += 1; self.counts["lagged"] += 1
                if lagged >= 12: raise Stop(f"{host} stayed lagged")
                time.sleep(min(30, 5 * lagged)); continue
            if "too-busy" in code:
                busy += 1
                if busy < 2: time.sleep(60); continue
                self.counts["left out, too busy"] += 1; self.refusals.append(f"{time.strftime('%H:%M:%S')} {code} {host} {what}")
                if self.counts["left out, too busy"] >= 5: raise Stop(f"{code} from {host}, 5 questions left out")
                return None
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

def clean(v, n=80):
    return re.sub(r"\s+", " ", html.unescape(re.sub(r"<[^>]+>", " ", v))).strip()[:n]

def meta(pg):
    """What we need to know of a Commons file, from one page of an imageinfo answer; None if it has no file."""
    ii = (pg.get("imageinfo") or [None])[0]
    if not ii or pg.get("imagerepository") == "": return None
    v = lambda k: ((ii.get("extmetadata") or {}).get(k) or {}).get("value", "") or ""
    return {"file": pg["title"][5:], "lic": v("LicenseShortName").strip(), "author": clean(v("Artist")) or "Unknown",
            "w": ii.get("width", 0), "h": ii.get("height", 0), "mime": ii.get("mime"),
            "cats": [c for c in v("Categories").split("|") if c], "assess": v("Assessments").lower(),
            "desc": clean(v("ImageDescription"), 300)}

FILE_PROPS = dict(prop="imageinfo", iiprop="extmetadata|size|mime", iiextmetadatafilter=EM)

class Finder:
    def __init__(self, api, wd, aliases, rows, voyage=False):
        self.api, self.wd, self.info, self.cat_files = api, wd, {}, {}
        self.hosts = [WIKI] + ([VOYAGE] if voyage else [])
        self.aliases = aliases
        self.discs, self.dense = [], []                    # coordinate searches done: (lat, lon, km reached, files)
        self.same = collections.defaultdict(list)          # name -> every point of that name, all states
        for r in rows: self.same[key(r["name"])].append((r["lat"], r["lon"]))
        for j in api.cache.values():                         # what the cache already knows of each file
            self.learn((j.get("query") or {}).get("pages") or {}) if isinstance(j, dict) else None

    def learn(self, pages):
        for pg in pages.values():
            t = pg.get("title", "")
            if not t.startswith("File:"): continue
            m = meta(pg)
            for name in [t[5:]] + [a[5:] for a in pg.get("asked", []) if a.startswith("File:")]:
                self.info[name] = m if m or name not in self.info else self.info[name]

    def names(self, r):
        return all_names(r["name"], r["kind"], self.aliases.get(r["tags"].get("wikidata"), []))

    def names_it(self, r, text, head=False):
        got = [names_place(text, n, r["kind"], head) for n in self.names(r)]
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
                    # one of many things in the picture counts only if marked prominent, or if the title names the place
                    main = len(st["P180"]) == 1 or s.get("rank") == "preferred"
                    for r in by_q.get(q, []): cand[r["id"]].setdefault(hits[int(mid[1:])], "depicts" if main else "depicts?")

    def check_categories(self, ask):
        """{category title: [(place, trusted)]} -> sets place["cat"] where the category is the place's own: tied to
        the place (trusted, or its Wikidata item is the place's Qid) and filed under this kind of place."""
        titles = sorted(ask)
        for i in range(0, len(titles), 50):
            pages = self.api.pages(COMMONS, "category check", titles="|".join(titles[i:i + 50]), prop="pageprops|categories",
                                   ppprop="wikibase_item", cllimit=500, clshow="!hidden")
            for t, pg in pages.items():
                parents = [c["title"][9:] for c in pg.get("categories", [])]
                for a in [t] + pg.get("asked", []):
                    for r, trusted in ask.get(a, []):
                        tied = trusted or (pg.get("pageprops") or {}).get("wikibase_item") == r["tags"].get("wikidata", "-")
                        if "missing" not in pg and tied and category_is_kind(parents, r["kind"]): r.setdefault("cat", t[9:])

    def own_categories(self, places, cand):
        """Files in the place's own category: the map's tag, or Category:<name> tied to the place's Wikidata entry."""
        ask = collections.defaultdict(list)
        for r in places:
            tag = urllib.parse.unquote(r["tags"].get("wikimedia_commons", "")).replace("_", " ").strip()
            if tag.startswith("Category:") and not BAD_TITLE.search(tag): ask[tag].append((r, True))
            elif re.fullmatch(r"Q\d+", r["tags"].get("wikidata", "")):
                for n in self.names(r)[:3]:
                    if not BAD_TITLE.search(n): ask["Category:" + n[:1].upper() + n[1:]].append((r, False))
        self.check_categories(ask)
        for r in places:
            if r.get("cat"):
                for f in self.category_files(r["cat"]): cand[r["id"]].setdefault(f, "category")

    def articles(self, places, soft):
        """Pictures used in the Wikipedia (or Wikivoyage) article about the place. They still have to name it."""
        for host in self.hosts:
            want = collections.defaultdict(list)             # article title -> [(place, trusted)]
            for r in places:
                w = r["tags"].get("wikipedia", "")
                if host == WIKI and w.startswith("en:") and not BAD_TITLE.search(w):
                    want[urllib.parse.unquote(w[3:]).replace("_", " ")].append((r, True))
                for n in self.names(r)[:2]:
                    if not BAD_TITLE.search(n): want[n[:1].upper() + n[1:]].append((r, False))
            titles = sorted(want)
            for i in range(0, len(titles), 50):
                pages = self.api.pages(host, "article read", titles="|".join(titles[i:i + 50]), redirects=1, imlimit=500, pilimit=50,
                                       colimit=500, prop="pageprops|pageimages|description|images|coordinates",
                                       ppprop="wikibase_item|disambiguation", piprop="name")
                for t, pg in pages.items():
                    props = pg.get("pageprops") or {}
                    if "missing" in pg or "invalid" in pg or "disambiguation" in props: continue
                    files = ([pg["pageimage"].replace("_", " ")] if pg.get("pageimage") else []) + [x["title"][5:] for x in pg.get("images", [])]
                    files = [f for f in dict.fromkeys(files) if re.search(r"\.jpe?g$", f, re.I)][:25]
                    co = (pg.get("coordinates") or [None])[0]
                    for a in [t] + pg.get("asked", []):
                        for r, trusted in want.get(a, []):
                            q = r["tags"].get("wikidata")
                            close = bool(co) and km(r["lat"], r["lon"], co["lat"], co["lon"]) <= 3.0
                            tied = trusted or (props.get("wikibase_item") == q if q else close)
                            if tied and not settlement(pg.get("description") or ("" if trusted or q else None)):
                                for f in files: soft[r["id"]].setdefault(f, "article" if host == WIKI else "voyage")

    def around(self, r, rad):
        """Commons pictures with coordinates around the point, out to at least min(rad, 5) km. One search of 10 km
        serves every place inside it: a place d km from its centre is covered out to 10 - d km. The answer holds the
        500 nearest only, so where pictures are dense the search reaches less far and the place gets its own."""
        need = min(rad, 5.0)
        for lat, lon, reach, found in reversed(self.discs):
            if km(lat, lon, r["lat"], r["lon"]) + need <= reach: return found
        def search(m):
            p = dict(action="query", list="geosearch", gsnamespace=6, gslimit=500, gsradius=m, gscoord=f'{r["lat"]:.5f}|{r["lon"]:.5f}')
            j = self.api.get(COMMONS, "near search", **p)
            found = ((j or {}).get("query") or {}).get("geosearch", [])
            reach = 0.0 if j is None else m / 1000 if len(found) < 500 else found[-1].get("dist", 0) / 1000
            self.discs.append((r["lat"], r["lon"], reach, found))
            if m == 10000 and reach < 2: self.dense.append((r["lat"], r["lon"]))
            return found, p, reach
        own = dict(action="query", list="geosearch", gsnamespace=6, gslimit=500, gsradius=int(rad * 1000), gscoord=f'{r["lat"]:.5f}|{r["lon"]:.5f}')
        crowded = any(km(a, b, r["lat"], r["lon"]) < 10 for a, b in self.dense)
        if rad < 10 and not crowded and not self.api.has(COMMONS, **own):
            found, _, reach = search(10000)
            if reach >= need: return found
        return search(int(rad * 1000))[0]

    def near(self, r, cand):
        """Commons pictures taken near the point. Kept only if the title names the place."""
        rad = radius_km(r["kind"], r["name"])
        same = [p for n in self.names(r) for p in self.same.get(key(n), [])]
        for g in self.around(r, rad):
            f = g["title"][5:]
            how = self.names_it(r, f, True) if re.search(r"\.jpe?g$", f, re.I) else None
            if not how or km(r["lat"], r["lon"], g["lat"], g["lon"]) > rad: continue
            if common_name(r["name"]) and not set(tokens(f)) & set(KIND_TITLE.get(r["kind"], "").split()): continue
            if nearest_owner(r, (g["lat"], g["lon"]), same):
                cand[r["id"]].setdefault(f, "title+near" + (FROM if how == "from" else ""))

    def fetch(self, files):
        todo = sorted(f for f in set(files) if f not in self.info)
        for i in range(0, len(todo), 50):
            self.learn(self.api.pages(COMMONS, "file read", titles="|".join("File:" + f for f in todo[i:i + 50]), redirects=1, **FILE_PROPS))
            for f in todo[i:i + 50]: self.info.setdefault(f, None)

    def anchored_categories(self, places, cand):
        """A category that is exactly the place's name, found on a picture already admitted, brings its other files."""
        ask = collections.defaultdict(list)
        for r in places:
            if r.get("cat") or common_name(r["name"]) or not 0 < len(cand[r["id"]]) < 12: continue
            for f in list(cand[r["id"]]):
                m = self.info.get(f)
                if not m or not self.admit(r, f, cand[r["id"]][f]): continue
                cat = next((c for c in m["cats"] if any(is_name(c, n) for n in self.names(r)) and not BAD_TITLE.search(c)), None)
                if cat: ask["Category:" + cat].append((r, True)); break
        self.check_categories(ask)
        for r in places:
            if r.get("cat") and ("Category:" + r["cat"]) in ask:
                for g in self.category_files(r["cat"]): cand[r["id"]].setdefault(g, "category")

    def admit(self, r, f, rule):
        """The gate. Returns (score, picture) or None."""
        m = self.info.get(f)
        if not m or not OK_LICENSE.match(m["lic"]) or m["w"] < 1000: return None
        names = self.names(r)
        title = self.names_it(r, m["file"])
        if rule == "wikidata-image":
            if m["mime"] not in ("image/jpeg", "image/png"): return None
        else:
            if m["w"] > 4 * max(m["h"], 1) or not is_photo(m["file"], m["cats"], m["mime"], names, m["desc"]): return None
            if rule in ("article", "voyage"):
                hows = [self.names_it(r, c) for c in m["cats"]]
                head = self.names_it(r, m["file"], True)
                if head: rule = "article+title" + (FROM if head == "from" else "")
                elif "plain" in hows or "from" in hows: rule = "article+category" + ("" if "plain" in hows else FROM)
                else: return None
            elif rule == "depicts?":
                if not title: return None
                rule = "depicts"
            elif rule == "depicts" and not title and not any(self.names_it(r, c) for c in m["cats"]):
                return None                                  # a lone depicts statement can be wrong: the title or a category must agree
            if rule in ("depicts", "category") and title == "from": rule += FROM
            if not title and set(tokens(m["file"])) & set(KIND_TITLE.get(r["kind"], "").split()):
                return None                                  # titled after another thing of this kind ("Mile Rocks Lighthouse")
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
                if a and rule == "voyage": self.api.counts["pictures only Wikivoyage brought"] += 1
            if got: out[r["id"]] = pick(list(got.values()))
        if len(self.info) > 60000: self.info.clear(); self.cat_files.clear()
        return out

SETTLEMENT = re.compile(r"\b(city|town|village|community|census|unincorporated|neighbou?rhood|township|settlement|borough|hamlet|"
                        r"school|station|company|hotel|resort|church|album|film|ship|band|song|disambiguation)\b", re.I)

def settlement(description):
    """Is this Wikipedia short description about a town, a school, a film ... and not a landform? The words before
    "in" or "of" say what the thing is ("Unincorporated community in California"); no description counts as yes."""
    return description is None or bool(SETTLEMENT.search(re.split(r"\b(?:in|of|on|near|at)\b|,", description)[0]))

BAD_TITLE = re.compile(r"[|#<>\[\]{}]")

# ---------------------------------------------------------------- main

def read_rows(out):
    return [json.loads(l) for f in sorted(glob.glob(os.path.join(out, "raw", "US-*.jsonl"))) for l in open(f)]

def read_wiki(out):
    """The places that came from Wikipedia and were loaded (their ids are in sql_wiki/), in the shape of a map row."""
    ids = set(re.findall(r"^\('(wd:Q\d+)'", "".join(open(f).read() for f in glob.glob(os.path.join(out, "sql_wiki", "*.sql"))), re.M))
    path = os.path.join(out, "wiki_places.jsonl")
    rows = [json.loads(l) for l in open(path)] if os.path.exists(path) else []
    return [{"id": r["id"], "kind": r["kind"], "name": r["name"], "lat": r["lat"], "lon": r["lon"], "region": r.get("region") or "",
             "source": "wiki", "tags": dict({"wikidata": r["qid"]}, **({"wikipedia": "en:" + r["enwiki"]} if r.get("enwiki") else {}))}
            for r in rows if r["id"] in ids]

def old_file(r, wd, ph):
    """The picture the loader already gives this place (build_sql.py's rule), or None. Wikipedia places have none."""
    t = r["tags"]
    if r.get("source") == "wiki": return None
    return next((f for f in (wd.get(t.get("wikidata", ""), {}).get("file"), commons_name(t.get("wikimedia_commons")), commons_name(t.get("image")))
                 if f and ph.get(f)), None)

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
    global GAP
    ap = argparse.ArgumentParser()
    ap.add_argument("out"); ap.add_argument("--near", action="append", default=[]); ap.add_argument("--regions", default="")
    ap.add_argument("--limit", type=int, default=0); ap.add_argument("--wikivoyage", action="store_true"); ap.add_argument("--report", action="store_true")
    ap.add_argument("--cache"); ap.add_argument("--redo", action="store_true"); ap.add_argument("--gap", type=float, default=GAP)
    ap.add_argument("--offline", action="store_true"); ap.add_argument("--wiki", action="store_true")
    ap.add_argument("--missing", action="store_true"); ap.add_argument("--again", action="store_true")
    a = ap.parse_args()
    circles = [(float(x[0]), float(x[1]), float(x[2]), x[3] if len(x) > 3 else f"{x[0]},{x[1]}") for x in (n.split(",") for n in a.near)]
    if a.report: return report(a.out, circles)
    GAP = max(a.gap, 6.5)                                    # never faster than the 10-a-minute tier allows
    rows = read_rows(a.out)
    p2_path, pr_path = os.path.join(a.out, "photos2.json"), os.path.join(a.out, "photos2.progress.json")
    p2, pr = load(p2_path), load(pr_path)
    done = set(pr.get("done", []))
    regions = set(filter(None, a.regions.split(",")))
    wd, ph = load(os.path.join(a.out, "wikidata.json")), load(os.path.join(a.out, "photos.json"))
    good = [r for r in rows if not junk(r)]
    if a.missing: good = [r for r in drop_duplicates(good, wd, ph) if not old_file(r, wd, ph)]
    if a.wiki: wiki = read_wiki(a.out); good += wiki; rows = rows + wiki
    order = lambda rs: sorted(rs, key=lambda r: hashlib.sha1(r["id"].encode()).hexdigest())      # fixed shuffle
    first = [r for lat, lon, d, _ in circles for r in order([r for r in good if km(lat, lon, r["lat"], r["lon"]) <= d])]
    rest = order([r for r in good if (r["region"] in regions or not (regions or circles))])
    todo = list(dict((r["id"], r) for r in first + rest).values())
    todo = [r for r in (todo[:a.limit] if a.limit else todo) if a.redo or r["id"] not in done]
    if a.again: todo = [r for r in order(rows + read_wiki(a.out)) if r["id"] in done]
    api = Api(pr.get("requests"), pr.get("refusals"), a.cache, a.offline)
    finder = Finder(api, wd, load(os.path.join(a.out, "aliases.json")), rows, a.wikivoyage)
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
        n = min(i + CHUNK, len(todo)); calls = sum(v for k, v in api.counts.items() if k in CALLS)
        print(f"  {n}/{len(todo)} places, {len(p2)} with pictures, {calls} calls so far, {(time.time() - start) / n:.1f} s a place", flush=True)
    keep(); print(f"DONE {len(done)} places searched, {len(p2)} with pictures. Calls: {dict(api.counts)}", flush=True)

if __name__ == "__main__":
    main()
