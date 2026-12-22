"""Found pictures -> SQL for the loader: python3 photos_sql.py OUT [ID_TO_LEAVE_OUT ...]   (writes OUT/sql_photos/NNN_photos_<hash>.sql)

For every place the loader gives no picture (build_sql.py's rule; the Wikipedia places have none) and for which
find_photos.py found one, set photo_file, photo_author and photo_license to the best picture. A row that already has
a picture in the database is left alone (photo_file is null in the where). Nothing is loaded here.
Note: build_sql.py's own files set photo_file again from photos.json; load these files after them.
"""
import glob, hashlib, os, sys
from enrich_photos import load
from build_sql import drop_duplicates, junk, lit
from find_photos import old_file, read_rows, read_wiki

def main():
    out = sys.argv[1]
    wd, ph, p2 = load(os.path.join(out, "wikidata.json")), load(os.path.join(out, "photos.json")), load(os.path.join(out, "photos2.json"))
    rows = drop_duplicates([r for r in read_rows(out) if not junk(r)], wd, ph) + read_wiki(out)
    vals = ["(" + ", ".join(lit(x) for x in (r["id"], p["file"], p["author"], p["license"])) + ")"
            for r in rows if not old_file(r, wd, ph) and r["id"] not in sys.argv[2:] for p in (p2.get(r["id"]) or [])[:1]]
    os.makedirs(os.path.join(out, "sql_photos"), exist_ok=True)
    for old in glob.glob(os.path.join(out, "sql_photos", "*.sql")): os.replace(old, old + ".old")
    for n, i in enumerate(range(0, len(vals), 500), 1):
        body = ("update public.places as p set photo_file = v.f, photo_author = v.a, photo_license = v.l, updated_at = now()\n"
                "from (values\n" + ",\n".join(vals[i:i + 500]) + "\n) as v(id, f, a, l)\nwhere p.id = v.id and p.photo_file is null;\n")
        name = f"{n:03d}_photos_{hashlib.sha256(body.encode()).hexdigest()[:8]}.sql"
        open(os.path.join(out, "sql_photos", name), "w").write(body); print(name, body.count("\n") - 4, "rows")
    print(len(vals), "places get a picture")

if __name__ == "__main__":
    main()
