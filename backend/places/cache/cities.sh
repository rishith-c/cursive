#!/bin/bash
# Re-judge what was done, then the 25 cities in the lead's order: places with no picture within 150 km, plus the Wikipedia places.
cd "$(dirname "$0")/.." || exit 1
OUT=/Users/rishith/Developer/duo-app/backend/places/out
run() { python3 find_photos.py "$OUT" --gap 9 --cache cache/requests.jsonl --wikivoyage "$@" || exit 2; }
run --again
python3 -c "
from cities import CITIES
for n, la, lo in CITIES: print(f'{la},{lo},150,{n.replace(\" \", \"_\")}')" | while read c; do
  echo "CITY $c $(date '+%H:%M:%S')"
  run --missing --wiki --near "$c" --limit 100000 </dev/null || exit 2
done
