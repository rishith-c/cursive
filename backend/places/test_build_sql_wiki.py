#!/usr/bin/env python3
"""Checks that a reload of one source of places never removes the other. Run: python3 test_build_sql_wiki.py

It builds a small OUT folder, runs build_sql.py and build_sql_wiki.py on it, and loads their SQL into SQLite in the
orders a real reload can take. SQLite stands in for Postgres for the delete, insert and update statements only; the
prepare file (column, constraints, score_places) is checked as text, since SQLite cannot run it.
"""
import glob, json, os, re, sqlite3, sys, tempfile, unittest
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import build_sql, build_sql_wiki
from find_places_wiki import LEFT_OUT, bar, mapped_kind, park_signals

AT = {"view_at": None, "ground_at": None, "foot_at": None, "trail_km": None, "on_trail": None, "access_at": None, "access_own": None, "island": None}

def osm(i, kind, name, lat, lon):
    return {"id": f"osm:node/{i}", "kind": kind, "name": name, "lat": lat, "lon": lon, "ele_m": None, "region": "US-TX", "tags": {}}

def wiki(q, name, kind, lat, lon, osm_id, cls, langs=2):
    return {"id": "wd:" + q, "qid": q, "name": name, "kind": kind, "was": None, "wikidata_name": None, "lat": lat, "lon": lon, "city": "houston",
            "dist_km": 1.0, "langs": langs, "area_km2": None, "has_p18": True, "has_commons": True, "mentions": ["wikipedia_en", "wikidata", "osm"],
            "n_mentions": 3, "wikivoyage": None, "enwiki": name, "fee": None, "signals": [], "signal_from": {}, "locality": "Houston", "state": "Texas", "label": name, "at": dict(AT), "bar": None, "country": "US", "region": "US-TX", "wiki_kind": None, "classes": [],
            "osm": {"id": osm_id, "name": name, "class": cls, "access": None, "fee": None, "lat": lat, "lon": lon, "by": "wikidata", "km": 0.0}}

OSM_ROWS = [osm(1, "view", "Bayou Bend Overlook", 29.76, -95.42), osm(2, "beach", "Sylvan Beach", 29.65, -95.01)]
WIKI_ROWS = [wiki("Q1", "Armand Bayou Nature Center", "nature_reserve", 29.59, -95.07, "way/10", "nature_reserve"),   # new, in US-TX
             wiki("Q2", "Sylvan Beach", "beach", 29.65, -95.01, "node/2", "beach", langs=6),                           # the OSM row 2
             wiki("Q3", "Hermann Hill", "hill", 29.72, -95.39, "way/11", "park")]                                      # new; hill -> peak

class Reloads(unittest.TestCase):
    def setUp(self):
        self.dir = tempfile.TemporaryDirectory(); self.out = self.dir.name
        os.makedirs(os.path.join(self.out, "raw"))
        with open(os.path.join(self.out, "raw", "US-TX.jsonl"), "w") as f: f.write("".join(json.dumps(r) + "\n" for r in OSM_ROWS))
        for name in ("wikidata.json", "photos.json", "aliases.json"): json.dump({}, open(os.path.join(self.out, name), "w"))
        with open(os.path.join(self.out, "wiki_held.jsonl"), "w") as f: f.write("")
        self.write_wiki(WIKI_ROWS); self.build()
        self.db = sqlite3.connect(":memory:"); self.db.execute("attach ':memory:' as public")
        self.db.execute("create table public.places (id text primary key, source text not null default 'osm', kind text, name text, lat real, "
                        "lon real, ele_m real, region text, tags text, photo_file text, photo_author text, photo_license text, sitelinks int, "
                        "known boolean default false, quality real default 0, alt_names text, updated_at text)")

    def tearDown(self):
        self.db.close(); self.dir.cleanup()

    def write_wiki(self, rows):
        with open(os.path.join(self.out, "wiki_places.jsonl"), "w") as f: f.write("".join(json.dumps(r) + "\n" for r in rows))

    def build(self):
        argv, stdout = sys.argv, sys.stdout
        try:
            sys.stdout = open(os.devnull, "w")
            sys.argv = ["build_sql.py", self.out]; build_sql.main()
            sys.argv = ["build_sql_wiki.py", self.out, os.path.join(HERE, "..", "supabase", "migrations")]; build_sql_wiki.main()
        finally: sys.argv, sys.stdout = argv, stdout

    def sql(self, folder, skip_prepare=True):
        return "".join(open(p).read() for p in sorted(glob.glob(os.path.join(self.out, folder, "*.sql"))) if not (skip_prepare and "_prepare_" in p))

    def load(self, folder):
        text = self.sql(folder).replace("::jsonb", "").replace("now()", "datetime('now')")
        text = re.sub(r"select private\.score_places\([^)]*\);\n", "", text)
        self.db.executescript(text)

    def ids(self, source):
        return sorted(r[0] for r in self.db.execute("select id from public.places where source = ?", (source,)))

    def test_every_delete_names_its_source(self):
        for folder, source in (("sql", "osm"), ("sql_wiki", "wiki")):
            deletes = re.findall(r"delete from public\.places[^;]*;", self.sql(folder))
            self.assertTrue(deletes, folder)
            for d in deletes: self.assertIn(f"source = '{source}'", d)

    def test_osm_reload_keeps_the_wiki_rows(self):
        self.load("sql"); self.load("sql_wiki")
        before = self.db.execute("select id, kind, region, quality from public.places where source = 'wiki' order by id").fetchall()
        self.assertEqual([r[0] for r in before], ["wd:Q1", "wd:Q3"])            # Q2 is the OSM beach, not a second row
        self.assertEqual({r[2] for r in before}, {"US-TX"})                      # the same region as the OSM rows: the delete must tell them apart
        self.load("sql"); self.load("sql")                                       # the reload, twice
        self.assertEqual(self.db.execute("select id, kind, region, quality from public.places where source = 'wiki' order by id").fetchall(), before)
        self.assertEqual(self.ids("osm"), ["osm:node/1", "osm:node/2"])

    def test_wiki_reload_keeps_the_osm_rows_and_replaces_its_own(self):
        self.load("sql"); self.load("sql_wiki")
        self.write_wiki(WIKI_ROWS[:2]); self.build(); self.load("sql_wiki")      # Hermann Hill is gone from the source
        self.assertEqual(self.ids("wiki"), ["wd:Q1"])
        self.assertEqual(self.ids("osm"), ["osm:node/1", "osm:node/2"])

    def test_a_place_osm_already_has_is_merged_not_added(self):
        self.load("sql"); self.load("sql_wiki")
        self.assertEqual(self.db.execute("select count(*) from public.places where name = 'Sylvan Beach'").fetchone()[0], 1)
        self.assertEqual(self.db.execute("select sitelinks, known, source from public.places where id = 'osm:node/2'").fetchone(), (6, 1, "osm"))
        self.assertEqual(self.db.execute("select kind from public.places where id = 'wd:Q3'").fetchone()[0], "peak")

    def test_a_shared_name_reaches_the_osm_row(self):
        row = dict(WIKI_ROWS[1], label="Sylvan Beach (La Porte)")
        self.write_wiki([WIKI_ROWS[0], row]); self.build(); self.load("sql"); self.load("sql_wiki")
        self.assertEqual(self.db.execute("select name from public.places where id = 'osm:node/2'").fetchone()[0], "Sylvan Beach (La Porte)")

    def test_the_old_delete_would_have_removed_them(self):
        """The check can fail: the delete as it was before, with no source, takes the wiki rows with it."""
        self.load("sql"); self.load("sql_wiki")
        self.db.execute("delete from public.places where region = 'US-TX'")
        self.assertEqual(self.ids("wiki"), [])

    def test_a_place_below_the_bar_is_not_loaded(self):
        row = dict(wiki("Q4", "Jackson Park", "park", 42.29, -83.02, "way/12", "park"), bar="country: not in the United States on Wikidata")
        twin = dict(WIKI_ROWS[1], bar="lighthouse: a lighthouse with no mapped public ground within 150 m of the light")
        self.write_wiki([WIKI_ROWS[0], twin, WIKI_ROWS[2], row]); self.build(); self.load("sql"); self.load("sql_wiki")
        self.assertEqual(self.ids("wiki"), ["wd:Q1", "wd:Q3"])
        m = json.load(open(os.path.join(self.out, "manifest_wiki.json")))
        self.assertEqual(m["below_the_bar_not_inserted"], {"country": 1})
        self.assertEqual(m["below_the_bar_but_an_osm_row"], {"lighthouse": [["osm:node/2", "Sylvan Beach"]]})       # this load cannot take it out

    def test_a_held_place_that_is_an_osm_row_is_listed(self):
        held = dict(wiki("Q7", "Inlet Light", "lighthouse", 29.76, -95.42, "node/1", "lighthouse"), rule="lighthouse",
                    reason="a lighthouse with no mapped public ground within 150 m of the light")
        with open(os.path.join(self.out, "wiki_held.jsonl"), "w") as f: f.write(json.dumps(held) + "\n")
        self.build()
        m = json.load(open(os.path.join(self.out, "manifest_wiki.json")))
        self.assertEqual(m["below_the_bar_but_an_osm_row"], {"lighthouse": [["osm:node/1", "Bayou Bend Overlook"]]})

    def test_quality_runs_from_the_bar_to_the_best(self):
        q = build_sql_wiki.quality
        def row(name, kind, **more):
            at = dict(AT, **{k: more.pop(k) for k in list(more) if k in AT})
            return dict(wiki("Q5", name, kind, 29.7, -95.3, "way/13", kind), at=at, **more)
        at_the_bar = [row("Lake Park", "park", signals=["water (wikidata)"]), row("Big Park", "park", signals=["2 km2 or more", "state or regional park"]),
                      row("Mill Trail", "trail", trail_km=1.5), row("Old Bridge", "bridge"), row("Old Fort", "historic_site", foot_at="Fort Trail")]
        for r in at_the_bar:
            self.assertIsNone(bar(r))
            self.assertEqual(q(dict(r, n_mentions=1)), 0.45, r["name"])                 # let in by the least the bar asks
            self.assertLessEqual(q(dict(r, n_mentions=4)), 0.503, r["name"])            # however often it is mentioned
        self.assertEqual(q(row("High Falls", "waterfall", n_mentions=4)), 0.80)         # the best
        self.assertEqual(q(row("View Park", "park", signals=["view (mapped)", "water (mapped)", "garden (mapped)"], n_mentions=4)), 0.80)
        self.assertEqual(q(row("High Falls", "waterfall", n_mentions=4, fee="yes")), 0.75)
        # more shown on the map, more quality
        self.assertLess(q(row("Lake Park", "park", signals=["water (wikidata)"])), q(row("Lake Park", "park", signals=["water (wikidata)", "height (mapped)"])))
        self.assertLess(q(row("Lake Park", "park", signals=["water (wikidata)", "height (mapped)"])), q(row("Lake Park", "park", signals=["view (mapped)"])))
        self.assertLess(q(row("Mill Trail", "trail", trail_km=1.5)), q(row("Mill Trail", "trail", trail_km=6.0)))
        self.assertLess(q(row("Mill Trail", "trail", trail_km=6.0)), q(row("Mill Trail", "trail", trail_km=6.0, on_trail="Mill Overlook")))
        self.assertLess(q(row("Old Bridge", "bridge")), q(row("Old Bridge", "bridge", view_at="River View")))
        self.assertLess(q(row("Oak Woods", "nature_reserve")), q(row("Oak Woods", "nature_reserve", access_at="Oak Trail")))
        self.assertLess(q(row("Oak Woods", "nature_reserve", access_at="Oak Trail")), q(row("Sandy Beach", "beach")))

    def test_prepare_file(self):
        text = self.sql("sql_wiki", skip_prepare=False).split("delete from public.places")[0]
        self.assertIn("add column if not exists source text not null default 'osm'", text)
        self.assertEqual(text.count("where p.region = r and p.source = 'osm';"), 1)     # score_places leaves the wiki rows alone
        self.assertNotIn("where p.region = r;", text)
        for kind in ("peak", "view", "park", "nature_reserve", "trail", "garden"): self.assertIn(f"'{kind}'", text)

class Bar(unittest.TestCase):
    """One made-up row per rule of the bar: what fails it and what passes it."""
    def row(self, name, kind, cls=None, **more):
        at = dict(AT, **{k: more.pop(k) for k in list(more) if k in AT})
        return dict(wiki("Q9", name, kind, 29.7, -95.3, "way/9", cls or kind), at=at, **more)

    def rule(self, r): return (bar(r) or (None,))[0]

    def test_park(self):
        self.assertEqual(self.rule(self.row("Oak Park", "park")), "park")
        self.assertEqual(self.rule(self.row("Lake Park", "park", signals=["water (name)"])), "park")                 # a word in the name
        self.assertEqual(self.rule(self.row("Big State Park", "park", signals=["state or regional park"])), "park")   # the class alone
        self.assertIsNone(bar(self.row("Oak Park", "park", signals=["view (mapped)"])))
        self.assertIsNone(bar(self.row("Wide Park", "park", signals=["2 km2 or more"])))
        self.assertEqual(self.rule(self.row("Market Square", "park", signals=["view (mapped)"])), "park")             # a square: never
        self.assertEqual(self.rule(self.row("Pine Lake Access", "park", signals=["water (wikidata)"])), "park")       # a boat ramp: never

    def test_a_large_state_park_has_its_size_as_a_reason(self):
        r = dict(self.row("Big State Park", "park"), area_km2=60.0, was=None)
        self.assertEqual(sorted(park_signals(r, "way/9", True, {"grid": {}}, [])), ["2 km2 or more", "state or regional park"])
        self.assertIsNone(bar(dict(r, signals=sorted(park_signals(r, "way/9", True, {"grid": {}}, [])))))
        self.assertEqual(self.rule(dict(r, signals=sorted(park_signals(dict(r, area_km2=1.0), "way/9", True, {"grid": {}}, [])))), "park")

    def test_the_lake_a_park_is_named_after_is_no_reason(self):
        m, lakes = {"grid": {}}, [(29.7, -95.3, "Mill Lake"), (29.7005, -95.3, "Otter Creek")]
        park = dict(self.row("Mill Lake Park", "park"), was="lake", wikidata_name="Mill Lake")          # the lake's own item, become the park
        alone = park_signals(park, "way/9", False, m, lakes[:1])
        self.assertEqual(alone, {"water (name)": "its name"})                                           # a word in the name: not enough
        self.assertEqual(self.rule(dict(park, signals=sorted(alone))), "park")
        self.assertEqual(park_signals(park, "way/9", False, m, lakes), {"water (wikidata)": "Otter Creek"})   # another water beside it
        beside = dict(self.row("Shore Park", "park"), was=None)                                         # a park of its own, a lake beside it
        self.assertEqual(park_signals(beside, "way/9", False, m, lakes[:1]), {"water (wikidata)": "Mill Lake"})

    def test_a_road_bridge_needs_a_viewpoint(self):
        road = self.row("Bay Bridge", "bridge", classes=["Q12280", "Q537127"])
        self.assertEqual(self.rule(road), "bridge")
        self.assertIsNone(bar(dict(road, at=dict(AT, view_at="Bay View"))))
        self.assertIsNone(bar(self.row("Mill Bridge", "bridge", classes=["Q1825472", "Q537127"])))       # a covered road bridge
        self.assertIsNone(bar(self.row("Park Bridge", "bridge", classes=["Q1068842", "Q537127"])))       # also a footbridge
        self.assertIsNone(bar(self.row("Old Bridge", "bridge", classes=["Q12280"])))                     # no road class given

    def test_the_mapped_class_wins_over_a_waterfall_beach_or_summit(self):
        self.assertEqual(mapped_kind("waterfall", "nature_reserve"), "nature_reserve")                  # Waterfall Glen Forest Preserve
        self.assertEqual(mapped_kind("beach", "trail"), "trail")
        self.assertEqual(mapped_kind("hill", "park"), "park")
        self.assertEqual(mapped_kind("park", "beach"), "beach")                                          # the map row is the place itself
        self.assertEqual(mapped_kind("nature_reserve", "hill", after=True), "nature_reserve")           # only a summit named after it
        self.assertEqual(mapped_kind("park", "garden"), "park")                                          # no waterfall, beach or summit in it
        self.assertEqual(mapped_kind("waterfall", "waterfall"), "waterfall")
        glen = dict(wiki("Q8", "Waterfall Glen Forest Preserve", mapped_kind("waterfall", "nature_reserve"), 29.7, -95.3, "way/15", "nature_reserve"), wiki_kind="waterfall")
        fall = wiki("Q9", "High Falls", "waterfall", 29.7, -95.3, "node/16", "waterfall")
        self.assertEqual(build_sql_wiki.quality(glen), build_sql_wiki.quality(dict(glen, wiki_kind=None)))   # scored as a reserve
        self.assertLess(build_sql_wiki.quality(glen), build_sql_wiki.quality(fall))
        falls = self.row("Cataract Falls", "park")                       # a waterfall on Wikipedia, mapped as a park: that is its reason
        self.assertIsNone(bar(dict(falls, wiki_kind="waterfall"))); self.assertEqual(bar(falls)[0], "park")

    def test_a_listed_place_is_left_out(self):
        i = next(iter(LEFT_OUT))
        self.assertEqual(bar(dict(self.row("Any Park", "park", signals=["view (mapped)"]), id=i)), ("listed", LEFT_OUT[i]))

    def test_trail(self):
        self.assertEqual(self.rule(self.row("Mill Trail", "trail", trail_km=0.0)), "trail")
        self.assertIsNone(bar(self.row("Mill Trail", "trail", trail_km=1.5)))
        self.assertIsNone(bar(self.row("Mill Trail", "trail", trail_km=0.0, on_trail="Mill Overlook")))
        self.assertEqual(self.rule(self.row("Fountain Alley", "trail", trail_km=2.0)), "trail")                       # an alley: never

    def test_bridge_and_historic_site(self):
        self.assertIsNone(bar(self.row("Old Bridge", "bridge")))                                                       # a picture; the map row is the foot access
        self.assertEqual(self.rule(self.row("Old Bridge", "bridge", has_p18=False)), "bridge")
        self.assertEqual(self.rule(self.row("Old Bridge", "bridge", was="river")), "bridge")                           # the picture is of something else
        self.assertIsNone(bar(self.row("Old Bridge", "bridge", has_p18=False, view_at="River View")))
        self.assertEqual(self.rule(self.row("Old Fort", "historic_site")), "historic_site")                           # a picture, but no ground to walk on
        self.assertIsNone(bar(self.row("Old Fort", "historic_site", foot_at="Fort Trail")))

    def test_refuge_needs_mapped_access(self):
        self.assertEqual(self.rule(self.row("Cedar Point National Wildlife Refuge", "nature_reserve")), "reserve")
        self.assertIsNone(bar(self.row("Cedar Point National Wildlife Refuge", "nature_reserve", access_at="Marsh Trail")))
        self.assertEqual(self.rule(self.row("Bodega Marine Reserve", "nature_reserve", access_at="Beach Trail next door")), "reserve")
        self.assertIsNone(bar(self.row("Bodega Marine Reserve", "nature_reserve", access_at="x", access_own="Bodega Marine Reserve Trail")))
        self.assertEqual(self.rule(self.row("Bayou Wildlife Management Area", "park", signals=["2 km2 or more"])), "reserve")   # mapped as a park
        self.assertIsNone(bar(self.row("Hocking State Forest", "nature_reserve")))                                    # not a refuge: passes

    def test_lighthouse_needs_public_ground(self):
        self.assertEqual(self.rule(self.row("Inlet Light", "lighthouse")), "lighthouse")
        self.assertIsNone(bar(self.row("Inlet Light", "lighthouse", ground_at="Lighthouse Park")))

    def test_a_held_island_takes_its_children(self):
        self.assertEqual(self.rule(self.row("Island Light", "lighthouse", ground_at="Parade Ground", island="Alcatraz Island")), "island")

    def test_country(self):
        self.assertEqual(self.rule(self.row("Bay View", "view", country="CA", region=None)), "country")
        self.assertEqual(self.rule(self.row("Bay View", "view", country=None, region=None)), "country")
        self.assertEqual(self.rule(self.row("Bay View", "view", country="US", region=None)), "country")               # no state
        self.assertIsNone(bar(self.row("Bay View", "view")))

if __name__ == "__main__":
    unittest.main()
