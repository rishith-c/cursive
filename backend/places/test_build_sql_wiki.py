#!/usr/bin/env python3
"""Checks that a reload of one source of places never removes the other. Run: python3 test_build_sql_wiki.py

It builds a small OUT folder, runs build_sql.py and build_sql_wiki.py on it, and loads their SQL into SQLite in the
orders a real reload can take. SQLite stands in for Postgres for the delete, insert and update statements only; the
prepare file (column, constraints, score_places) is checked as text, since SQLite cannot run it.
"""
import glob, json, os, re, sqlite3, sys, tempfile, unittest
HERE = os.path.dirname(os.path.abspath(__file__)); sys.path.insert(0, HERE)
import build_sql, build_sql_wiki

def osm(i, kind, name, lat, lon):
    return {"id": f"osm:node/{i}", "kind": kind, "name": name, "lat": lat, "lon": lon, "ele_m": None, "region": "US-TX", "tags": {}}

def wiki(q, name, kind, lat, lon, osm_id, cls, langs=2):
    return {"id": "wd:" + q, "qid": q, "name": name, "kind": kind, "was": None, "wikidata_name": None, "lat": lat, "lon": lon, "city": "houston",
            "dist_km": 1.0, "langs": langs, "area_km2": None, "has_p18": True, "has_commons": True, "mentions": ["wikipedia_en", "wikidata", "osm"],
            "n_mentions": 3, "wikivoyage": None, "enwiki": name, "fee": None, "signals": [], "signal_from": {}, "locality": "Houston", "state": "Texas", "label": name,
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

    def test_a_place_abroad_is_left_out(self):
        row = wiki("Q4", "Jackson Park", "park", 42.29, -83.02, "way/12", "park"); row["state"] = "Ontario"
        self.write_wiki(WIKI_ROWS + [row]); self.build(); self.load("sql"); self.load("sql_wiki")
        self.assertEqual(self.ids("wiki"), ["wd:Q1", "wd:Q3"])

    def test_prepare_file(self):
        text = self.sql("sql_wiki", skip_prepare=False).split("delete from public.places")[0]
        self.assertIn("add column if not exists source text not null default 'osm'", text)
        self.assertEqual(text.count("where p.region = r and p.source = 'osm';"), 1)     # score_places leaves the wiki rows alone
        self.assertNotIn("where p.region = r;", text)
        for kind in ("peak", "view", "park", "nature_reserve", "trail", "garden"): self.assertIn(f"'{kind}'", text)

if __name__ == "__main__":
    unittest.main()
