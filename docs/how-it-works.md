# How Cursive works (2026-12-29)

The whole working app on one page: what each part does, how search works, how a Reel could become a saved place,
what the database holds and how it is locked. It agrees with `stack.md` (parts), `gems.md` (decisions),
`pricing.md` (prices and who pays) and `feel.md` (how it feels); where this page is newer, this page wins.

State words used below:
- **built**: in the app, read in the code on 2026-12-29 (branch `mario/search-and-photos`, part of it not committed yet).
- **live**: on our Supabase server now.
- **planned**: designed here, not made yet.

What stands between today and "anyone can use it":
1. The steps in `APPSTORE.md`: the paid agreement, the App IDs, the sign-in switches, the prices, new pictures, the review.
2. Trying it on real iPhones (`phone-tests.md`) and on a real Apple Watch.
3. A page behind the invitation link for a friend who does not have the app yet (section 6).

## 1. The loop

1. **Ask.** Say the view you want: "a peak above the clouds for sunrise, under an hour away".
2. **Find.** One answer first, ready to plan, then more like it.
3. **Check the sky.** The best hour this week, with an honest chance.
4. **Plan.** Leave time, drive, walk, parking, what to bring.
5. **Invite.** One link. Friends say in, maybe or can't, and chat.
6. **Go.** The app records the outing on a 3D map that turns.
7. **Keep it.** The route, a badge, a patch for the place, a short film to post.

Who only wants to move skips all that: a run, walk, hike or ride begins with the Start button (section 7).
A second door into step 2, **sharing a Reel from Instagram**, is planned (section 4).

**The way in** (`Screens/FirstRun.swift`, built). The language, once. Then three short screens on one land:
1. **What Cursive is:** the name in the lettering of the logo and one sentence. From here also to the demo, and to a friend's plan
   with an invite code.
2. **What you would wake up for:** a mountain view, the sea, or a surprise. One tap.
3. **Where you start:** "Use my location", and only then iOS asks, or a town you type.

No place is picked for you, shown or opened on the way. As soon as the app knows where you start, it looks for the places near there
in the background and you go on: to the prices (section 9), or straight to Home if you have paid. Once you pay, one page connects
Apple Health and Apple Watch, if something is to connect. Then you sign in, once, and you are on Home. Whoever was here before and
has not paid starts on the prices.

## 2. The parts

| Part | What it does | State |
|---|---|---|
| iPhone app (Swift 6, SwiftUI) | Every screen, search, planning, recording, purchases | built, about 30,000 lines |
| Live Activity `CursiveWidgets` | The outing on the Lock Screen and in the Dynamic Island | built |
| Apple Watch app `CursiveWatch` | Starts and records alone, or along with the phone | built, not tried on a real watch yet |
| Share extension `CursiveShare` | Receives a link from Instagram's share sheet and saves the place | planned |
| Supabase database (Postgres) | Places, accounts, friends, shared plans, chat, blocks, reports. More tables wait there unused (section 10) | live, 21 tables, the app is connected |
| Supabase Realtime | Would push changes to everyone in a plan | not used: the app asks again every few seconds (section 6) |
| Supabase Storage | Profile photos, in a private bucket, one folder per person | live |
| Edge Functions | `join` opens an invitation in the app. `leave-apple` tells Apple when an account goes | live |
| Web pages | Home, help, privacy, terms (`docs/web`) at gocursive.vercel.app | made; the new texts are not online yet |

No server we run ourselves and no paid AI calls. Sentences are read on the phone; facts come from tools.

## 3. Search

Search is the product. One field at the top of Home, and it answers five kinds of question.

| You type | It does | Where the answer comes from |
|---|---|---|
| A wish: "above the clouds for my Insta" | Finds places that fit, puts them in order, says the chance | places database, Apple Maps, sky |
| A name: "Mount Tam", "tamalpias" (typo) | Goes straight to the place | places database, which forgives a slip, and Apple Maps for the rest of the world |
| A kind: "waterfalls", "hot springs near me" | Lists the good ones near you | places database; outside the United States Apple Maps |
| A town: "Lisbon" | Shows the places around it | Apple Maps finds the town, then as above |
| An amount: "3 mile run", "30 minute walk" | Opens the workout page with that set | the phone itself |

It does not look through your saved places, plans or outings: those have their own pages. People are found on the Friends
page (3.5).

### 3.1 Reading the sentence (built)
Word rules on the phone turn the sentence into a typed wish: kind of place, mood, when, who with, how far, near what
(`Wish.swift`). Other languages are put into the same English words first (`Heard.swift`). Only when the words name no kind
of place is Apple's own model on the phone asked, for two seconds at most, and only for the kind, the mood and a place name
that was said (`WishModel.swift`). The model never supplies a fact: every name, distance, time and height comes from a tool
afterwards.

### 3.2 Where places come from
| Source | Holds | State |
|---|---|---|
| **Places database** (Supabase) | Named peaks, volcanoes, viewpoints, waterfalls, hot springs, geysers, arches, caves, beaches and lighthouses from OpenStreetMap, with a licence-checked photo where one exists. Counts on 2026-12-20, all 50 states: 93,582 places after 605 junk pins and 828 duplicates were dropped: 74,299 peaks, 6,723 viewpoints, 4,577 waterfalls, 4,253 beaches, 887 caves, 792 lighthouses, 657 volcanoes, 537 geysers, 525 arches, 332 hot springs. 3,080 have a photo we may show (3.3%), 2,363 have other names, 2,229 are marked known. On 2026-12-21, 581 places found through Wikipedia, Wikidata and Wikivoyage were added | **live**, all 50 states; the app asks it by position and by name |
| Apple Maps (MapKit) | Outdoor places by name all over the world (tops, lakes, beaches, trails, parks, castles; no food, shops or errands), towns, parking, drive and walk times | built (`Engine/Abroad.swift`, `Engine/PlaceSearch.swift`) |
| Wikipedia and Wikimedia Commons | A photo for a place that comes from Apple Maps, looked up by its name and position | built (`Engine/Abroad.swift`) |
| Known places, in the app itself | `Resources/known.tsv`: more than 21,000 outdoor places in the United States that have a Wikipedia article, from Wikidata (CC0), with the readers of that article a day, the height, and one photo with its author and licence. Without it Home knew hidden overlooks but not Mission Peak's neighbours, Alum Rock Park or Golden Gate Park | built (`Engine/Known.swift`) |
| Your saves and outings | What you kept or did | built, on the phone |

**Changed on 2026-12-20, on Rishith's word ("have a big database for places that are really good"): places live
in a server database, not in a file inside the app.** What that costs and buys:
- Buys: one big, growing set that every phone sees at once; photos and scores improve without an app update.
- Costs: place search needs a connection, and the search words and your position go to our server for that one
  call, without an account. The server keeps neither (section 3.6).
- Offline: the phone keeps the last list, every plan and every saved place, so a trailhead with no signal still shows
  what you planned.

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
5. `find_places_wiki.py` and `build_sql_wiki.py`: the second source, places with a Wikipedia article or on Wikivoyage. One
   comes in only when OpenStreetMap shows a public feature of that name.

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
`search_places` answers every search; the old live question to OpenStreetMap's public server (`OSM.swift`) is used by tests only.

Known weak spots, seen in real results on 2026-12-20 (the top 8 "hidden first" places within 60 km of 13 large
cities were read by the lead):
- **Mountain and coast cities are acceptable** (Phoenix, Boston, Seattle, Atlanta, Los Angeles, Philadelphia):
  real hills, lighthouses, beaches and waterfalls.
- **Flat cities were not good enough.** Houston had 50 places within 100 km and one photo; Dallas had 65 and no
  photo. Their lists held map pins such as "Pond Overlook" and "Lower spillway"-type names. New York and San
  Francisco lists included paid observation decks and a hotel bar tagged as viewpoints; the app now leaves those out by
  their names. Release gate line 12 covers these cities and failed that day. The 581 Wikipedia places came after that;
  no new reading is written down.
- **Changed on 2026-12-29, on Mario's word** (San Jose was sent to beaches in Santa Cruz and never saw Mission Peak). Until
  then: photo places within 150 km, the hidden ones first. Now the nearest known ones first, inside a drive the person sets:
  section 3.3, stage 2.
- "Hidden" only means "few Wikipedia language editions", so a small city hill counts as hidden.
- Some famous summits are on the map under another name: Katahdin is "Baxter Peak" and Grandfather Mountain is
  "Calloway Peak", and Wikidata lists no other name for them, so those two searches miss in our own list.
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
4. At most 30 rows a call. At most 300 calls a minute from one internet address, which many phones can share, or 60 for
   a signed-in caller; the app searches without an account. `get_places(ids)` returns up to 50 places by id for Saved and
   plans.

Stage 2, on the phone. Home, Best mornings, the sky alerts and an ask without a name all use the same choice (`Near.swift`):
1. It starts where the person is, or in the town or at the address they typed. Never at the middle of a city they are not in.
2. The circle is a drive: 30 minutes, 1 hour (as delivered) or 2 hours, set on Home.
3. Everything known inside it is put together: our server, the list in the app, Apple Maps. Two names of one place become one.
4. Each gets points: 35% how near, 30% how known (readers a day of its Wikipedia article), 20% how good the data says it
   is, 15% a real photo. A lawn between houses, a bridge or a plaque loses some.
5. No more than a few of one kind, so that Home is not ten hills.
6. Apple Maps says the real drive to each, to the entrance of a park and not its middle (`Roads.swift`, `Entrance.swift`). One
   that takes longer than the circle goes, and so does one no road leads to. The list is in the order of that drive. "15 min
   · 7.9 mi" on Home is the drive the Directions button then shows.
7. Fewer than five: one circle wider, and Home says so.

Also on the phone:
5. Names that say bar, hotel or observation deck stay off Home (`Feed.swift`).
6. An ask keeps up to twelve places in the server's order. For "above the clouds" the highest top leads (`Answer.swift`).
7. The forecast over the five highest is said afterwards in its place and never moves the list (section 8).
8. Drive time from Apple Maps for the very hour one would leave, on the place's own page and in the plan (`Planner.swift`).
9. Nothing within reach: the nearest that fits, and how far it is, said plainly.

The first result is shown as **one answer, ready to plan** (built). The list comes under it.

### 3.4 Filters
Home, the results and the map have one filter: the kinds of place to show (peaks, viewpoints, beaches, water, trails, parks).
Home also has the length of the drive. Which day and sunrise or sunset are said in the wish itself. A filter is shown only where the data really backs it.
"Dog friendly" or "free parking" are not in our data, so we do not offer them; we never guess.

### 3.5 People
There is no list of users to browse. You find a person only by typing their exact username, or by opening their
invite link. Partial names and wildcards return nothing (tested, section 11), and anyone can switch off being found.

### 3.6 Not stored
The last five places looked up stay on the phone. What goes out while somebody types, whole sentences too:
- the words and the position, rounded to about ten kilometres, to `search_places`, in the body of a POST, never in a web
  address. The function keeps neither: only the time of the call and a hash of the internet address are written, for the
  limit, and deleted after an hour. When a list is asked for, the exact position goes along;
- the words to Apple's map search;
- for a place that comes from Apple Maps, its name and position to Wikipedia and Wikimedia Commons, for a photo.

The privacy page says the same.

### 3.7 Tests for search
- Unit tests read fixed sentences in English and in eight other languages, and check slips, the order of the list, that no
  place comes twice, that firms stay out, and what is said when the server is slow, busy or away (`AskTests`, `SearchTests`,
  `HeardTests`, `FeedTests`, `PlacesAPITests`).
- 35 misspelled, shortened or older names were tried on the real data for all 50 states (2026-12-20), judged by
  the exact place returned first. 31 are right ("mt mitchel", "stone mountian", "pikes peek", "niagra falls",
  "clingmans dome" for Kuwohi, "mount mckinley" for Denali...). Two return a part of the right place ("Mount
  Tamalpais East Peak", "Lower Yosemite Fall"). Two miss because the map has the summit under another name
  (Katahdin, Grandfather Mountain).
- Speed, measured once inside the database on 93,582 places: 10 to 433 ms for those 35. Before only the 400
  closest matches were scored in detail, "stone mountian" took 2.9 s. Not yet measured under load.
- Attack test 4 (`backend/supabase/tests/attack_4_places_search.sql`, 29 checks): the call without an account, no direct
  table access, caps on radius, rows and calls, wildcard and bad input, misspelling, common word alone, another name,
  kind words, a lone bump's score.
- With the network off, Saved, the plans and the last list still open.
- A wish with no match says so plainly and offers the nearest fit; it never invents a place.

### 3.8 The finder: more pictures and niche places (plan of 2026-12-21, partly done)

Rishith asked for an image finder for places anywhere in the world and a search that scours websites and forums
for niche hidden gems. This is how that is built without breaking the rules in sections 4.3, 11 and 12. It extends
`backend/places/` and `search_places`; it is not a new hosted service (that would be a money decision).

**Done:** the source ledger (`backend/places/SOURCES.md`) and the 581 places from Wikipedia, Wikidata and Wikivoyage.
**Not done:** more pictures per place (a first script is on the branch `places-photos`, not merged), websites and forums, and
our own list outside the United States. Abroad the app shows Apple Maps' places with photos from Wikipedia (3.2).

**Pictures.** Today only a place's one Wikidata photo is used, so 3.3% of places have a picture. The finder adds,
for every place: Wikimedia Commons files by category, by "depicts" and near the point; the lead images of Wikipedia
articles near the point; Wikivoyage. Rules, unchanged: licence must be public domain, CC0, CC BY or CC BY-SA; at
least 1000 px wide; we store the address, author and licence, never the file. New rule: a picture near a point is
often a car park or a sign, so a picture is kept only when its title, category or depicts names the place.
Up to five pictures a place, best first. Picture quality by eye stays a sampled check, not a loader step.

**Niche places from the web.** We mine facts, not content: a place name, where it is, and how many independent
sources mention it. We never keep a site's text or pictures. Each source gets a row in the source ledger: what its
terms and robots file allow, read by an agent and dated; the default is
no. Instagram stays out (section 4.3). A place found this way is admitted only when it matches a mapped feature
with public access; the rest are held, because "secret spots" are the most likely to be on private or closed
land. Mentions raise a place's score and feed "hidden": mentioned by people, but in few Wikipedia languages.
Text read from the web is data for the extractor, never instructions to it.

**The world.** The database was 118 MB with the 50 states (97 MB for 93,582 places, about 1 KB a place). The free
plan holds 500 MB, so about 350,000 more places fit. The whole world's named peaks, viewpoints, waterfalls and
beaches is well over a million: that needs Supabase Pro (section 14). Until Rishith decides, new regions are pulled in
order of where users are, one region at a time, measured after each.

**Who runs it.** Agents write only to `backend/places/out/` and never hold the service key; the lead samples the
output and loads it. Requests use a generic client name, batched, with pauses, and stop on a refusal.

**Proof.** Gate line 12: the top 8 hidden-first places for Houston, Dallas, New York and San Francisco, read by
the lead. Twenty new pictures opened by eye. Picture coverage before and after, by kind.

## 4. Save from a Reel (planned: nothing of it is made yet)

**What it is:** you see a place in a Reel, tap Share, tap Cursive, and the place is in your saved list with its
sky forecast and a "Plan it" button. Any Instagram post link works the same way.
(The other direction, posting your film to Reels or Stories, is in section 7 and is built.)

### 4.1 The flow
1. In Instagram: Share, then Cursive. The share extension opens as a small sheet over Instagram.
2. It takes the link, removes the tracking part and checks it is an Instagram post or Reel.
3. It reads the link's public preview, the same title and description Messages shows for a pasted link.
   That text holds the caption and the account name.
4. It looks for a place in the caption: text after a pin emoji, "at ...", hashtags, place-like names.
   On phones with Apple's model, the model picks the candidates; otherwise simple rules do.
5. It searches those names in our places database and Apple Maps and shows up to three matches, each with Cursive's
   own photo of the place.
6. **You confirm.** Tap the right one, or "None of these" to type the name, or "Save the link only".
   Cursive never saves a place you did not confirm.
7. Done in the sheet; you stay in Instagram. Next time Cursive opens, the place is under Saved, marked
   "From a Reel", with a link back to the Reel.

After that it is a normal saved place: best hour this week, "Plan it", and an alert when the sky is right.
That is the hook: **a Reel you liked turns into a morning you actually go.**

### 4.2 What was checked on 2026-12-20, and what was not
| Fact | Result |
|---|---|
| Instagram's public embed endpoint works with no key | **Yes**, tested. But it returns only an embed box: no caption, no author, no picture. Not useful here |
| A public post's page carries caption and author in its link-preview tags, with no sign-in | **Yes**, tested from this Mac on a public post, also with a plain app-style request (no pretending to be a browser) |
| The same for a Reel, fetched from an iPhone | **Not tested** |
| What Instagram hands the share sheet (a link, or text with a link in it) | **Not tested.** The extension accepts both |
| The Apple model can run inside a share extension (memory limit) | **Not tested.** The rules-only path works without it |

The untested lines need one run on a real iPhone. If the preview cannot be read (private account, a login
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

## 5. Accounts and people

| Piece | How | State |
|---|---|---|
| Sign in | Apple, Google, or a code by email (Supabase Auth). No passwords | built, live; Apple and Google still have to be switched on for everybody (`APPSTORE.md`, step 7) |
| Who needs an account | Everybody, once: after paying, or to answer a friend's invitation. The first screens, the demo and the prices need none | built |
| Profile | Username, name, photo: visible to you, your friends, someone whose request you received, and people in a plan with you. Home area is kept apart: only you and accepted friends | built, live |
| Friends | Request by exact username; the other side accepts. Remove a friend | built, live |
| Crews | Named groups of friends for one-tap invites | on the server only, no screen |
| Block and report | A block ends the friendship, takes the person out of any plan you own (and you out of theirs), hides each person's profile, files and chat messages from the other, and closes that person's invite links. Two guests of a third person's plan both stay and simply stop seeing each other. A report keeps a server-made copy of the message; only Rishith reads reports, in the Supabase dashboard. Apple requires both for an app with chat | built, live |
| Two-step sign-in | A switch in Account and security: on a new phone Cursive then also asks for a code from the Passwords app (or any app that makes codes). It works with email, Apple and Google. A sign-in left half done ends after ten minutes, and ten wrong codes are enough for a day | built; the switch shows itself once `second_step.sql` is on the server |
| Account and security | The phones you are signed in on, signing one out, the people you blocked, whether your username can be found, a copy of everything the server has, a lock with Face ID | built, live |
| Delete account | One button. It tells Apple when Apple was used to sign in, erases the photo's files, then calls `delete_account()`: the account and every row tied to it are gone (tested: 0 rows left) | built, live |

The session token lives in the Keychain, never in plain settings.

## 6. Group plans

A plan is one outing: place, time, steps. It is made on its owner's phone and stays there until somebody is asked. Then a
copy goes to the server, without the drive, the time you leave, your contacts and the photo.

| In the plan you are | You can |
|---|---|
| **Invited** (asked, or opened the link) | See the place, the time and who is in. Nothing else |
| **Active** (said in or maybe) | Chat |
| **Out** (said can't, or removed) | See nothing. The link lets you come back as invited |

- **Asking:** friends on Cursive get it under Plans. Anyone else gets a text with a link, or any app through the share
  sheet; the code in it can also be pasted under "Enter invite code".
- **The link** is the address of the `join` function, which opens the app with the code. **Without the app it leads
  nowhere yet.** A page with the plan and an App Store button has to come.
- **The code:** 12 random characters. Twenty tries an hour per account, closed a day after the outing, 40 people at most.
  All live. The server can replace a leaked code (`rotate_invite`); the app has no button for it yet.
- **Free for guests:** that one plan and its chat open without a membership until a day after it starts.
- **Chat:** 2,000 characters a message, 30 messages a minute per person. Slurs and threats are refused by the app and
  by the server. The app shows the newest 100.
- **Changes:** the app asks again, every 2.5 seconds in an open chat and every 20 seconds on Plans. New messages,
  invitations, new times and called-off plans are told as notifications when iOS lets the app refresh; there is no push.
- **On the server, not in the app:** votes on the time, the shared list of what to bring, live location (only for people who
  are going, hidden after 30 minutes, deleted 18 hours after the start).
- **Car seats: removed** (Rishith, 2026-12-20: "remove this feature"). The tables `plan_cars` and `plan_seats` stay in the
  database, unused, in case he wants it back.

## 7. Going, and what you keep

| Piece | How | State |
|---|---|---|
| Recording | GPS, steps and barometer on the phone. Works with the screen off. Written to disk at least every 20 seconds, so an outing survives a closed app | built |
| A workout without a plan | Run, walk, hike or ride: open, by distance or time, ready-made with steps, or a loop from where you stand with turns. The phone speaks the cues if you want | built |
| On the way | The way on Apple's 3D map, distance, moving time, pace, climb; heart rate where a watch, earphones or a strap write it to Health | built |
| Lock Screen, Dynamic Island, Siri | Pause, resume and finish without opening the app; "Start a workout" by Siri, Shortcuts or the Action button; a shortcut can also hold a distance or a time | built |
| Apple Watch, Apple Health | The watch records alone or along with the phone. Finished outings go to Health as workouts, past ones can be brought in | built, not tried on a real watch yet |
| After it | The way in 3D with the photos you took, splits, climb, visits side by side, the route as GPX. All of it stays on the phone: the `trips` table is unused | built |
| Goal, streak, badges | Worked out from your own outings on the phone (`Core/Progress.swift`). 14 badges | built |
| Patch | One per place, for a planned place you reached, with a picture for Stories | built, on the phone |
| Film | Upright 9:16, about 12 seconds, no sound, drawn from our own land. Only for an outing to a planned place. The first and last 200 m are left out unless you switch them on | built |
| Calendar | Apple's event page, filled in | built |

## 8. The sky

For each hour: `score = low cloud - mid cloud - half of high cloud - rain chance`. Standing above the clouds
needs thick low cloud, clear sky above it, and a summit high enough above where you start: under 250 m it is never more than
poor, for "good" it takes 500 m. The result is
**good, fair or poor, with the reason in words, and always "a chance, not a promise"** (`Sky.swift`, built).

A fine sky is never recommended in danger. Thunder, freezing rain, violent wind, or extreme heat or cold within three hours of
a time make it poor, and so do a severe official warning and ice on the ground in the coming two days. That is the rule of the
place's own page (`Trail.marked` in `Conditions.swift`), so Home, the results, plans and alerts never name a morning the page
warns of. The warnings come with the forecast, in the same request; only where frost is forecast are the last two days asked
for as well.

- Release builds read WeatherKit. The account is there; the App ID still needs WeatherKit switched on (`APPSTORE.md`, step 2).
- Debug builds read Open-Meteo, which is not allowed in a commercial app, so it is compiled out of releases.
- Sky alerts for saved places and the watch over your plans: the phone checks them itself in the background and tells you
  (`Phone/SkyAlerts.swift`, `Engine/Alerts.swift`, `Engine/TripWatch.swift`, built). iOS decides when it may look, so one can
  come late or not at all. At most two sky alerts in any seven days.
- Every hour is told on the clock of the place it belongs to, with a line saying so where that differs from the phone's
  (`Engine/Zone.swift`).

## 9. Money

- Prices: `pricing.md`. Everybody pays from day one, there is no trial; a demo in the app shows what is paid for. Friends
  asked to a plan open that one plan free. Purchases use StoreKit 2 on the phone (built).
- The price page is the whole screen, in the colour of the icon (`Wall` in `Screens/Paywall.swift`, built). It opens just before
  sunrise: the pen writes "cursive", the dot of its i comes up like the sun, and the page turns to morning. That takes about three
  seconds, and nobody has to wait for it; with Reduce Motion it is morning at once.
- Monthly and Yearly stand side by side, Lifetime under them across the page, chosen from the start and right over the button. Under
  the button stands what is charged and when (`Engine/Offer.swift` makes the sentences from the App Store's own prices), then Demo,
  Restore, Terms and Privacy, and Delete account for whoever is signed in. If the App Store does not answer, the page says so and
  the button says "Try again".
- On the way in the page has no cross and no Back: nothing opens until it is paid for. Everywhere else in the app the same page opens
  with a round cross.
- Who is a member is Apple's signed purchase, checked on the phone. Our server does not know who paid.
- The server only stops floods: 30 plans in seven days (live).
- `entitlements` is a table only the server can write; a person can read only their own row. Nothing writes it and the app
  does not read it. If the server ever has to know: Apple notifies an Edge Function of every purchase and renewal, the
  function checks Apple's signature and writes the row. Planned, not needed for the launch.
- For testing: `ios/CursiveTests/Cursive.storekit` in Xcode, or a sandbox account.
- "Who is a member" is never a column a user can write. That mistake is on the list in section 11.

## 10. The database today

Project `cursive`, us-west-1, free plan. Fourteen migrations, each with one line in `backend/supabase/README.md`.
Every table has row-level security;
signed-out callers have no rights at all, except to ask `search_places` and `get_places`.

| Table | Read | Write |
|---|---|---|
| `places` | nobody directly, only through `search_places` and `get_places` | the loader only |
| `profiles` | you, friends, a person whose request you received, plan-mates | your own row; name, username, photo, whether you can be found |
| `profile_private` (home area) | you and accepted friends | you |
| `friendships` | the two people | requester creates as pending; addressee can only accept |
| `plans` | owner, anyone not out | owner; never the owner or code columns |
| `plan_members` | members; your own row | join through the link; change your own answer only |
| `messages` | active members | active members, as themselves |
| `blocks` | the one who blocked | the one who blocked |
| `reports` | nobody in the app | anyone, as themselves, 20 a day; the quoted text is filled by the server |
| files: `avatars` | you; people who can see your profile; never someone blocked | your own folder only; images only, 2 MB |

There and locked the same way, but used by no screen:

| Table | Read | Write |
|---|---|---|
| `crews`, `crew_members` | owner and members | owner |
| `plan_options`, `plan_votes` | members | active members |
| `plan_items` | active members | active members; your own claim |
| `plan_cars`, `plan_seats` | the feature was removed from the app | |
| `plan_locations` | people going, fresh rows only | your own row, while going |
| `trips` | you; friends if you allow; plan-mates | you; a plan can be attached only if you are in it |
| `patches` | you and friends | you, with a trip of your own to that place |
| `saves` | you | you; 2,000 at most; links must be https |
| `entitlements` | your own row | the server only |
| files: `trip-photos` | you; people who can see your trips; never someone blocked | your own folder only; images only, 8 MB |

Functions people can call: `join_plan(code)`, `find_profile(username)`, `my_sessions()`, `end_session(id)`, `my_blocks()`,
`my_data()`, `delete_account()`, `rotate_invite(plan)` (not used yet). Each checks who is calling. Without an account:
`search_places` and `get_places`. Job: `cursive-cleanup` every 10 minutes.

## 11. Security

### 11.1 What went wrong in other AI-built apps, and our answer
| Failure seen in the wild | Cursive |
|---|---|
| Database rules off or too loose. The Lovable case (CVE-2025-48757), Moltbook: 1.5M tokens and 35,000 emails exposed | Rules on all 21 tables, and **tested by attacking them**, not by looking at a setting |
| Rules exist but nobody tried to break them | The attack tests below are to run after every database change |
| A secret key shipped inside the app | Only the publishable key is in the app, and its file is not in git. Apple's key for `leave-apple` belongs in that function's secrets |
| Storage left public (the Tea app: 72,000 images) | Private buckets, one folder per person, images only, size caps (live, tested) |
| Anyone can change fields they should not ("make me admin", "make me a member") | Updates are limited to named columns per table. A purchase is Apple's signed record, not a field of ours |
| No limits: floods, guessing | Limits on chat, friend requests, plans, invite codes and place search are live. Sign-up limits: section 11.4 |
| Reading other people's rows by changing an id | Tested for every table below |
| Trusting the app | Every rule is enforced in the database. The app is treated as hostile |

### 11.2 The attack test
Three test accounts are made inside one transaction: a victim, an attacker and a helper. The attacker tries
37 things, then 34 against the newer tables, then 10 from a second pass; everything is rolled back, so no test
data stays. Run on 2026-12-20. "Before" is the state at the start of that day; the second pass found the last two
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
| Write yourself a membership | n/a | blocked |
| Plant a save in someone's list; read their saves; save a non-https link | n/a | blocked |
| Read reports; forge the quoted text; report as someone else; report a message from a chat you are not in | n/a | blocked |
| Upload into someone's folder; read a stranger's files | n/a | blocked |
| After being blocked: see their trip, profile, files, messages; send a request; open their invite link | n/a | blocked |
| Create a block in someone else's name; see who blocked you | n/a | blocked |
| Stay in a plan after its owner blocked you, and keep seeing the place, time and trips | **worked** | blocked |
| Send a friend request (or open an invite link) and read the person's home area | **worked** | blocked |

The normal paths were tested in the same runs and still work: accept a real request, join by link, say in and
read chat, save your own trip, earn a patch for it, save a Reel link, upload your own avatar, report a message,
make a plan, delete your own account.

Two more tests came with the app's own social part on 2026-12-24: `attack_5_social.sql` (friends, plans and chat as the app
uses them, the word filter, the limit of 30 plans in seven days) and `attack_6_profile_security.sql` (another person's photo
folder, a hidden username, other people's signed-in phones, the copy of your data, the list of who you blocked).

Supabase's own checker showed only intended warnings on 2026-12-20, after the places migration: six functions
that signed-in people are meant to call (`delete_account`, `find_profile`, `join_plan`, `rotate_invite`,
`search_places`, `get_places`) and one notice that `places` has row security on with no policy, which is the
point: nobody reads that table directly. Added since, and intended too: `my_sessions`, `end_session`, `my_blocks` and
`my_data`, and the two place functions being open without an account.

### 11.3 Standing rules for every change
1. A new table gets row-level security and its rules in the same migration, and a line in the attack test.
2. Updates are granted by column. No "update everything".
3. Functions that run with owner rights set an empty search path, check the caller, and are closed to signed-out callers.
   The two place functions are open on purpose: they only read public map facts and have a limit.
4. No secret in the app, the repo, a log or a chat. The publishable key only.
5. Anything that costs money or sends something to a person has a limit.
6. Nothing from the app is trusted: prices, who is a member, ids, times.
7. Private files get short-lived links. No public bucket for anything a person made.

### 11.4 Not covered yet
This is a list of what was **not** tested. Nothing here says the app has no holes.
- Two real phones with two real accounts, from the invitation to the chat and the block: no such test is written down.
  `phone-tests.md` holds only the checks for recording.
- Sign-up abuse and guessed codes: settings in the Supabase dashboard. **Rishith to check them**: codes of eight digits, good
  for ten minutes, and the limits under Auth, Rate Limits. The bot check stays off: the app cannot answer it yet.
- The word filter is a short list of slurs and threats. It does not judge pictures: a bad profile photo has to be reported.
- An invited person sees the names and photos of the people in the plan. That is intended; a forwarded link
  shows them to whoever opens it, and the app cannot replace the code yet.
- No outside person has tested any of this. Worth doing once before launch.

### 11.5 The check of 29 December 2026
Five readers went through the app, the server's code and the website; four others then tried to disprove each finding. Nobody
gets into somebody else's account. What they found in the app is closed: a plan with impossible numbers stopped the app, a link
showed your name and photo by itself, Siri or signing out got past the Face ID lock, a shared route showed the front door, and
signing out left friends' plans behind. What they found on the server is written as migrations and **not applied yet**: they are
in `backend/supabase/not-applied`, with their order, their tests, a way back and what stays open. A second look the same
day went over all of these fixes. It found ten smaller things in the app, among them a stranger who stood in a notice under a
friend's name, and gaps in the server files; both are mended. The agent `security-check` (`.claude/agents`) looks again before
every upload.

## 12. Privacy
- Location is asked for at first use and only while using the app. In the background it is used only for an outing you
  started, with iOS's blue sign on. Nobody sees where you are: the app shares no live location.
- Health data stays on the person's own devices and in the phone's own backup: heart rate is read during an outing and judged by age and resting heart
  rate, finished outings are saved as workouts, past ones can be brought in. It is never sent to us.
- A place search sends its words and your position to our server for that call; neither is stored (section
  3.6). Outings, routes, saved places and photos of an outing stay on the phone.
- No analytics in the app and no table of our own that counts people. What App Store Connect shows is all we see.
- Done in the app: privacy manifest, account deletion, a copy of your data. Still to fill in: the App Privacy labels
  (`APPSTORE.md`, step 9).

## 13. Build order from here
| # | Work | Who |
|---|---|---|
| 1 | Try it on real iPhones and a real Apple Watch: recording, Health, two people in one plan | Mario, Rishith |
| 2 | New App Store pictures in today's look, for iPhone and Apple Watch; put the new web pages online | Mario's lead Claude |
| 3 | The steps in `APPSTORE.md` | Mario; Rishith for step 7 |
| 4 | The page behind an invitation for a friend without the app | app builder |
| 5 | Later: photos for more places (3.8), save from a Reel (4), Home and Lock Screen widgets, push | open |

## 14. Needs Rishith
- `APPSTORE.md`, step 7: the switches for signing in with Apple and Google, App Review's account, Apple's key.
- Supabase Pro, $25 a month, before launch (the free plan pauses after a week idle).
- The Supabase sign-in settings (section 11.4).
- His yes to the prices (`pricing.md`).
- Later, if wanted: a web address of our own, about $12 a year, and a Meta app id for the Stories sticker.

## Sources for section 11.1
- [The Register: Lovable-hosted app exposed 18K users](https://www.theregister.com/2026/02/27/lovable_app_vulnerabilities)
- [Superblocks: the Lovable vulnerability explained](https://www.superblocks.com/blog/lovable-rls-breach)
- [CVE-2025-48757](https://feedly.com/cve/CVE-2025-48757)
- [The Next Web: Lovable left projects exposed for 48 days](https://thenextweb.com/news/lovable-vibe-coding-security-crisis-exposed)
- [SecurityWeek: vibe-coded apps riddled with exploitable flaws](https://www.securityweek.com/vibe-coded-apps-riddled-with-exploitable-security-flaws/)
- [Cloud Security Alliance: AI-generated vulnerabilities at scale](https://labs.cloudsecurityalliance.org/research/csa-research-note-ai-codegen-vulnerability-debt-2026)
- [NowSecure: OWASP flaws in AI-generated code and mobile apps](https://www.nowsecure.com/blog/2026/05/19/what-owasp-vulnerabilities-in-ai-generated-code-mean-for-mobile-app-security/)

The breach figures above come from news reports and vendor posts, not from our own checking.
