# The brief: Cursive 1.0 (2026-12-21)

Rishith: "look at every single thing ... lucrative ... on the App Store ... what's practical, what's not ... the greatest
ever mobile app ... every screen, every colour ... $5,000 a month ... is this even in demand?" This page is the prompt
every builder works from. Where an older page differs, this one wins. His picks in `gems.md` still stand.

## 1. The verdict on demand
| What we could sell | Evidence (2026-12-21) | Verdict |
|---|---|---|
| "Find hidden gems" | Six App Store rivals looked at: 31 ratings between them, four have too few to show | Weak. People like it, few pay for it. Never the headline |
| "Will the sky be good?" | Alpenglow, one developer, side project: 2.2K ratings, sells $19.99 a year and $29.99 for life. Helio 136 ratings, Sunix 18 | Small but proven. People pay for the forecast |
| Hiking and outdoors | AllTrails: outside estimates mostly $3M to $6M a month | Large, owned by others. We do not fight on trail data |

Nobody we found joins the two: **the place and the hour**. So the promise changes from "hidden gems near you" to:

> **Know which morning the view is worth waking up for.** Cursive watches the sky over the places you like and tells you
> the evening before: where to go, when to leave, what you will see.

"Hidden spots" stays as the way in. The alert is the reason to pay and to stay. Not known: what is trending on Instagram
this week. We could not see it from outside; the test in section 7 answers it with real posts.

## 2. The money
- Benchmarks (RevenueCat 2026): Travel apps get 4.1% of downloads to start a trial and 43.5% of trials to pay, so about
  1.8% of downloads pay. Health and Fitness: 2.9% by day 35. Apps with a hard paywall: 10.7%, free with a paywall: 2.1%.
- $29.99 a year after Apple's 15% is $2.12 a month. **$5,000 a month in hand = about 2,350 yearly members = about
  132,000 downloads at 1.8%**, 81,000 at 2.9%, 47,000 at 5%.
- Odds, said straight: 17.3% of new subscription apps reach $1,000 a month and 4.6% reach $10,000 within two years.
  $5,000 lies between. It is possible and it is not the likely outcome. This month is for launch and proof, not $5,000.
- The two levers we control: more downloads that pay (show the value before asking) and members who stay (alerts).

## 3. What is in 1.0 and what waits
| In 1.0 | Waits, and why |
|---|---|
| Discover from our own database, no account | Accounts, friends list, chat, votes: need sign-in, moderation, block and report before Apple allows them |
| Ask for a view | Live location of friends: same, plus the highest privacy risk |
| Place page with the sun path | Save from a Reel: needs tests on a real phone and is not why people pay |
| Plan, ticket, share as a message | Friends map, secret spots, offline packs |
| **The land you can touch, and its film** (section 3D below; moved into 1.0 on 2026-12-21) | Music in the film: needs licensed recordings |
| Track the outing, Lock Screen, history, patch | Beating Strava. Tracking is there so an outing is remembered |
| Sky alerts, Weekend picks, Pro | More countries: needs a bigger database plan |

No account in 1.0 removes a sign-up wall, a class of rejections and most of the server work. Nothing already built is
deleted: what waits is hidden, not shown as "coming soon".

## 3D. The land you can touch (2026-12-21, Rishith: "3D insane beautiful ... people will want to pay for this")
| App | What the evidence says | What we do |
|---|---|---|
| Relive | 4.8 from 70K ratings, Plus $6.99 a month or $38.99 a year. Outside estimates of revenue disagree: $100K to $300K a month. Complaints seen (few reviews readable): slow video making, paywall on once-free numbers, recordings that drop | A replay with your photos sells. Ours is live at once, and recorded numbers stay free for ever |
| Strava Flyover, at launch in 2023 | Touching it ended it; no photos; no save; a 12-hour hike took 6 minutes. Sharing came later. Subscribers only | Touch is the point. About 12 seconds at any length. Photos and saving from day one |
| TravelBoast | 4.5 from 2.2K; $29.99 a year and $1.99 packs. Estimates $30K to $40K a month. Complaints: crashes, cut-off video | One tested 9:16 film, no editor |
| Slopes | Founder: $1M a year by 2022, after nine years; word of mouth, share cards; trip passes for people who go rarely. $5,000 of Instagram ads did little | Each film carries the name. Consider a trip pass after launch |
| Apple Design Awards 2026 | Tide Guide won for a palette that follows the sky through the day; Moonlitt for touch and a clear sky tool | Real sun, real hour, your hand on it |

Not found: a new outdoor app that went viral in 2026, or proof of a route-video trend. 3D previews alone are common
(AllTrails Plus, HiiKER, PeakVisor), so 3D is not the reason to pay by itself. **The reason is the hour:** see the mountain
in the light of the morning you are about to go, then replay the morning you had.

1. **Before:** on a place, slide through tomorrow and see the real sun move over the real land. It opens at the best hour.
   Cloud is drawn only when the forecast says so, and is called a forecast.
2. **After:** slide, turn, play (branch `replay`).
3. **Film:** a 9:16 film of about 12 seconds made on the phone: the replay, your photos, place, date and distance.
   The first and last stretch of the route are left out unless you choose to show them, so a film never gives away a home.

Free: all touching, playing, every recorded number, and a film with a small "Cursive" at the end. Pro: tomorrow's light for
every place (free: one place), films without the mark in the highest quality, every land style. Prices stay the same.
**Proof:** first picture of the land within 1 s from cache; film ready in under 15 s on a real iPhone (a simulator figure
does not count); no crash or cut-off film on the smallest and largest phone.

## 4. The five moments that decide it
1. **First 60 seconds.** Open, one sentence and one photo, "Where are you?" (location, asked only after saying why),
   then a real place near them with its next good hour. No tour. No account. No form.
2. **First screen, every time.** A real place within one second. Never a grey box, never "Loading".
3. **First ask.** "Above the clouds" gives one place, one hour, one reason. If nothing fits, the nearest thing that does.
   Never an apology about a map server.
4. **First save.** "Tell me when the sky is good here." This is where Pro is offered, because it is what Pro does.
5. **The evening message.** "Mount Tam, tomorrow 7:05. Fog below, clear above. Leave 5:50." Tap: the plan is made.

## 5. Work, slice by slice
### A. Places (branch `gems`)
1. `PlacesAPI.swift`: `search_places` and `get_places` by POST with the publishable key from `Backend.xcconfig`. Words and
   position in the body, never in the address. 6 s limit, one retry, no log of position.
2. Discover asks for photo places within 150 km (hidden first), then 400 km, then the best without a photo. Apple Maps and
   OpenStreetMap live lookups leave the first screen. `OSM.swift` goes from release builds.
3. Ask uses the same call with the wish's kinds and radius; then height, drive time and sky on the top 20 as now.
4. All 24 kinds decode. An unknown kind is a plain "Place", never a crash.
5. Photo address from the file name through Commons at the width needed, kept on the phone. Author and licence shown.
6. The last good feed is saved and drawn at once next time; fresh results slide in only below what is on screen.
7. A city plaza is not a gem: a park under 1 km from the centre of a town never leads. A header photo never shows
   mountains where there are none: the header is the first card's own place or plain paper.
**Proof:** cold start in San Francisco, New York, Chicago, Houston, Dallas: words and one real card in under 2 s on a
fresh install, 0.5 s on the second start. "A peak above the clouds" answers in all five, or says the nearest that fits.
With no network: the last feed. First start with no network: one sentence and Try again.

### B. Alerts and Pro (branch `pro`)
1. **Watch a place.** On the place page and in Saved: one switch, "Tell me when the sky is good". Free: 1 place.
   Pro: every place.
2. **The check.** On opening the app and in iOS background refresh: forecast for watched places, the sunrise, sunset and
   above-the-clouds windows of the next days, scored by the code that draws the sun path. One rule for both.
3. **The message.** Local notification at 7 pm the evening before (the leave time decides: never sent after it). At most
   one an evening, the best place wins, none for "fair". A changed forecast removes or replaces it. Tap opens the plan.
   Honest limit: iOS decides when background refresh runs; a server check comes with the paid Apple account.
4. **Weekend picks.** Thursday 6 pm: the three best place and hour pairs for the weekend. Free sees the first.
5. **The Pro page** sells in this order: alerts for every place, weekend picks, unlimited plans, all land styles. Shown at
   the second watched place, at the second plan in a week and from You. Trial, price, renewal and cancel stay in plain
   words. If prices are not loaded there is no fake price and no "Loading": the button waits quietly with its shape and
   the page can be read.
**Proof:** tests with fixed forecasts: good, fair, changed to bad, two good places, past the leave time, time zones,
refused notifications. A real notification photographed on the simulator's Lock Screen and tapped through to the plan.

### C. First run and Apple's list (branch `first-run`)
1. Three steps as in section 4.1, skippable, never shown again. Location refused: type a town; everything works.
2. Privacy manifest, purpose texts that match what the app does, credits page (OpenStreetMap, photos, land), support and
   privacy links, version. Release build with no debug host, no test switch and no key but the publishable one.
3. App Store text and six screenshots made from the real app, saying section 1's promise.
**Proof:** fresh install to first real place in under 20 s and at most 3 taps. A script lists every web host in the
release build.

### D. The outing (branch `tracking`)
The three fixes already sent: long pauses, taps after the app was closed, one clock when GPS is lost.

### E. Pictures
Launch where the views and pictures are. Photo places within 150 km on 2026-12-21: Seattle 275, San Francisco 104,
Denver 99, Los Angeles 90, New York 75, Atlanta 35, Chicago 17, Miami 7, Houston 1, Dallas 0. A search of 237 places
around Dallas and Houston found 10 more, so free photo libraries will not fill flat cities. Posts and the App Store text
aim at the first five; elsewhere the app offers weekend trips, named as such with their drive time.
Later goal, not a launch condition: Every one of the 25 largest metros has at least 8 photo places within 150 km, or we say which do not.

## 6. The look: what "premium" means, as checks
His test: "is this a vibe-coded look?" A screen fails if any line below is true. Checked on the smallest and the largest
phone, normal and largest text, by looking and by script.
1. A button, bar or badge lies over a picture's control, a price, a card's text or another button. (His crops: Invite
   friends over the play button; the main button over the monthly price.) The last row ends 24 pt above the bar.
2. A word is cut or faded mid-word: chips, titles, prices. A row that scrolls ends on a gap, not through a word.
3. "Loading" or a grey box is shown. Order of choice: show the saved content; show the page with its real words and the
   photo's own colours, then the photo; hold the button's shape with a quiet moving line. Words only after 4 seconds, and
   they say what is happening.
4. A colour that is not paper, ink, grey text, or taken from the photo or land on that screen. Orange only on the route.
   No purple or blue wash, no beige boxes, no green left from the old build.
5. More than one filled button, more than three text sizes in one view, two corner sizes side by side, or two cards of
   the same shape in a row of three.
6. An icon that only repeats the word beside it. A sentence that says what the picture already shows. A label above a
   title. Any word a friend would not say.
7. A tap with no answer within 100 ms, a view that pops in, a jump when data arrives, or motion that blocks a tap.
8. A number that disagrees with another screen, or a promise about weather or safety.
Beyond passing: each main screen has **one** thing worth showing a friend (Discover: the photo melting into its colours;
place: the sun path under a finger; plan: the flight to the top; outing: the land you turn; history: your line on it).

## 7. How the first 1,000 users come
1. Before spending on more features: 20 short posts, real licensed photos, hook "This is 40 minutes from San Francisco"
   and "The one morning this week you can stand above the clouds". Two a day, ten days, one city. He posts; we prepare.
2. **Keep going** if one post in ten passes 10,000 views and at least 1 in 100 viewers of the profile taps the link.
   **Change the pitch** if none does after 20. **Stop** if two pitches fail. These lines are our judgement, not a study.
3. The app is ready for them only when section 6 passes twice in a row (`release-gate.md`).

## 8. Only he can do
Apple Developer account, $99 a year: without it there is no store, no real forecast in the shipped app and no real
purchases. Then a support address, a web page for privacy, and the accounts the posts go out from.

Sources: revenuecat.com/state-of-subscription-apps-2026 · App Store pages of Alpenglow, Photerra, FIND, Stample, Seek,
Hiddenly, Untrodden · jackwallner.com/ios/sunset (written by a rival) · airbridge.io, appfigures.com, appvulture.com
(AllTrails estimates, which disagree) · developer.apple.com/app-store/review/guidelines
