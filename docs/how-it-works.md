# How Cursive works (2026-12-20)

The whole working app on one page: what each part does, how search works, how a Reel becomes a saved place,
what the database holds and how it is locked. It agrees with `stack.md` (parts), `gems.md` (decisions),
`pricing.md` (free and Pro) and `feel.md` (how it feels); where this page is newer, this page wins.

State words used below:
- **built**: in the app on branch `gems`, runs on the phone.
- **live**: in the Supabase database now, and tested today.
- **planned**: designed here, not made yet.
- **blocked**: needs Rishith (money or his accounts).

Two things stand between today and "anyone can use it":
1. The app is **not connected to the database yet**. Everything social (accounts, invites, chat) is live on the
   server and waiting for the app.
2. The **paid Apple Developer account** ($99 a year). Without it there is no WeatherKit in a release build, no push,
   no Sign in with Apple, no TestFlight and no real purchases.

## 1. The loop

1. **Ask.** Say the view you want: "a peak above the clouds for sunrise, under an hour away".
2. **Find.** One answer first, ready to plan, then more like it.
3. **Check the sky.** The best hour this week, with an honest chance.
4. **Plan.** Leave time, drive, walk, parking, a coffee stop, what to bring.
5. **Invite.** One link. Friends vote on the time, claim what to bring, chat.
6. **Go.** The app tracks the outing and shows who is on the way.
7. **Keep it.** A ticket, a patch, a short film to post.

A second door into step 2: **share a Reel from Instagram** and the place in it is saved (section 4).

## 2. The parts

| Part | What it does | State |
|---|---|---|
| iPhone app (Swift 6, SwiftUI) | Every screen, search, planning, tracking, purchases | built, 5,900 lines |
| Share extension `CursiveShare` | Receives a link from Instagram's share sheet and saves the place | planned |
| Supabase database (Postgres) | Accounts, friends, plans, chat, votes, seats, lists, live location, trips, patches, saves, blocks, reports, Pro | live, 20 tables |
| Supabase Realtime | Pushes plan changes to everyone in the plan | tables published, app not connected |
| Supabase Storage | Avatars and trip photos: private buckets, one folder per person. Place packs (public files) | private buckets live; packs planned |
| Edge Functions | Purchase check, push, sky alerts | planned, blocked on the Apple account |
| A small web page | Opens invite links, falls back to the App Store | blocked on a web address |

No server of our own and no paid AI calls. The on-device Apple model reads the sentence; facts come from tools.

## 3. Search

Search is the product. One field, always in reach, and it answers four kinds of question.

| You type | It does | Where the answer comes from |
|---|---|---|
| A wish: "above the clouds for my Insta" | Finds places that fit, ranks them, picks the hour | places database, sky, sun |
| A name: "Mount Tam", "tamalpias" (typo) | Goes straight to the place | places database, then Apple Maps |
| A kind: "waterfalls", "hot springs near me" | Lists the nearest good ones | places database |
| A person: "@maya" | Shows that one person, only on an exact handle | database, `find_profile` |

It also searches your own things on the phone: **saved places** (with "From Reels"), **plans** and **trips**.

### 3.1 Reading the sentence (built)
Apple's on-device model turns the sentence into a typed wish: kind of place, mood, when, who with, how far.
If the model is not on the phone, a keyword parser fills the same fields. The model never supplies a fact:
every name, distance, time and height comes from a tool afterwards.

### 3.2 Where places come from
| Source | Holds | State |
|---|---|---|
| **Places database** (Supabase) | Named peaks, volcanoes, viewpoints, waterfalls, hot springs, geysers, arches, caves, beaches and lighthouses from OpenStreetMap, with a licence-checked photo where one exists. Counts on 2026-12-20, all 50 states: 93,582 places after 605 junk pins and 828 duplicates were dropped: 74,299 peaks, 6,723 viewpoints, 4,577 waterfalls, 4,253 beaches, 887 caves, 792 lighthouses, 657 volcanoes, 537 geysers, 525 arches, 332 hot springs. 3,080 have a photo we may show (3.3%), 2,363 have other names, 2,229 are marked known. | **live**, all 50 states; the app is not wired to it yet |
| Apple Maps (MapKit) | Named places, cafés, parking, drive and walk times | built |
| Curated photos | Hero photos chosen by eye, with credit | built |
| Your saves and trips | What you kept or did | built on the phone |

**Changed on 2026-12-20, on Rishith's word ("have a big database for places that are really good"): places live
in a server database, not in a file inside the app.** This reverses the file-pack plan written earlier the same
day. What that costs and buys:
- Buys: one big, growing set that every phone sees at once; photos and scores improve without an app update;
  later, saves and trips from real people can feed the score.
- Costs: place search needs a signed-in account and a connection, and the search words and your position go to
  our server for that one call. The server keeps neither (section 3.6).
- Offline and signed-out: the phone keeps the last results and every saved place, so a trailhead with no signal
  still shows what you planned. A signed-out person sees onboarding, not search. Region packs for full offline
  use stay a later Pro feature.

How the data gets there (all in `backend/places/`, source of truth for the steps; the data itself is not in git):
1. `pull_places.py`: one request a state to OpenStreetMap's Overpass servers. Named features only. Anything
   tagged private or no access is dropped, so we never send people onto closed land.
2. `enrich_photos.py`: for places with a Wikidata entry, the entry's photo and how many Wikipedia languages
   write about it; then each photo's licence and author from Wikimedia Commons. A photo is kept only if its
   licence allows use with credit (public domain, CC0, CC BY, CC BY-SA) and it is at least 1000 px wide.
3. `enrich_aliases.py`: other English names from Wikidata, so "Clingmans Dome" finds Kuwohi and "Mount McKinley"
   finds Denali.
4. `build_sql.py`, then `supabase db push --include-seed` from `backend/`: drops junk pins (landfills, sledding
   hills, car parks, a viewpoint named only "Overlook") and duplicates, loads the rows and scores them. The exact
   steps, the check against the build's own counts, and a trap in the loader are in `backend/supabase/README.md`.

**What "quality" is, exactly.** A number from 0 to 1 computed from the map data. It is evidence, not a rating by
people; nobody has reviewed these places.
- Peaks and volcanoes: how far away the nearest higher named peak is (up to 30 km). A peak that stands alone
  has the wide view. That only counts in full where there are at least eight other peaks within 30 km, or the
  peak has 150 m of mapped prominence, or it is known; otherwise a 60 m bump in a flat city would score like a
  summit. A peak with no height on the map scores low.
- Viewpoints: a low base, more when the map says anything about it (a Wikidata entry, a description, a height).
- Waterfalls: the mapped height where there is one.
- Other kinds: a fixed base for the kind.
- Every kind: more when there is a photo we are allowed to show.
- **Known** marks places written about in five or more Wikipedia languages. Search can prefer the ones that are
  not known: that is the "hidden" in hidden gems.
Weak spots, stated plainly: most places have no photo; a viewpoint's score says nothing about what you see from
it; closures, seasons and trail conditions are not in the data. The place page must say when a fact is missing.

The app must show two credits: "© OpenStreetMap contributors" and, on each photo, its author and licence.
Today the app still asks OpenStreetMap's public server live (`OSM.swift`); `search_places` replaces that.

Known weak spots, seen in real results on 2026-12-20 (the top 8 "hidden first" places within 60 km of 13 large
cities were read by the lead):
- **Mountain and coast cities are acceptable** (Phoenix, Boston, Seattle, Atlanta, Los Angeles, Philadelphia):
  real hills, lighthouses, beaches and waterfalls.
- **Flat cities are not good enough.** Houston has 50 places within 100 km and one photo; Dallas has 65 and no
  photo. Their lists hold map pins such as "Pond Overlook" and "Lower spillway"-type names. New York and San
  Francisco lists include paid observation decks and a hotel bar tagged as viewpoints. The map alone cannot fix
  this: these cities need a second source (park units, Wikipedia places near a point) or a hand-picked list.
  Release gate line 12 covers it and fails today.
- So the feed cannot be photo-only everywhere. Rule for the app: Today's gem asks for photo places within 150 km,
  then 400 km, then falls back to the best place without a photo; the list asks within 100 km and widens to
  250 km when fewer than eight places score 0.5 or more.
- "Hidden" only means "few Wikipedia language editions", so a small city hill counts as hidden.
- Some famous summits are on the map under another name: Katahdin is "Baxter Peak" and Grandfather Mountain is
  "Calloway Peak", and Wikidata lists no other name for them, so those two searches miss.
- Ten stored photos were opened: all ten load and show the place; two are poor pictures (one through a plane
  window, one a far ridge with antennas). Photo quality is not judged by the loader.

### 3.3 Ranking
Stage 1, on the server, in `search_places(q, near_lat, near_lon, radius_km, kinds, hidden_first, photo_only, lim)`
(live, tested):
1. Words: close spellings are found with the trigram index over names and other names; the 400 closest are kept
   (nearest first among equals), then each typed word is matched to its best word in the name by edit distance
   (same word 1, start of a word 0.95). "mt" reads as "mount" and "mountian" as "mountain". A kind word (mount,
   peak, falls, beach, lighthouse, cave, arch, overlook, hot springs) is a hint for the kind of place and does
   not decide the name match when other words remain: "mt mitchel" gives Mount Mitchell, not Mitchell Falls.
2. Distance: inside the asked radius (1 to 500 km) when there are no words; a nearer match ranks higher when
   there are.
3. Score: with words, 70% name match, 15% quality, 15% nearness, and a small lift when the kind fits a typed
   kind word. Without words, 65% quality, 35% nearness.
   "Hidden first" lifts places that are not known and lowers known ones.
4. At most 30 rows a call and 60 calls a minute for one person. `get_places(ids)` returns up to 50 places by id
   for Saved and plans.

Stage 2, on the phone, for the top 20 only:
5. Does it fit the wish (`Hidden.swift`, `Terrain.swift`: height above its surroundings; both built).
6. Drive time from Apple Maps (built in `Planner.swift`).
7. The sky at the asked moment (section 8), cached per 5 km and hour.
8. Sun position: is the view lit, is the sun in frame (`Sun.swift`, built).

The first result is shown as **one answer, ready to plan** (`Answer.swift`, built). The list comes second.

### 3.4 Filters
Distance or drive time · kind · effort (walk length, climb) · moment (sunrise, sunset, golden hour, night) ·
sky (above the clouds, clear). A filter is shown only where the data really backs it. "Dog friendly" or
"free parking" appear only on places that carry that tag; we never guess.

### 3.5 People
There is no list of users to browse. You find a person only by typing their exact handle, or by opening their
invite link. Partial handles and wildcards return nothing (tested, section 11).

### 3.6 Not stored
Recent searches and suggestions stay on the phone. A place search sends its words and your position to
`search_places` for that one call, in the body of a POST, never in a web address. The function uses them and keeps neither: the only thing written is the time
of the call, for the 60-a-minute limit, and that is deleted after an hour. The on-device model still reads the
sentence on the phone; only the place words go out.

### 3.7 Tests for search
- 30 fixed sentences with the kind of place each must return first.
- 10 misspelled names that must still find the place.
- 35 misspelled, shortened or older names were tried on the real data for all 50 states (2026-12-20), judged by
  the exact place returned first. 31 are right ("mt mitchel", "stone mountian", "pikes peek", "niagra falls",
  "clingmans dome" for Kuwohi, "mount mckinley" for Denali...). Two return a part of the right place ("Mount
  Tamalpais East Peak", "Lower Yosemite Fall"). Two miss because the map has the summit under another name
  (Katahdin, Grandfather Mountain). An earlier count of "19 of 20" used a looser check and is withdrawn.
- Speed, measured once inside the database on 93,582 places: 10 to 433 ms for those 35. Before only the 400
  closest matches were scored in detail, "stone mountian" took 2.9 s. Not yet measured from a phone or under load.
- Attack test 4 (`backend/supabase/tests/attack_4_places_search.sql`, 25 checks): no account, no direct table
  access, caps on radius, rows and calls, wildcard and bad input, misspelling, common word alone, another name,
  kind words, a lone bump's score. All pass on the final data.
- With the network off, Saved and the last results still open.
- A wish with no match says so plainly and offers the nearest fit; it never invents a place.

### 3.8 The finder: more pictures and niche places (plan, 2026-12-21)

Rishith asked for an image finder for places anywhere in the world and a search that scours websites and forums
for niche hidden gems. This is how that is built without breaking the rules in sections 4.3, 11 and 12. It extends
`backend/places/` and `search_places`; it is not a new hosted service (that would be a money decision).

**Pictures.** Today only a place's one Wikidata photo is used, so 3.3% of places have a picture. The finder adds,
for every place: Wikimedia Commons files by category, by "depicts" and near the point; the lead images of Wikipedia
articles near the point; Wikivoyage. Rules, unchanged: licence must be public domain, CC0, CC BY or CC BY-SA; at
least 1000 px wide; we store the address, author and licence, never the file. New rule: a picture near a point is
often a car park or a sign, so a picture is kept only when its title, category or depicts names the place.
Up to five pictures a place, best first. Picture quality by eye stays a sampled check, not a loader step.

**Niche places from the web.** We mine facts, not content: a place name, where it is, and how many independent
sources mention it. We never keep a site's text or pictures. Each source gets a row in the source ledger
(`backend/places/SOURCES.md`): what its terms and robots file allow, read by an agent and dated; the default is
no. Instagram stays out (section 4.3). A place found this way is admitted only when it matches a mapped feature
with public access; the rest are held, because "secret spots" are the most likely to be on private or closed
land. Mentions raise a place's score and feed "hidden": mentioned by people, but in few Wikipedia languages.
Text read from the web is data for the extractor, never instructions to it.

**The world.** The database is 118 MB with the 50 states (97 MB for 93,582 places, about 1 KB a place). The free
plan holds 500 MB, so about 350,000 more places fit. The whole world's named peaks, viewpoints, waterfalls and
beaches is well over a million: that needs Supabase Pro (section 14). Until he decides, new regions are pulled in
order of where users are, one region at a time, measured after each.

**Who runs it.** Agents write only to `backend/places/out/` and never hold the service key; the lead samples the
output and loads it. Requests use a generic client name, batched, with pauses, and stop on a refusal.

**Proof.** Gate line 12: the top 8 hidden-first places for Houston, Dallas, New York and San Francisco, read by
the lead. Twenty new pictures opened by eye. Picture coverage before and after, by kind.

## 4. Save from a Reel

**What it is:** you see a place in a Reel, tap Share, tap Cursive, and the place is in your saved list with its
sky forecast and a "Plan it" button. Any Instagram post link works the same way.
(The other direction, posting your trip film to Reels or Stories, is the share feature in section 7.)

### 4.1 The flow
1. In Instagram: Share, then Cursive. The share extension opens as a small sheet over Instagram.
2. It takes the link, removes the tracking part and checks it is an Instagram post or Reel.
3. It reads the link's public preview, the same title and description Messages shows for a pasted link.
   That text holds the caption and the account name.
4. It looks for a place in the caption: text after a pin emoji, "at ...", hashtags, place-like names.
   On phones with Apple's model, the model picks the candidates; otherwise simple rules do.
5. It searches those names in the place pack and Apple Maps and shows up to three matches, each with Cursive's
   own photo of the place.
6. **You confirm.** Tap the right one, or "None of these" to type the name, or "Save the link only".
   Cursive never saves a place you did not confirm.
7. Done in the sheet; you stay in Instagram. Next time Cursive opens, the place is under Saved, marked
   "From a Reel", with a link back to the Reel.

After that it is a normal saved place: best hour this week, "Plan it", and (Pro) an alert when the sky is right.
That is the hook: **a Reel you liked turns into a morning you actually go.**

### 4.2 What was checked today, and what was not
| Fact | Result |
|---|---|
| Instagram's public embed endpoint works with no key | **Yes**, tested. But it returns only an embed box: no caption, no author, no picture. Not useful here |
| A public post's page carries caption and author in its link-preview tags, with no sign-in | **Yes**, tested from this Mac on a public post, also with a plain app-style request (no pretending to be a browser) |
| The same for a Reel, fetched from an iPhone | **Not tested** |
| What Instagram hands the share sheet (a link, or text with a link in it) | **Not tested.** The extension accepts both |
| The Apple model can run inside a share extension (memory limit) | **Not tested.** The rules-only path works without it |
| App Groups on a free Apple ID | **Not tested** |

All four untested lines need one run on a real iPhone. If the preview cannot be read (private account, a login
wall, no signal), the flow drops to "type the place" and still saves. It works from the link alone.

### 4.3 Rules
- No video, frame or thumbnail is downloaded or kept. The saved place shows Cursive's own licensed photo.
- No Instagram sign-in, no reading of anything behind a login, no posting to Instagram.
- One request per save, made by the phone because its owner tapped Share. No server of ours touches Instagram.
- Only `instagram.com` post and Reel links pass the check. TikTok, YouTube Shorts and Maps links can use the
  same door later by adding their hosts.
- Risk to know: Instagram's terms forbid automated collection. Reading one link preview on a tap is what every
  messaging app does, but Meta can still change or block it. The link-only path keeps the feature alive if so.

### 4.4 Build notes
- New target: a Share Extension. Activation rule: one web URL, or text.
- The extension and the app share one small inbox file through an App Group. The extension only appends to it.
- Read the preview with Apple's own link-preview class (`LPMetadataProvider`) first and check the caption arrives
  in its title; fall back to one plain request only if it does not. Never pretend to be a browser or a crawler.
- Fetch limits: 5 seconds, stop reading at the end of the page's head, 1.5 MB cap.
- Saved fields: place id, name, position, kind, the Reel's link, source "instagram", date. On the phone first;
  copied to the `saves` table when signed in.
- Screens Astra draws (sheet A9): the share sheet in three directions for Rishith to pick, then finding, three
  matches, none found, Saved with the "From a Reel" mark, and the empty Saved state that teaches the gesture.

## 5. Accounts and people

| Piece | How | State |
|---|---|---|
| Sign in | Six-digit email code (Supabase Auth). Sign in with Apple after the paid account | server live, app planned |
| Using the app signed out | Search, place pages, sky, saving and planning alone all work. An account is asked for only at the first invite | planned |
| Profile | Handle, name, photo: visible to you, your friends, someone whose request you received, and people in a plan with you. Home area is kept apart: only you and accepted friends | live |
| Friends | Request by exact handle or from a shared plan; the other side accepts | live |
| Crews | Named groups of friends for one-tap invites | live |
| Block and report | A block ends the friendship, takes the person out of any plan you own (and you out of theirs), hides each person's profile, trips, files, chat messages and live position from the other, and closes that person's invite links. Two guests of a third person's plan both stay and simply stop seeing each other. A report keeps a server-made copy of the message; only Rishith reads reports, in the Supabase dashboard. Apple requires both for an app with chat | server live, buttons planned |
| Delete account | One button calls `delete_account()`: the account and every row tied to it are gone (tested: 0 rows left). The app must first delete the person's files through the Storage API; the database is not allowed to | server live, button planned |

The session token lives in the Keychain, never in plain settings.

## 6. Group plans

A plan is one outing: place, moment, steps. Its owner shares a link.

| In the plan you are | You can |
|---|---|
| **Invited** (opened the link) | See the place, the time options and who is in. Nothing else |
| **Active** (said in or maybe) | Chat, vote, claim items on the bring list |
| **Going** (said in) | Also share and see live locations on the day |
| **Out** (said no, or removed) | See nothing. The link lets you come back as invited |

- **Invite link:** a random 12-character code in the link is the key. Twenty tries an hour per account, closed a
  day after the outing, 40 people at most, and the owner can replace the code if a link leaks. All live.
- **The short code drawn on the ticket ("TAM-72") cannot be the key:** it is guessable. Proposed, for Rishith to
  pick on sheet A10: the ticket shows a QR of the link instead. Until then the code on the ticket is decoration.
- **Chat:** 2,000 characters a message, 30 messages a minute per person. Live.
- **Live location:** off until you turn it on for that plan. Only people who are going see it. A position older
  than 30 minutes is hidden, removed by a job every 10 minutes, removed when you say no or leave, and removed
  18 hours after the outing's start. Live.
- **Live updates:** Supabase Realtime, one channel per plan, same access rules as the tables. Planned in the app.
- **Car seats: removed** (Rishith, 2026-12-20: "remove this feature"). No Ride together screen. The tables `plan_cars` and `plan_seats` stay in the database, unused, in case he wants it back.

## 7. Going, and what you keep

| Piece | How | State |
|---|---|---|
| Tracking | GPS, motion and (if allowed) Health on the phone. Works with the screen off | built |
| Trip | Distance, climb, route, photos. Visible to friends or private. With "hide the place" on, the phone sends no route and no exact position, so the server never holds them | built on phone, table live; the hide rule is planned in the app |
| Patch | One per place. The server gives it only for a trip of your own to that place | rule live |
| Ticket | The plan as a card with the route | built |
| Trip film and share cards | 9:16 film from the 3D terrain and your photos, for Reels and Stories | planned |
| Calendar | Apple's event editor, filled in | built |

A person can still record a trip they did not take; that only decorates their own profile, so it is accepted.

## 8. The sky

For each hour: `score = low cloud - mid cloud - half of high cloud - rain chance`. Standing above the clouds
needs thick low cloud, clear sky above it, and a summit high enough above where you start. The result is
**good, fair or poor, with the reason in words, and always "a chance, not a promise"** (`Sky.swift`, built).

- Release builds read WeatherKit. **Blocked** on the paid account.
- Debug builds read Open-Meteo, which is not allowed in a commercial app, so it is compiled out of releases.
- Sky alerts for saved places (Pro): an hourly job checks saved places per 5 km cell and sends a push. Planned.

## 9. Money

- Prices and what is free: `pricing.md`. Purchases use StoreKit 2 on the phone (built).
- Free limit: one plan a week. **The server enforces it now** (live): a second plan in seven days is refused
  unless `entitlements` says the person is Pro, and deleting a plan does not give the slot back.
- `entitlements` is a table only the server can write; a person can read only their own row (live).
- Planned, blocked on the Apple account: Apple notifies an Edge Function of every purchase and renewal; the
  function checks Apple's signature and writes `entitlements`. Until that exists nobody can become Pro on the
  server, which is right, because real purchases need the same Apple account.
- For testing: give a test account Pro with one row in `entitlements` from the Supabase dashboard.
- "Who is Pro" is never a column a user can write. That mistake is on the list in section 11.

## 10. The database today

Project `cursive`, us-west-1, free plan. Six migrations: `cursive_core`, `group_plan`, `harden_access`,
`find_profile_case_and_cleanup_job`, `saves_blocks_reports_pro_storage`, `block_leaves_plans_private_home_area`.
Every table has row-level security;
signed-out callers have no rights at all.

| Table | Read | Write |
|---|---|---|
| `profiles` | you, friends, a person whose request you received, plan-mates | your own row; name, handle, photo only |
| `profile_private` (home area) | you and accepted friends | you |
| `friendships` | the two people | requester creates as pending; addressee can only accept |
| `crews`, `crew_members` | owner and members | owner |
| `plans` | owner, anyone not out | owner; never the owner or code columns |
| `plan_members` | members; your own row | join through the link; change your own answer only |
| `plan_options`, `plan_votes` | members | active members |
| `messages` | active members | active members, as themselves |
| `plan_items` | active members | active members; your own claim |
| `plan_cars`, `plan_seats` | unused: the seats feature was removed from the app | |
| `plan_locations` | people going, fresh rows only | your own row, while going |
| `trips` | you; friends if you allow; plan-mates | you; a plan can be attached only if you are in it |
| `patches` | you and friends | you, with a trip of your own to that place |
| `saves` | you | you; 2,000 at most; links must be https |
| `blocks` | the one who blocked | the one who blocked |
| `reports` | nobody in the app | anyone, as themselves, 20 a day; the quoted text is filled by the server |
| `entitlements` | your own row | the server only |
| files: `avatars`, `trip-photos` | you; people who can see your profile or trips; never someone blocked | your own folder only; images only, 2 MB and 8 MB |

Functions people can call: `join_plan(code)`, `rotate_invite(plan)`, `find_profile(handle)`, `delete_account()`.
Each checks who is calling. Job: `cursive-cleanup` every 10 minutes. Still to add: a public bucket for place packs,
the funnel `events` table, and the Edge Functions.

## 11. Security

### 11.1 What went wrong in other AI-built apps, and our answer
| Failure seen in the wild | Cursive |
|---|---|
| Database rules off or too loose. The Lovable case (CVE-2025-48757), Moltbook: 1.5M tokens and 35,000 emails exposed | Rules on all 20 tables, and **tested by attacking them**, not by looking at a setting |
| Rules exist but nobody tried to break them | The attack test below runs after every database change |
| A secret key shipped inside the app | Only the publishable key is in the app, and its file is not in git. The secret key will exist only inside Edge Functions |
| Storage left public (the Tea app: 72,000 images) | Private buckets, one folder per person, images only, size caps (live, tested). Only place packs will be public |
| Anyone can change fields they should not ("make me admin", "make me Pro") | Updates are limited to named columns per table. Pro is server-written only |
| No limits: floods, guessing | Limits on chat, friend requests and invite codes are live. Sign-up limits: section 11.4 |
| Reading other people's rows by changing an id | Tested for every table below |
| Trusting the app | Every rule is enforced in the database. The app is treated as hostile |

### 11.2 The attack test
Three test accounts are made inside one transaction: a victim, an attacker and a helper. The attacker tries
37 things, then 34 against the newer tables, then 10 from a second pass; everything is rolled back, so no test
data stays. Run on 2026-12-20. "Before" is the state at the start of the day; the second pass found the last two
rows after the first fix, so one round of testing was not enough:

| Attack | Before | After |
|---|---|---|
| Turn someone else's friend request into an accepted friendship with the victim, then read their private trips | **worked** | blocked |
| Open an invite link and read chat and live locations without accepting | **worked** | blocked |
| Say no to a plan and keep watching live locations | **worked** | blocked |
| List every profile in the app | **worked** | blocked (own row only) |
| Attach a trip to a stranger's plan | **worked** | blocked |
| Give yourself a patch with no trip | **worked** | blocked |
| Signed-out read or write of anything | blocked | blocked |
| Post in a chat you are not in, or as someone else | blocked | blocked |
| Edit or delete another person's plan, trip or profile | blocked | blocked |
| Take over a plan, move yourself into another plan | blocked | blocked |
| Empty a table | allowed by grant, not reachable | blocked |
| Guess invite codes | unlimited | stopped at 20 an hour |
| Flood a chat | unlimited | stopped at 30 a minute |
| Find people by partial handle or wildcard | n/a | nothing returned |
| Delete an account: rows left behind | 0 | 0 |
| Make yourself Pro; make a second free plan; delete a plan and make another | n/a | blocked |
| Plant a save in someone's list; read their saves; save a non-https link | n/a | blocked |
| Read reports; forge the quoted text; report as someone else; report a message from a chat you are not in | n/a | blocked |
| Upload into someone's folder; read a stranger's files | n/a | blocked |
| After being blocked: see their trip, profile, files, messages; send a request; open their invite link | n/a | blocked |
| Create a block in someone else's name; see who blocked you | n/a | blocked |
| Stay in a plan after its owner blocked you, and keep seeing the place, time and trips | **worked** | blocked |
| Send a friend request (or open an invite link) and read the person's home area | **worked** | blocked |

The normal paths were tested in the same runs and still work: accept a real request, join by link, say in and
read chat, save your own trip, earn a patch for it, save a Reel link, upload your own avatar, report a message,
make a first plan, make a second one as Pro, delete your own account.

Supabase's own checker shows only intended warnings (checked 2026-12-20 after the places migration): six functions
that signed-in people are meant to call (`delete_account`, `find_profile`, `join_plan`, `rotate_invite`,
`search_places`, `get_places`) and one notice that `places` has row security on with no policy, which is the
point: nobody reads that table directly.

### 11.3 Standing rules for every change
1. A new table gets row-level security and its rules in the same migration, and a line in the attack test.
2. Updates are granted by column. No "update everything".
3. Functions that run with owner rights set an empty search path, check the caller, and are closed to signed-out callers.
4. No secret in the app, the repo, a log or a chat. The publishable key only.
5. Anything that costs money or sends something to a person has a limit.
6. Nothing from the app is trusted: prices, Pro, ids, times.
7. Private files get short-lived links. No public bucket for anything a person made.

### 11.4 Not covered yet
This is a list of what was **not** tested. Nothing here says the app has no holes.
- The app is not connected, so the real sign-in, the Keychain storage and Realtime with a real phone are untested.
- The storage rules were tested in the database, not yet with a real upload from a phone.
- Edge Functions do not exist yet.
- After an account is deleted its files stay in storage unless the app deleted them first (seen in the test).
- Sign-up abuse: the email-code limits and bot check are settings in the Supabase dashboard. **Rishith to check
  them** (Auth, Rate Limits, and turn on the bot check).
- Chat has block and report on the server; no word filter, and the buttons are not in the app yet.
- An invited person sees the names and photos of the people in the plan. That is intended; a forwarded link
  shows them to whoever opens it, until the owner replaces the code.
- No outside person has tested any of this. Worth doing once before launch.

## 12. Privacy
- Location is asked for at first use and only while using the app. Live location is a separate switch per plan.
- Health data is read only and never leaves the phone.
- A place search sends its words and your position to our server for that call; neither is stored (section
  3.6). Recent searches stay on the phone. A saved Reel keeps only its link.
- No analytics vendor. Funnel counts (ask, plan, invite, paywall, trial, paid) go to one table of our own, without
  search text or positions. Planned.
- Before review: privacy manifest, App Privacy labels, in-app account deletion.

## 13. Build order from here
| # | Work | Who |
|---|---|---|
| 1 | Finish the white-base screens and the button and colour pick | Astra, app builder |
| 2 | Database: `saves`, `blocks`, `reports`, Pro, `delete_account`, storage buckets: **done, live**. Migrations and the attack test saved under `backend/supabase/` | lead |
| 3 | Places database and `search_places`: **done, live**. In the app, after sign-in exists (row 4, since search needs an account): call it in place of `OSM.swift`, cache results and saved places for offline, show both credits | lead (done), app builder |
| 4 | Connect the app: sign in, profile, friends, plans, chat, votes, list, Realtime | app builder |
| 5 | Share extension: save from a Reel, then the one run on a real iPhone | app builder, Rishith's phone |
| 6 | Block, report, delete account in the app | app builder |
| 7 | After the Apple account: WeatherKit, push, Sign in with Apple, purchase check on the server, TestFlight | all |
| 8 | Trip film and share cards | app builder |

## 14. Needs Rishith
- Apple Developer Program, $99 a year. Most of step 7 waits on it.
- A web address for invite links, about $12 a year.
- Supabase Pro, $25 a month, before launch (the free plan pauses after a week idle).
- The Supabase sign-up limits and bot check (section 11.4).
- One test of the Reel share on his iPhone once the extension exists.
- Final prices (`pricing.md`). A Meta app id only for the Stories sticker.

## Sources for section 11.1
- [The Register: Lovable-hosted app exposed 18K users](https://www.theregister.com/2026/02/27/lovable_app_vulnerabilities)
- [Superblocks: the Lovable vulnerability explained](https://www.superblocks.com/blog/lovable-rls-breach)
- [CVE-2025-48757](https://feedly.com/cve/CVE-2025-48757)
- [The Next Web: Lovable left projects exposed for 48 days](https://thenextweb.com/news/lovable-vibe-coding-security-crisis-exposed)
- [SecurityWeek: vibe-coded apps riddled with exploitable flaws](https://www.securityweek.com/vibe-coded-apps-riddled-with-exploitable-security-flaws/)
- [Cloud Security Alliance: AI-generated vulnerabilities at scale](https://labs.cloudsecurityalliance.org/research/csa-research-note-ai-codegen-vulnerability-debt-2026)
- [NowSecure: OWASP flaws in AI-generated code and mobile apps](https://www.nowsecure.com/blog/2026/05/19/what-owasp-vulnerabilities-in-ai-generated-code-mean-for-mobile-app-security/)

The breach figures above come from news reports and vendor posts, not from our own checking.
