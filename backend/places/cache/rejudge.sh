#!/bin/bash
# Judge every cached place again with the current rules, into trial/ (no network calls).
cd "$(dirname "$0")/.." || exit 1
python3 -c "
import os
for f in ('trial/photos2.json','trial/photos2.progress.json'):
    if os.path.exists(f): os.remove(f)"
run() { python3 find_photos.py trial --offline --redo --cache cache/requests.jsonl --wikivoyage "$@" | tail -1; }
run --near 29.76,-95.37,100,Houston --near 32.78,-96.80,100,Dallas
run --near 37.77,-122.42,100,SF --limit ${1:-250}
[ -n "$2" ] && run --near 40.71,-74.01,100,NY --limit $2
[ -n "$3" ] && run --regions US-CA,US-TX --limit $3
true
