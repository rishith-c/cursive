#!/bin/bash
# The pilot, in the order the lead set. One process at a time. $1 = seconds between calls.
cd "$(dirname "$0")/.." || exit 1
OUT=/Users/rishith/Developer/duo-app/backend/places/out
run() { python3 find_photos.py "$OUT" --gap "$1" --cache cache/requests.jsonl --wikivoyage "${@:2}" || exit 2; }
run "$1" --near 29.76,-95.37,100,Houston --near 32.78,-96.80,100,Dallas
run "$1" --near 37.77,-122.42,100,SF --limit 250
run "$1" --near 40.71,-74.01,100,NY --limit 250
run "$1" --regions US-CA,US-TX --limit 200
