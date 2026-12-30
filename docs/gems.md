# Cursive: find the cool spots near you, then go with friends

Brief of 2026-12-20, with the decisions since in the order they came. It replaces modes.md, worlds.md, onboarding.md and the running app. Where any other doc differs, this one wins; inside it the newest does: **the last section, of 29 December 2026, wins over all before it.**

## Why it can make money
- "Gorpcore" is now "quiet outdoor": earth tones, real places, attainable outdoor moments, and over 1 billion TikTok views. Gen Z wants the spot, not the gear.
- Paid trip planners prove people pay: Wanderlog makes about $147K a month at $5.99 and $16.99. Nobody owns "the cool spot near me this weekend, planned for my friends".
- The hook: open the app, and within 3 seconds see five beautiful, little-known places near you. Tap one, tap "Plan it", and your friends get a ready plan in Messages.

## Core loop
1. **Discover.** A feed of nearby gems: viewpoints, tide pools, swimming holes, quiet trails, forests, secret beaches. Outdoor places only: no food, no shops (Mario, 2026-12-29). Every card shows a big real photo, its distance and one honest line.
2. **Plan it.** One tap builds the outing: best time from WeatherKit (golden hour, low wind, no rain), driving time, sunset time, what to bring (layers, water, headlamp), and parking.
3. **Invite.** Send the plan to friends through Messages (link plus a rich preview). Friends tap In or Out, and the plan updates for everyone.
4. **Go.** Directions in Apple Maps, a Live Activity with the countdown to golden hour, offline details.
5. **Field log.** After the outing, a photo check-in. You earn a **patch** for the place, like a hiking patch. Patches build a collection and a map of where you have been. Friends see each other's logs.

## The headline feature: say the view you want (added 2026-12-20, this section wins)

The first thing on Discover is one text field, not an orb: **"What do you want to see?"** You can type or dictate. Below it are tappable examples: Above the clouds · A peak for sunset · Swimming hole · Hidden beach · Snowy trail · Easy and pretty · Somewhere nobody goes.

Example: *"I want a peak so I can post on my Insta, I want to be above the clouds."* Cursive answers with one plan, not a list:

1. **Understands it.** The on-device Apple model turns the sentence into a request: kind of place (peak, view, water, forest), mood (above the clouds, sunset, quiet), effort (easy, medium, hard), how far to drive, when, and how many people. It may ask one short question back, for example "Sunrise or sunset?".
2. **Finds real places.** Peaks, viewpoints, waterfalls, hot springs and beaches come from OpenStreetMap (name, exact position, summit height) and Apple Maps. Chains and famous crowded spots rank lower.
3. **Checks the sky.** For "above the clouds", it looks for a day and hour when low cloud is thick below and the summit is higher than the cloud layer (Apple WeatherKit gives cloud by height, and the summit height comes from the map data). It gives a **chance** (good, fair, poor) and never a promise. If no day this week works, it says so and offers the best other view.
4. **Builds the plan.** When to leave, the drive, parking, the walk up (distance, climb, time), where to stand for the photo, sunrise or sunset to the minute, and what to bring.
5. **Makes the chat and invites.** One tap opens Messages with the chosen friends already added and the plan card attached. Sending it creates the group chat. Friends tap In or Out on the card, and the plan page shows who is coming. Apple does not let an app send messages by itself, so the user taps Send once.
6. **After.** A photo check-in earns the patch, and a share card sized for Instagram Stories.

Rules: the model only words things. Every fact (height, distance, times, weather) comes from a tool. No invented ratings, no safety promises, and a clear note when a walk is steep, snowy or far from help.

### Data sources and limits
- **OpenStreetMap** (free, needs the credit line "© OpenStreetMap contributors" in the app). The public query server is fine for the prototype. Before launch we need our own copy or a paid host, which costs money: Rishith decides.
- **Apple WeatherKit** needs the paid Apple Developer account (500,000 calls a month are included).
- **Photos:** Apple Look Around pictures may be shown inside the app only. They cannot be used in adverts or posts.

## One app: plan it, then track it (added 2026-12-20, wins)

Cursive is one app, not two. The tracking already built (GPS route, distance, pace, climb, heart rate, Live Activity, summary) lives inside it:
- **Go** on a plan starts tracking the outing: the route line, climb left to the summit, time to sunrise or sunset, and a Live Activity on the lock screen.
- **Finish** makes the summary (distance, climb, time, photos) and that summary earns the patch and the Story card.
- Runs and rides can still be asked for ("a 3 mile run somewhere pretty"): same ask field, same plan page, same tracking.

### No stock screens, ever
Rishith rejected the plain iOS settings look (grey grouped lists, default pickers like "5 km", blue checkmark chips). Never show him or ship a screen made of default Form, List, Picker, Toggle or system-blue controls. Every control is Cursive's own component from the design system: photo cards, faded gradients, big type, custom chips, sliders and sheets. Engine test screens stay internal and are never screenshotted for Rishith.

## Base look: photo first, like Apple's Landmarks app (added 2026-12-20, wins over "Look" below)

Rishith's reference is Apple's Landmarks sample app (the Mount Fuji screen): one stunning photo fills the top of the screen behind the status bar, the title sits on the photo, and the photo fades through a gradient of its own colours into the content. Build on that.

Order of importance on every screen: **1. the photo, 2. the gradient taken from it, 3. the words, 4. the controls.**
- Each place opens as a full-bleed hero photo that stretches when pulled and shrinks into the header when scrolled.
- Feed: tall photo cards, almost edge to edge, with the title on the photo. No thumbnails in grey rows.
- Plan, tracking and summary keep the place's photo and tint behind them, so the whole outing feels like one place.
- Motion: the card grows into the detail page (matched transition), parallax on the hero, and a soft fade between tints.
- Apps to learn from: Apple Landmarks (hero and collections), Airbnb (photo cards, detail page), Apple Maps Guides, Apple Weather (tint follows content), Arc'teryx and Gentle Monster sites (quiet outdoor mood).

### Photos: best first
A place without a great photo ranks lower, because the photo is the product.
1. **Wikimedia Commons** photos near the place, preferring those marked Featured or Quality, at least 2000 px, with the credit and licence shown in the app. Free, no key.
2. **Unsplash** through its official API, if Rishith creates the free developer key. Credit shown.
3. **Apple Look Around**, only as a fallback and only inside the app.
4. No photo: the place is not shown in the feed.
Pick the photo by sharpness, size, sky and colour, never a random first result. Cache on the phone.

## Chosen look: A, light (Rishith, 2026-12-20)
The photo fades into a soft white page. Reference: `.concepts/gems/A.png` and `prototypes/gems/` on branch rishith-codex. B and C are dropped. Dark mode can come later as a setting.

## The standard (Rishith, 2026-12-20: "T.png is beautiful, keep that through the app and we are golden")

`docs/look-standard.png` (Astra's T.png place page) is the look of every screen. Wins over anything above that differs.
- Real photo at the top that fades softly into a warm white page; the title sits on the photo in white.
- Calm type, normal case, few sizes; grey secondary text; small line icons.
- Round frosted buttons on the photo; one dark green pill for the main action, a quiet text button beside it.
- Lots of air. No orange pills, no cards in rows, no mono text, no dark screens.
- Font: **pair 03, Manrope (titles) + Inter (text)**, both OFL (Rishith picked, 2026-12-20). No serif, no display experiments.
New ideas (Sky Dial, 3D terrain, friends map, trip film, patch) are drawn in this same language.

### Sky screen and controls (Rishith picked "3", 2026-12-20 night; wins over the green pill above)
`docs/sky-directions.png`, the right-hand phone. He rejected the clock-face Sky Dial ("screams vibecoded").
- **Sky screen:** the place photo full-bleed, graded by the hour; the time large in title type on the photo with
  the verdict under it; days as plain text (Fri · Sat · Sun); one strip of hourly sky colours you scrub; a real
  switch for the alert. No dial, gauge or ring anywhere in the app.
- **Colour:** deep navy replaces the dark green for the one filled button and selected text. Flat warm-white
  ground, no cream gradient.
- **Controls, counted:** one filled button, one quiet text button, one chip style, the real iOS switch.
- How it was chosen: three directions of one screen beside the approved look, and he picked by number. Do this for
  any new kind of screen before building it.
- **Discover (Rishith picked A on `A5-fix.png`, 2026-12-20 night: "I think A is better"):** the row of friend
  circles is gone. One line of news with stacked faces ("Maya and Eli are going to East Peak on Saturday") and a
  quiet "Join"; nothing when no friend has a plan. Navigation is a floating frosted bar with three words
  (Discover, Plans, You), no icons; Map is a quiet text button beside Filters. The bar must sit clear of the home
  indicator. Ticket relief is navy and blue-grey with the route in sunrise orange (#FF8F4D), no green.
- **Fade: full glass (`docs/frost-directions.png`, phone 3; phone 4 shows it on the sky screen).** Rishith on the
  A4 sheet: "fades aren't too good, use like frosted glass fade". On the choice between glass edge and full glass
  he said he trusts the lead: "whatever looks the smoothest, cleanest, most seamless, no break". So: the photo
  fills the whole screen behind everything. It is sharp above the title; from the title down the page is the same
  photo under a progressive blur and a light warm tint, so each place colours its own page. No opaque white
  except the action bar, and **no break anywhere**: no line, band, step or second surface between photo and
  content. This replaces "fades softly into a warm white page" above.
- **Vivid, then glass (Rishith on the built app, 2026-12-20 night: "it needs to go from vibrant to frosted glass
  fade text"; on a grey blurred band under the Pro photo: "this is not the cleanest").** A picture is at full
  strength and colour where it is a picture; where text sits, it is that same picture blurred under a light tint.
  Never a white or grey wash over a picture, never a separate blurred strip with a start line, never pale relief
  cards. This holds inside cards too: vivid at the top, glass under the text.
- **White paper base; glass is only the hand-over (Rishith, 2026-12-20 late).** The lead pushed the full glass
  into a colour wash (every page ending in blue, lavender or tan, sheet A7-plans). Rishith: "Yea no", then
  pointed at `docs/frost-directions.png`: "This tho", "keep white as base colour", "more premium feels better
  because less vibecoded". So the reference is that sheet as drawn, phone 3: photo sharp at the top, one
  continuous frost under the title, and from about the middle of the screen down the page is warm paper white
  (rgb 255 253 245) with at most a faint trace of the photo. Dark ink text. No page ends in a colour. The sky
  screen (phone 4) is the one exception: there the photo is the content. This narrows the two rules above:
  "each place colours its own page" now means the top of the page only. Premium means fewer things: paper, ink,
  navy fill, sunrise orange on the route line only; no tinted panels or coloured grounds.
- **Seats screen: keep the drawn car (Rishith: "This is chill, just fix the font and colour").** Labels on the
  normal type scale, car body paper white with an ink outline, windows a pale navy tint, on the paper base.
- **Approved as drawn: the first white-base preview (`docs/white-base-approved.jpg`).** Rishith on Discover:
  "pretty good". On the place and sky phones: "except for buttons and colour it's cinematic". So that picture is
  the reference as drawn (pale photo tops, dark ink titles on the frost, pages settling to paper). The lead's
  later notes asking for more vivid tops and white header text are withdrawn. **Only buttons and colour are
  open**; options are drawn on sheet A8 for him to pick by number.
- **No strip behind the pill bar (Rishith on the built app: "Remove the OS chin if we have this pill
  navigation").** The Discover, Plans, You pill floats alone; content scrolls under it to the bottom edge. No
  band, no hairline. Same for the action buttons.
- **What reads as AI-made, checked against web write-ups (2026-12-20; practitioner posts, not research):** the
  tool's default font everywhere, cream page grounds, purple or blue gradients, three equal boxes, generic copy,
  motion for its own sake. Applied here: a neutral white is one of the colour options; real place names and
  numbers stay; one filled button per screen. The font pair (Manrope and Inter) stays because he picked it.

## Premium pass (Rishith, 2026-12-20 evening, wins over everything above where they differ)

Goal: $5K a month (Rishith, corrected; the sums are in `pricing.md`), so the app must spread through friends and look worth paying for at first sight.

### Look: his references (pictures in `.concepts/refs/` of duo-app-codex)
- **Real, high-quality photos with soft blur.** Text and controls sit on blurred, tinted photo (ref-photo-blur-overlay, ref-blur-dial). Round frosted buttons.
- **Faces.** Friends appear as photo circles, like story rings, at the top of Discover and on the map (ref-cutout-faces-bold).
- **One bold object.** Big confident type and a cut-out object with depth (ref-cutout-faces-bold): for us, the patch and the 3D mountain.
- **The globe of people** (ref-airbnb-globe-friends, ref-photo-globe-interaction): a 3D globe or terrain with friends' faces and their photos on the places they went.
- **The dial** (ref-blur-dial): a ring of fine tick marks over blurred colour. This is our Sky Dial (below).
- Still light, calm, airy. Still no orb, no stock controls, no AI-made images.

### Type
Roc Grotesque (his idea) needs a paid app licence, and Adobe Fonts does not allow putting it inside an app, so it is a money decision for Rishith. Free faces with the same wide, friendly character that may be shipped in an app: **Bricolage Grotesque** (headings, OFL) with **Instrument Sans** or **Hanken Grotesk** (text, OFL). Astra shows a specimen of three pairings on real screens and Rishith picks.

### Premium features (new)
1. **3D terrain.** Every plan opens on Apple's 3D map (realistic elevation, satellite): the camera flies the route from the car park to the summit before you go. On the trip, your position moves on the 3D mountain.
2. **Trip film.** After the trip the app replays the flight with your real route and your photos pinned where you took them, and exports it as a short vertical video for Stories. This is the share that sells the app.
3. **Friends map.** A 3D globe and terrain with friends' faces on the places they have been. Tap a face for their trips and patches. "Discover where to go from people you know."
4. **Story rings.** Friends' newest trips as photo circles at the top of Discover.
5. **Sky Dial.** A 24-hour ring: sunrise, sunset, golden hour, and for each hour the chance of being above the clouds. Drag around the dial to choose when to go. It is the signature control of the plan page.
6. **Above-the-clouds alerts.** "East Peak looks good for tomorrow at 6:50. Maya and Eli are free." One tap makes the plan.
7. **Live together.** On a trip, friends in the plan see each other on the 3D map, and friends at home can follow (opt in, ends with the trip).
8. **Plan chat** with a vote on the day and car seats ("2 seats left in Maya's car").
9. **Patch passport.** Embroidered patches per place, seasonal sets (Winter 2027), and a year recap.
10. **Secret spots.** Pins only friends can see. "Gatekeep" hides the place name on shared cards.
11. **Scout.** Each Thursday, three ready plans for the weekend built from the weather and what your friends liked.
12. Offline packs, widgets, Live Activity, Siri.

Everything is for members: there is no free version (`pricing.md`).

### Accounts and friends now run on Supabase (replaces CloudKit)
Project `cursive` (ref hkcdejhruhvtzzsunhnr, us-west-1, free plan) in Rishith's Supabase. Tables with row-level security: profiles, friendships, plans, plan_members, messages, trips, patches; `join_plan(code)` for invite links; realtime on messages and plan_members. Sign-in: email code now; Sign in with Apple and Google when the paid Apple Developer account exists (Apple requires its own sign-in beside Google). The URL and publishable key live in `ios/Config/Backend.xcconfig`, which git ignores.

## Accounts and friends (old, see Supabase above), with no server bill
- Sign in with Apple only.
- CloudKit: a public database for profiles and friend codes, and shared zones for plans and logs. No server for us to run or pay for.
- Add friends from contacts, by friend code or by link.

## What it costs
**`docs/pricing.md` is the one place for this.** Since 2026-12-28 (Mario, to be agreed with Rishith) there is no free
version: a new person answers two short questions, then sees the prices. The one exception is the plan a member asks a friend to:
the friend opens that plan and its chat free, until a day after it starts (`docs/business-plan.md`).

## Look: quiet outdoor
- Big, vivid, real photos. Behind them, faded gradients taken from each photo's own colours, so every place has its own tint.
- Earth tones: moss, clay, sand, slate and fog, with one bright accent for actions (signal orange, like trail markers).
- One type family. Large, confident headings and simple words. Standard iOS controls where they help: tab bar, sheets, Maps.
- No orb, no glow, no purple, no fake 3D, no AI-generated images or people.
- Every screen must be understood by someone who has never seen it.

## Screens
Welcome (3 swipeable photos, Sign in with Apple, location) · Discover feed · Map view · Gem detail · Plan it sheet · Plan page (friends, RSVPs, weather, timeline) · Invite (Messages) · Paywall · Field log / patch earned · Profile (patches, map, friends) · Friends · Settings.
Also: home and lock screen widgets ("A gem near you today"), a Live Activity for an outing, App Intents ("Find a gem near me"), share sheet, and empty, offline, no-location and denied states.

## Data, honestly
Places and photos come from Apple MapKit points of interest and Look Around. The one-line description is written by the on-device Apple model from those facts only. Never invent ratings, hours, safety or legal access. Each gem has a "Report a problem" button.

## Who does what
- **Astra (rishith-codex-f0ad):** the design system and every screen at full detail, as real HTML first, then the Swift look.
- **Swift agent:** the engine (gems, photos, the free limit, StoreKit), then Plan it, CloudKit accounts, friends, widgets and the Live Activity.
- **rishith-claude-lead:** the plan, reviews, integration, phone installs, and the App Store listing.
- Rishith decides the look, the prices and the name, and creates the App Store Connect record himself.

## Seats screen removed (Rishith, 2026-12-20, night)

With a crop of the Ride together car picker: "remove this feature bro". The car and seat picker is out of the app and
out of the designs. This replaces "Seats screen: keep the drawn car" above. The plan flow skips straight past it.

## Buttons and colour: black and white, with vivid sky colour (Rishith, 2026-12-20, night)

His words: "black white + vibrant colours and nice gradients we might be chilling", at the (Not Boring) Weather level
in `feel.md`. Chrome is black and white: neutral white page, near-black ink, black main button, white button on a photo.
Where the vivid sky colour lives is open: sheet A8 shows 0 now, 1 black and white only, 2 sky gradient where photo
meets page, 3 sky colour in small things. He picks by number; nothing is rolled through other screens before that.

**Decided by the lead, 2026-12-20 late:** option 2, the sky gradient where photo meets page. He passed the question
over twice, three agents were waiting on it, and his words ("black white + vibrant colours and nice gradients")
describe 2. He can overrule with a number at any time.

## Action bar never covers content (Rishith, 2026-12-20, night)

With a crop of the built place page where the photo credit sat under Directions and Plan it: "fix it, why does it need
to overlap like this". Rule: the last row of a page rests at least 24 pt above the floating bar, and scrolling content
fades out before it reaches the buttons. Still no strip, hairline or blur band behind the bar.

## Places live in a server database (Rishith, 2026-12-20, night)

His words: "have a big database for places that are really good". Places moved from a file inside the app to the
Supabase database, searched through `search_places`. Details and the trade (account and connection needed for
search) are in `how-it-works.md` section 3.

## Sky strip is one real-sky gradient (Rishith, 2026-12-20, night)

With the built sky screen: "make this a gradient" and "sky needs to reflect colour for real, develop a program that
will find the sky and do that". Read as: the hour strip is one continuous gradient whose colours are computed from the
sun's height and the forecast cloud for that place and hour; the top of the screen takes the chosen hour's sky.
Sheet A11 showed three treatments (1 slim strip, 2 sun path, 3 sky wash), all with the photo on top.
**Picked 2026-12-20, night: 2, sun path** ("your pick good"). A tall panel of the day's real sky colour with the
sun's curve drawn over it and a dot at the chosen time; hours under it, the good window under those.

## Top colour comes from a photo chosen for the moment (Rishith, 2026-12-20, night)

Sheet A13 showed three rules for the colour at the top of Discover, the place page and the plan: 1 moment (the time
of day's colour over any photo), 2 photo (colour sampled from the photo), 3 photo + moment.
**Picked: 3, photo + moment** ("your pick good"). The photo at the top is chosen to fit the moment (a sunrise photo
for a sunrise plan), and the colour that fades into the page is sampled from that photo's lower edge. Never a
colour band laid over a photo it does not match.

## Save from a Reel screens (2026-12-20, night)

Sheet A9 showed the share sheet in three directions (1 compact list, 2 photo carousel, 3 floating card).
**Picked: 1, compact list** ("your pick good", then "question 3 option 1"). Three rows with a small photo, name and
distance, a save mark on each, "None of these" and "Save the link only" under them. The other states on A9
(finding, no match, Saved, empty Saved) are approved as drawn.
Ticket (A10): the line beside the QR reads "Scan to join"; the short code is gone, because a short code can be guessed.

## Release gate (Rishith, 2026-12-20, night)

"When we push to the App Store this thing should be 100% consumer ready ... tested over and over again by smaller
models, then reviewed by you." The process and the gate are in `release-gate.md`.

## The photo-frost cards are the app's theme (Rishith, 2026-12-21)

With a crop of the built Discover screen (Corona Heights, Mount Davidson, two tiles), read as: these colours are our
theme, make everything like this. It is the reference for every screen:
- Paper-white page, near-black type, big quiet space. Colour comes only from the real photo or the real land.
- A sharp, vivid photo that melts into its own blurred, lifted colours, with the text on that frost. Never a flat
  colour panel, a tint that is not in the photo, or a hard edge. Recipe: "Card frost" in `prototypes/gems/TOKENS.md`.
- Same corners and spacing as those cards. No new accent colours; the orange route line stays on the land only.
- A page with no photo or land stays plain paper and type. Do not add decoration to fill it.
He called out the look, not the places: the NEMA tile in that crop has a wrong photo and may be a private roof.

## Five picks (Rishith, 2026-12-21: "Build your picks")

- **Sun path (A17): 2.** Soften the upright navy-to-blue step at dawn and dusk.
- **Navigation bar (A18): 3.** Icon over label, grey pill on the selected tab. Discover, Plans, You.
- **Live workout (A19-live): 1.** The land fills the screen, turned with a finger; slide back along the route.
- **Workout history (A19-memory): 1.** Route on the land with photos pinned; history opens on the same land.
- **Lock Screen and Dynamic Island (A20): 1.** Distance beside the route on the land.
The Plans tab look (A15) is still open.

## Mario's decisions of 29 December 2026 (win over everything above)

- **Near first.** Home shows places within the drive you allow: 30 minutes, 1 hour or 2 hours. Near ones and well-known ones come
  first. How far is always the real way by road, from Apple Maps, never a guess from the straight line. Where too few are near, it
  looks one step farther and says so.
- **The look is "Sky":** white paper, black ink, one blue (#0063D9), and Apple's real Liquid Glass for the controls that float. No teal,
  no sea green, no navy, no orange, no frosted glass of our own. The rules are in `feel.md`.
- **The lettering "cursive" always stands at the top of Home**, and the app icon is its c in glass.
- **The days in a row are always shown**, as a number, also at 0, without a flame.
- **iPhone only.** The Apple Watch app is out; it is in git at `c6e533b`.
- **Paid from day one:** $9.99 a month, $49.99 a year, or $80 for life ($120 from April 1, 2027). The prices fill the whole screen
  after the first questions, and nothing opens until one is bought. There is no free version and no trial; only a friend you ask
  along opens that one plan free (`pricing.md`).
