# Cursive database

This folder is the source of truth for the Cursive database on Supabase. The database is changed only by
adding a migration file here and applying it; nothing is edited by hand in the dashboard.

## What is here

`migrations/` holds every migration, in the order it was applied. Each file is the exact SQL the database
stored for that version (`supabase_migrations.schema_migrations`), named `<version>_<name>.sql`.

| File | What it does |
|---|---|
| `20261221014805_cursive_core.sql` | Profiles, friendships, plans, members, messages, trips, patches, and their row-level security |
| `20261221022754_group_plan.sql` | Group plan tables: time options and votes, cars and seats, the list, live locations, crews |
| `20261221051013_harden_access.sql` | Fixes from the first attack test: no access when signed out, column-level updates, three levels of plan membership, invite-link limits, rate limits |
| `20261221051119_find_profile_case_and_cleanup_job.sql` | Handle search ignores case; a job every 10 minutes deletes stale live locations and old invite-link tries |
| `20261221051723_saves_blocks_reports_pro_storage.sql` | Saved places, block and report, Pro held by the server, the free plan limit, account deletion, private file storage |
| `20261221052609_block_leaves_plans_private_home_area.sql` | A block removes the guest from the other person's plan; home area moves to `profile_private` |
| `20261221053924_places_database.sql` | The places table (no direct access), its scoring, `search_places`, `get_places`, the call limit |
| `20261221060311_search_places_ranking.sql` | Search fixes from real misspellings: edit-distance word match, name match weighs 70%, common words, "mt" as mount |
| `20261221090000_places_quality_and_aliases.sql` | Other names (`alt_names`), a lone bump no longer scores as a summit, kind words ("mt", "falls") as a hint, only the 400 closest name matches scored in detail |
| `20261221193000_places_from_wikipedia.sql` | Places found through Wikipedia join the table |
| `20261222000000_places_without_account.sql` | Places search works without an account |
| `20261224051222_social_open.sql` | The free limit moves to the app; the server only stops floods (30 plans in seven days). Slurs and threats are refused in messages, names and usernames |
| `20261224051553_social_words.sql` | One ordinary word leaves the refused list |
| `20261224190000_profile_and_security.sql` | Whether a username search finds you, a photo only from its owner's folder, where you are signed in and ending one of them, the people you blocked by name, everything the server has about you. **On the server this version is called `20261224180322`**: do not run `supabase db push`, it would stop or try to run it again |

`tests/` holds the attack tests. Each one makes three test accounts, has one of them try to break in, and
reports what happened.

| File | What it attacks |
|---|---|
| `attack_1_core.sql` | Accounts, friends, plans, chat, live location, trips, patches, invite links |
| `attack_2_saves_blocks_pro_storage.sql` | Saved places, Pro, reports, file storage, blocks, account deletion |
| `attack_3_blocks_in_plans_home_area.sql` | Blocks inside plans, the home area |
| `attack_4_places_search.sql` | The places database: no account, no direct table access, caps on radius, rows and calls, other names, kind words, a lone bump's score (29 checks) |
| `attack_5_social.sql` | What the app does for friends and chat, as accounts without an email, and the word filter |
| `attack_6_profile_security.sql` | Photos in another person's folder, ending another person's session, being found while hidden, the copy of one's own data, the list of blocked people |

`not-applied/` holds the changes that are written but **not on the server**: what the security check of 29 December 2026 found,
and the server's part of two-step sign-in. Start with its `READ-ME.md`. A file moves to `migrations/` when it has been applied.

`functions/join/` is the web address in an invitation message. It opens the app with the code and reads no data. It is
public, so it is deployed with `verify_jwt` off.

`functions/leave-apple/` tells Apple when someone who signed in with Apple deletes their account (guideline 5.1.1(v)). It asks
our own server who is calling, so it too is deployed with `verify_jwt` off. Its secrets, `APPLE_TEAM_ID`, `APPLE_KEY_ID` and
`APPLE_KEY`, are set in the dashboard and never stand in this folder.

`functions/wallet-pass/` makes a person's QR code into a card for Apple Wallet. **It is not deployed yet**: it needs a
certificate from Apple, and its own `README.md` has the steps. It asks our own server who is calling, so it is deployed with
`verify_jwt` off. Its secrets are `PASS_CERT`, `PASS_KEY` and `PASS_WWDR`.

## Running the attack tests

Run every attack test after every migration, before anything else is built on the change. Paste the whole
file into the Supabase SQL editor, or have an agent with the Supabase connector run the file text as one
query.

Each test ends by raising an error on purpose, which rolls back everything it did, so no test data stays
in the database. The "error" that starts with `RESULTS (all rolled back)` is the report:

```
RESULTS (all rolled back)
56 of 56 as wanted
00 invite code is URL-safe: true (want true)
01 signed-out caller reads profiles: blocked (want blocked)
...
```

Every line must show the same value before and inside its `(want ...)`. Tests 1 and 2 count this for you
on the second line and list any line that differs under `MISMATCH`. A mismatch means the migration opened
a hole or broke something that should work: fix it with a new migration, never by changing the test to
agree.

Any other error (one that does not start with `RESULTS`) means the test itself could not run, usually
because a table or column it uses was renamed. Update the test in the same change as the migration.

When a migration adds a table, a function or a storage bucket, add lines for it to a test: what a stranger,
a blocked person and a signed-out caller can do with it, and that the owner can still use it.

## Marking an account as a member

The app asks Apple whether someone has paid (StoreKit) and does not read this table. The row in `public.entitlements` is
written only by the server; people cannot write it themselves (attack test 2, line 06). In the SQL editor, with the
account's id:

```sql
insert into public.entitlements (user_id, pro_until)
values ('<account id>', now() + interval '1 year')
on conflict (user_id) do update set pro_until = excluded.pro_until, updated_at = now();
```

To take it away again, delete the row. The server refuses more than 30 plans in seven days, for everyone.

## Rules for every change

The standing rules are in `docs/how-it-works.md`, section 11.3 ("Standing rules for every change"). They
apply to every migration in this folder. Section 11.2 describes the attack test, and section 11.4 lists
what is not covered yet.

Known gap that the tests show on purpose: deleting an account does not delete that person's files in
storage (attack test 2, line 33). The app must delete them through the Storage API before it calls
`delete_account()`.

No keys, passwords or real people's data belong in this folder. The tests use made-up accounts at
`test.example`.

## Loading the places

The table and its search functions are a migration. The rows are data, made by the scripts in `../places/` and not kept
in git:

1. `python3 ../places/pull_places.py ../places/out` (one request a state to OpenStreetMap; can be stopped and restarted)
2. `python3 ../places/enrich_photos.py ../places/out` (photos and their licences from Wikidata and Wikimedia Commons)
3. `python3 ../places/enrich_aliases.py ../places/out` (other English names from Wikidata)
4. `cd ../places && python3 build_sql.py out` (drops junk pins and duplicates; prints the counts)
5. From `backend/`: `supabase db push --include-seed` (the tool must be linked to the project; it asks before it writes)

Loading twice is safe: each state's file first deletes that state's rows. After a full load, score every region once
more so peaks near a state line see the peaks across it (a few states a call; all 50 in one call times out):
`select private.score_places(region) from (select distinct region from public.places where region < 'US-ID') r;`

Then check the load against the build, state by state. The numbers must equal `places/out/manifest.json`:
`select region, count(*), count(photo_file), count(alt_names) from public.places group by region order by region;`

A trap, met on 2026-12-20: the Supabase tool records each seed file by its path. A file whose content changed under
the same path is **not run again**; the tool only stores the new hash, and says nothing. Alaska's photos went missing
that way. `build_sql.py` now puts a content hash in every file name, so a changed file is a new path. If a state ever
looks stale, delete its row from `supabase_migrations.seed_files` and push again.
