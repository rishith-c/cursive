# Cursive review, 20 December 2026

Reviewed build: commit `4ada9b5` (worktree `/Users/rishith/Developer/duo-app-review`), on a simulator made for this
review ("Cursive Review", iPhone 17 Pro, iOS 27.2, location set to San Francisco). Tested Sunday 20 December,
about 9:30 PM to 11:05 PM Pacific, as a new free user. Nothing was fixed; this file only reports.

How to read it: shots are in `shots/NN-name.jpg` (88, full size), crops in `crops/` (the number at the start of a crop is its
finding), contact sheets are `sheet-1.jpg` to `sheet-15.jpg` (6 phones each). Sizes are in points; the screen is 402 x 874 pt (1206 x 2622 px).

Two data states were used. "Real" means the app's own live data for San Francisco. "Fixture" means the debug flag
`-osmfixture` (three fixed peaks), used because the live peak search failed (finding 15). The friends line and the
Scout card were shown with the debug flags `-friends` and `-thursday`.

Each finding from severity 1 and 2 ends with its state in the builder's folder (`duo-app-ios`), found by reading and
searching only, not by running it. That folder moved during the review: `e054cfd` when first read, `a4bfb48` plus
uncommitted edits when last read at 10:56 PM, with a type-style pass under way across most screens. "Still there"
means the code that causes the finding had not changed at 10:56 PM.

## Build

- `xcodebuild build-for-testing`, scheme Cursive: succeeded. All three targets compile (Cursive, CursiveTests,
  CursiveUITests). The existing test suites were compiled, not run.
- Warnings worth fixing:
  - `ios/Cursive/Look/TerrainView.swift:350:53` call to a main-actor initializer from a nonisolated context (an error
    in Swift 6 mode).
  - `ios/Cursive/Look/PhotoFrostFade.swift:146` `nonisolated(unsafe)` is unnecessary.
  - `ios/CursiveTests/GlassTests.swift:50` code after `throw` never runs, so part of that test checks nothing.
  - App Intents metadata step: "no AppIntents.framework dependency", so there are no Siri or Shortcuts actions.

## 1. Screens

Counting rule: a screen is a full page or sheet the app shows. The code has 18 of its own and opens 6 system pages
(location prompt, contact picker, share sheet, calendar editor, Messages composer, Maps): 24 in all. Captured: 18 of
18 own and 5 of 6 system pages, in 88 shots. The Messages composer could not be shown. The table has one extra row
because the ask field is a state of Discover.

### In the code and captured (18 own screens, 5 system pages)

| Screen | Shots | States captured |
|---|---|---|
| First launch, location prompt | 01 | prompt over loading page |
| Discover | 02 to 12 | location denied, loading, top, scrolled, bottom, friends line, Scout card, daily limit reached, largest text |
| Filters | 13, 14 | all on, Beach off |
| Map | 15 | pins; a pin opens the place |
| Ask (field on Discover) | 16 to 18 | keyboard up, after the Go key, looking |
| Ask results | 19 to 24 | none fit, real results (locked), fixture results, bottom, largest text |
| Place | 25 to 33 | photo place, bottom, after outings, terrain only, viewpoint, largest text |
| Paywall | 34 to 37 | first Plan it, top, bottom, no photo |
| Privacy note | 38 | |
| Sky hour | 39 to 44 | default, early hour, late hour, a past day, 40 minutes later, largest text |
| Plan builder | 45 to 48 | default, friends and 2 cars, bottom, a past time |
| Contact picker (system) | 49 | two chosen |
| Who's in | 50 to 53, 82 | empty, two friends, one left out, Messages note, after Send |
| Share sheet (system) | 54, 75 | plan link, patch image |
| Ticket | 55 to 62, 66, 83, 84 | top, scrolled, bottom, 40 minutes later, largest text, relief after play, made through the app with two friends |
| Ride together seats | 63 | cut by the owner; still reachable at this commit |
| Add to Calendar (system) | 64 | |
| 3D explorer | 65, 86 to 88 | from the ticket, from a place, after drags |
| Tracking | 67 to 70, 76 | before start, running, paused, after a walk, reached again by Back |
| Summary | 71, 72 | zero distance, after a walk |
| Patch | 73, 74 | named, name hidden |
| Plans | 77, 78 | empty, after making plans (same) |
| You | 79, 80 | new user, after an outing |
| Directions (opens Maps) | 81 | |

Dark appearance: not supported. With the simulator set to dark the app draws the same light pages (shots 10, 30).
Largest text was captured for the five main screens only (Discover, results, place, sky hour, ticket).

### In the code but not reached

| Screen or state | Why |
|---|---|
| Messages composer | The simulator cannot send texts. From Who's in the app shows a note instead (shot 53). From "Message everyone" on the ticket the app crashed (finding 41, shot 85). |
| Saved list with places in it | Saving is Pro only in this build, and Pro cannot be bought on the simulator. |
| Any Pro state (terrain styles unlocked, "Look farther" results, Scout plans) | Same reason. |
| Paywall with prices loaded, purchase, trial reminder | StoreKit products never load under `simctl`. |
| "That time has passed" and "Not enough seats for everyone yet" messages | Did not appear in the walk (see finding 6 for the first). |
| Settings (from "Open Settings" on the denied state) | Leaves the app; the link is the standard Settings link in code. Not tapped. |
| Terms, "Report a problem", photo credit links | Open outside web pages; read from code, not tapped. |

### Named in the brief or the docs, absent at 4ada9b5

No screen exists for: onboarding or welcome, sign in, chat, bring list (only a "Bring along" row on the ticket), votes,
friends list, profile, settings, saved "From a Reel", plans list with countdown, trip film, friends map. The project
has one app target only, so there is no Live Activity, widget, Watch app or Siri action.

## 2. Findings

Count: 14 of severity 1, 20 of severity 2, 7 of severity 3. Numbers are in the order written; 41 was found last and
is severity 1.

### Severity 1: broken or embarrassing

**1. One plan shows two opposite verdicts, and one of them is for an hour already gone.**
Screens: results, place, sky hour, ticket. Crops: `crops/01a-ticket-header-poor.jpg`,
`crops/01b-ticket-body-good-sunday.jpg`, `crops/01c-results-good-chance.jpg`, `crops/01d-sky-all-days-poor.jpg`.
At 10:39 PM Sunday, for the same place: results and the place page say "Good chance of clouds below ... Sunday 3:00 PM"
(seven hours in the past); the sky screen rates Sunday, Monday and Tuesday all "poor sky"; the ticket header says
"Monday, Dec 21 · Poor sky chance" while a row lower on the same ticket says "Good chance of clouds below". Earlier
the same evening the header said "Fair sky chance" with the same "Good" row under it (shot 55). A ticket made the
normal way (ask, place, sky, builder with two friends, Who's in, Ticket) shows the same pair: `crops/01e-ticket-real-path-header.jpg`,
`crops/01f-ticket-real-path-body.jpg` (shots 83, 84).
Right: one verdict per place and time, computed for the planned hour, used by all four screens; never a past hour.
Check: a test builds a plan and asserts the verdict word and the hour are equal on results, place, sky and ticket, and
that the hour is later than now.
Builder folder: not re-run. Sky screen is being edited there; place and ticket verdict code differ by a few lines only.

**2. The Plans tab never shows a plan.**
Screen: Plans. Crop: `crops/02-plans-still-empty.jpg` (shot 78).
After making several plans the tab still reads "No plans yet ... your plan shows here with a countdown". Once you leave
the ticket there is no way back to it. In code `PlansHome` is a fixed empty state.
Right: the next plan with its countdown, opening its ticket.
Check: make a plan, relaunch, open Plans: the place name and a countdown are on screen and a tap opens the ticket.
Builder folder: still there (`PlansHome` still a fixed empty state).

**3. On the paywall the bottom bar prints over the price tiles.**
Screen: paywall at its opening position. Crops: `crops/03a-paywall-bar-over-tiles.jpg`,
`crops/03b-paywall-bar-over-tiles-no-photo.jpg`.
"Not now" sits on top of "Loading prices" in the Yearly tile and the main button covers the Monthly tile. Tiles span
y 721 to 831; the bar spans y 772 to 828.
Right: nothing readable under the bar at rest; the tiles end above it.
Check: at scroll offset 0, the bottom of the lowest content frame is at least 16 pt above the top of `actionBar`.
Builder folder: still there (`Paywall.swift`: type styles only changed).

**4. Discover's header is unreadable while loading and when location is off.**
Screens: Discover loading, Discover location denied. Crops: `crops/04a-discover-denied-navy-band.jpg`,
`crops/04b-discover-loading-navy-band.jpg`.
A flat navy band (#1D324D) replaces the photo, and "Near you", "San Francisco" and "Go Pro" stay dark ink (#1E2929):
contrast 1.15:1. The chips are almost invisible too. This is the first thing a new user sees.
Right: white paper with dark text until a photo arrives, as on the approved Discover.
Check: sampled contrast of those three labels is at least 4.5:1 in both states.
Builder folder: not re-checked (Discover top was rebuilt there in `e054cfd`).

**5. The keyboard's Go key adds a new line instead of searching.**
Screen: ask field. Crop: `crops/05-ask-go-key-adds-a-line.jpg` (shot 17).
Typing a wish and pressing the blue Go key (or Return) makes the field taller with an empty line. Only the small arrow
inside the field searches. Cause in code: the field is a multi-line `TextField(axis: .vertical)` with `onSubmit`.
Right: Go sends the wish.
Check: UI test types a wish, taps the keyboard's Go key, and the results page title appears within 2 s.
Builder folder: still there (`Look/Kit.swift` lines 334 and 338 at last read).

**6. A plan can be made for a time that has already passed.**
Screens: sky hour, plan builder, Who's in. Crops: `crops/06a-builder-past-time.jpg`, `crops/06b-whos-in-past-date.jpg`.
At about 10 PM Sunday I chose Sunday on the sky screen (7:20 AM, "No forecast for this hour"), tapped "Use this time"
and held "Make the plan". The plan was made ("Sunrise · Sunday, Dec 20") and it used up the free plan of the week.
Right: past days and hours cannot be chosen; the builder refuses with its "That time has passed" line.
Check: test sets now to 22:00, selects today 07:20, and asserts "Use this time" is disabled or the builder shows the
refusal and no plan is counted.
Builder folder: not re-run. Its sky screen only moves off today when today's best time has passed (line 177).

**7. "Alert me if the sky changes" does nothing.**
Screen: sky hour. Crop: `crops/07-sky-alert-switch.jpg`.
The switch turns on, no notification permission is asked, and nothing is scheduled. In code the switch only stores a
flag (`skyAlert`) that nothing else reads.
Right: turning it on asks for permission and schedules a real check, or the switch is removed until it works.
Check: with the switch on, `UNUserNotificationCenter` has permission requested and one pending request for the plan.
Builder folder: still there (the flag is read only in `SkyScreen.swift`).

**8. A patch and "Been here" are earned without going anywhere.**
Screens: summary, patch, place, You. Crops: `crops/08a-summary-zero-distance-patch.jpg`, `crops/08b-patch-earned.jpg`,
`crops/08c-place-been-here-3-times.jpg`.
"Start trip" then "Finish" 84 seconds later, at home 14 miles from the place, with 0.00 mi walked: the summary offers
"Collect your patch", the next page says "Patch earned · East Peak", the You tab lists East Peak under "Been there"
and the place page says "Been here 3 times".
Right: a visit counts only when the recording reaches the place (or a set distance from it); otherwise the summary
says the outing was not completed and offers no patch.
Check: finish a recording that never comes within 200 m of the place: no patch button, and `visits` stays 0.
Builder folder: still there (`Outing.swift`: type styles only changed).

**9. Bar buttons print straight over page text.**
Screens: place, ticket, plan builder. Crops: `crops/09a-place-directions-over-row.jpg`,
`crops/09b-ticket-go-over-row.jpg`, `crops/09c-ticket-bar-over-relief.jpg`, `crops/09d-builder-bar-over-cars.jpg`.
The floating bar has no backing, so its quiet word lands on whatever is under it: "Directions" on top of "Been here 3
times" at the place page's opening position; "Go" on top of "Bring along" on the ticket; the relief card and its two
round buttons under "Invite friends"; "4 seats" beside "Make the plan". The credit row under this bar was already
sent; this is the same fault on other rows and screens.
Right: content fades out or ends above the bar; at rest no text shares pixels with a bar label.
Check: on every screen with `actionBar`, at rest and while scrolling, no text frame intersects a bar button frame
unless a fade of at least 90 percent paper sits between them.
Builder folder: not re-checked (`Look/Kit.swift` changed there).

**10. The 3D explorer shows a postage stamp, and from the ticket it does not turn.**
Screen: 3D explorer. Crops: `crops/10a-explorer-tiny-tile.jpg`, `crops/10b-explorer-corners.jpg`,
`crops/10c-explorer-ticket-after-two-drags.jpg`, `crops/10d-explorer-place-turned.jpg`.
The model is a tile about 107 x 47 pt in the middle of a 402 x 874 pt screen, from the ticket and from a place page
alike. The sky is a dome whose round edge leaves beige corners on the screen. Opened from the ticket, the page says
"Drag to turn · pinch to zoom", but two scripted drags (180 pt sideways, 220 pt down) left the picture identical,
pixel for pixel, in two separate runs. Opened from a place page the same two drags turned the model (1 percent, then
34 percent of pixels changed), so the fault is in the ticket's use of it. Pinch was not tried (the script has no
two-finger gesture).
Right: the model fills at least half the screen width at opening, the background reaches every corner, and a drag
turns it wherever it is opened.
Check: opening frame: model bounding box is at least 200 pt wide; all four corner pixels match the sky; from the
ticket, a 180 pt drag changes at least 5 percent of pixels.
Builder folder: still there for the size and corners (`TerrainView.swift`: type styles only changed); the ticket's
call was not re-read.

**11. At the largest text size the five main screens break.**
Crops: `crops/11a-largest-text-discover-header.jpg`, `crops/11b-largest-text-ticket-times.jpg`,
`crops/11c-largest-text-place-bar.jpg`, `crops/11d-largest-text-sky.jpg`, `crops/11e-largest-text-ticket-titles.jpg`,
`crops/11f-largest-text-ticket-avatar.jpg`.
Discover: the city name wraps to "San / Fran / cisc / o" with "Go Pro" on top of it; the prompt is cut to "What
view..."; the tab bar reads "Di... Pl... You". Ticket: times wrap by letter ("6:0 / 0 A / M"); "Your plan" prints
over "East Peak"; the host's face reads "..."; the bar covers half a screen of text. Place: the two bar buttons stack
over the text. Sky: "East Peak · M...", "Poor chance...", "12... 3...", "Alert me if...".
Right: text wraps by word, bars grow and sit on a backing, nothing is cut to "...".
Check: at Accessibility XXXL no label on these five screens is truncated and no two text frames intersect.
Builder folder: not re-checked.

**12. One jump in location freezes the recorded distance.**
Screen: tracking. Crop: `crops/12-tracking-distance-frozen.jpg`.
With the simulator's location jumping from San Francisco to the trailhead and then walking 3 m/s for 70 s, the screen
stayed at "0.00 mi walked". With no jump the same walk recorded 0.11 mi (shot 70). The likely cause, from the code
(`Core/Tracking.swift:165`): a reading faster than 12 m/s from the last accepted point is dropped, but that point is
kept, so every later reading is measured from the old place. By the same code (not run), pressing "Start trip" in the
car would lose the walk and later add the whole drive as one step. The jump here was simulated; the exact moment of
the jump against the start was not controlled.
Right: after a rejected jump the recorder starts again from the new position.
Check: unit test: accept A, feed B 18 km away 1 s later, then 20 readings walking from B: distance within 5 percent
of the walked length.
Builder folder: still there (`Core/Tracking.swift` unchanged).

**13. After Finish there is no way home, and Back reopens the finished recording.**
Screens: patch, summary, tracking. Crop: `crops/13-back-from-summary-to-tracking.jpg` (shot 76).
The patch page and the summary have no Done. Back from the summary shows Tracking again with "Resume" and "Finish"
live for the outing that was just finished. Reaching Discover takes five Backs (patch, summary, tracking, ticket,
Who's in).
Right: one Done on the summary and the patch that returns to Discover or the You tab; a finished outing cannot be
resumed.
Check: from the patch, one tap reaches a tab root; after Finish no screen offers Resume.
Builder folder: still there (`Outing.swift`: type styles only changed).

**41. "Message everyone" on the ticket crashes the app when the device cannot send texts.**
Screen: ticket with friends. Crops: `crops/41a-ticket-message-everyone.jpg`, `crops/41b-home-screen-after-crash.jpg`
(shots 84, 85).
On the simulator, tapping "Message everyone" closed the app. Crash report `Cursive-2026-12-20-225040.ips`: SIGABRT,
"Abort trap: 6", in `swift_dynamicCast` under `UIKitPlatformViewHost.init`, while SwiftUI built the Messages composer.
Who's in checks `MFMessageComposeViewController.canSendText()` first and shows a note; the ticket
(`Screens/PlanView.swift:71`) opens the composer without that check. A real iPhone with Messages should not hit this;
an iPad or a phone with Messages restricted would. Not tested on a phone.
Right: the same check as Who's in, falling back to the share sheet.
Check: with `canSendText()` false, tapping "Message everyone" shows the share sheet and the app stays in front.
Builder folder: still there (`PlanView.swift:63`, no `canSendText` in that file).

### Severity 2: clearly worse than the approved picture or the docs

**14. Free limits contradict `docs/pricing.md`, and Today's gem gets a lock.**
Screens: Discover, results, place, paywall. Crops: `crops/14a-todays-gem-locked.jpg`, `crops/14b-results-locked.jpg`.
After three places in a day every other card, Today's gem included, carries a "Pro" lock and opens the paywall with no
warning before the limit. The bookmark opens the paywall too. `pricing.md` says Discover, asking and place pages are
free with no daily limit; the paywall's three lines ("Free shows 3 a day", "Farther and rarer") are not its Pro list.
A locked pin on the map still opened the place page, so the lock is also inconsistent.
Right: owner to confirm which is current; then one list in the doc, the paywall and the gates.
Check: the paywall's feature list equals the Pro list in `pricing.md`; a free user can open a fourth place.
Builder folder: still there (`Engine/Hidden.swift` unchanged; `Paywall.swift`: type styles only changed).

**15. The headline wish returns nothing when the map source is down.**
Screen: ask results. Crop: `crops/15-ask-none-fit.jpg` (shot 19).
"A peak above the clouds for sunrise" and the "Above the clouds" chip gave "None fit yet". The app's own debug dump
showed both Overpass servers failing (connection refused; "runtime error: open64"). The page does say OpenStreetMap
could not be reached, but offers no retry, and "Look farther" opens the paywall. A later "sunset view" ask returned
three viewpoints, so only peak data was missing. The same page is drawn 9 pt narrower than the others, with white
stripes down both edges (paper from x 9 to x 393; text margin 33 pt, not 24).
Right: a retry button, a cached or bundled answer for the sample wishes, and the page at full width.
Check: with the network off, each chip on Discover still returns at least one place or a page with a working retry;
page background reaches x 0 and x 402.
Builder folder: not re-run (`AskResults.swift` changed by 4 lines).

**16. The paywall cannot finish loading and has no failure state.**
Screen: paywall. Crops: `crops/16a-paywall-scrolled.jpg`, `crops/16b-paywall-no-photo-top.jpg`.
Prices stay "—" with "Loading prices" and the main button stays "Loading..." for as long as the sheet is open (on the
simulator the store has no products, which is expected; the missing timeout and message are not). "7 days free" is
shown before any product is known. After a failed Restore, "Nothing could be restored." stays on every later opening.
Scrolled, the title "Cursive Pro" slides under the close button. Opened from the You tab or "Look farther" the top is a
flat navy block with no photo.
Right: after a few seconds, a plain line and a retry; trial text only from a loaded product; errors cleared on open.
Check: with no products, within 10 s the button reads something other than "Loading..." and a retry exists;
`store.problem` is nil each time the sheet opens.
Builder folder: still there (`Store.swift` unchanged; `Paywall.swift`: type styles only changed).

**17. Five of the eight Discover cards are grey relief tiles, and their place pages are nearly empty.**
Screens: Discover, place. Crops: `crops/17a-feed-terrain-cards.jpg`, `crops/17b-place-terrain-empty.jpg`.
Hibernia Beach, Lover's Lane Trail, Buena Vista Park Summit, Napier Lane and Mount Sutro Forest have no photograph,
only a blue-grey terrain tile (the house rule is real photographs only). Their place page has a generic heading
("Beach in San Francisco"), one row and a credit line: no verdict, no reason to go. The terrain tile as second card
was already sent; this is the count and the page behind it.
Right: only places with a real photo are in the feed, each with one honest sentence.
Check: every card in the first 8 has a photo with a licence in its credit; no feed card uses the terrain renderer.
Builder folder: not re-run (`GemFinder.swift` changed by 18 lines).

**18. Several feed places are not what the card says.**
Screens: Discover, map. Crop: `crops/18-map-pins.jpg`.
"Hibernia Beach" is labelled Beach and sits on a street corner in the Castro; "Napier Lane" is a residential lane;
"NEMA Sky Terrace" is the roof of a private apartment building and is shown with a Golden Gate Bridge photo.
Right: kinds checked against the map tags (a beach touches water), private places removed, photos matched to places.
Check: a data test rejects kind Beach more than 200 m from a coastline or lake, and any place tagged private.
Builder folder: not re-run.

**19. Results do not match the approved results screen.**
Screen: results. Crop: `crops/19-results-cards.jpg` (shot 21).
Approved: a compact list with thumbnails, the line "Near San Francisco · Saturday morning", a filled "Open top pick"
and a quiet Filters. Built: two tall photo cards with a grey fog across the lower half, a pale panel under each, no
bar at all, the line "2 places within 16 mi", and the sentence "Come visit East Peak in Mill Valley, CA." The second
card's sentence starts at x 28 while the first starts at x 64.
Right: as drawn in `white-base-approved.jpg`.
Check: results show at least 3 rows above the fold at default size, one filled button, and all sentences share one
left edge.
Builder folder: not re-run.

**20. The place page has a row that is a placeholder, and it closes when pulled down.**
Screen: place. Crop: `crops/20-place-rows.jpg`.
"14 mi away / Drive time and parking come with the plan" promises facts instead of giving them. There is no trail or
parking row, no faces of friends, no flag button. Headings on other places are generic ("Viewpoint in San Francisco").
Pulling the page down a little dismisses it instead of stretching the photo.
Right: drive time and parking shown here, as on the approved place page; a pull stretches the photo.
Check: place page shows a drive time in minutes; a 120 pt downward drag leaves the page on screen.
Builder folder: not re-run.

**21. Sky hour: a past day can be chosen, the photo is washed flat, and two approved lines are missing.**
Screen: sky hour. Crops: `crops/21a-sky-past-day-navy.jpg`, `crops/21b-sky-late-wash.jpg`.
Beyond what was already sent: Sunday (over) can be selected and shows "No forecast for this hour"; at 7:15 AM the
whole photo is a flat navy and at 4:40 PM a flat orange, so the place cannot be seen; for a wish whose own
place page says "face east at sunrise" the screen first opened at 3:00 PM; there are no verdict words under the days and no "good window" line, both on the approved
picture.
Right: days start at today's remaining hours; the colour grade keeps the photo visible; verdict words and the window
line as drawn.
Check: no selectable day ends before now; mean photo contrast after grading stays above half of the ungraded value.
Builder folder: being edited there; not re-run.

**22. Plan builder: no photo, the title slides under Back, and "Meet here first" names no place.**
Screen: plan builder. Crops: `crops/22a-builder-title-under-back.jpg`, `crops/22b-builder-flat-hero.jpg`.
The top third is a flat blue gradient where the place photo should be. Scrolled, "East Peak" passes under the Back
button and reads "F st Peak". "Meet here first" does not say where "here" is. (Cars and seats: see already sent.)
Right: the place photo at the top, the title fading before it reaches Back, the meeting place named.
Check: scrolled by 130 pt, the title frame does not intersect the Back button frame.
Builder folder: not re-run (`PlanBuilder.swift` changed by 17 lines).

**23. Who's in is far from the approved picture and its link is not an invite.**
Screen: Who's in. Crop: `crops/23-whos-in-messages-note.jpg`.
Approved: a list of friends with photos, "2 selected", "Copy link" and "Send in Messages". Built: initials in
circles, two quiet words, a flat blue top. "Share link" shares the text "Clouds below at East Peak, Monday, Dec 21.
Leaving 1:41 PM. In or out?" with an Apple Maps address, so a friend cannot answer in or out. The note "Messages is
not available on this device. On an iPhone this opens Messages..." is written for a developer.
Right: as drawn; the shared link opens the plan.
Check: the shared item contains a Cursive link that opens the ticket; no string mentions "this device".
Builder folder: not re-run.

**24. White titles on pale blue cannot be read; scrolled titles sit on blurred text.**
Screens: ticket, tracking, summary. Crops: `crops/24a-nav-title-your-plan.jpg`, `crops/24b-nav-title-tracking.jpg`,
`crops/24c-nav-title-over-text.jpg`.
"Your plan", "Tracking" and "Outing summary" are white on #9AC4F2: contrast 1.8:1. When the ticket is scrolled the
title "East Peak" is drawn over half-blurred rows of the page.
Right: ink titles, or none; a clean strip behind a pinned title.
Check: sampled contrast of each title is at least 4.5:1; no page text is legible within 8 pt of the pinned title.
Builder folder: not re-checked.

**25. Tracking reads like a debug page.**
Screen: tracking. Crop: `crops/25-tracking-numbers.jpg`.
The big number is a countdown "16:44:48 To clouds below" (hours, minutes and seconds to an event the next
afternoon). Height is "– ft". The note is cut: "No walking route from the road; the walk is reco...". More than half
the page is empty: no map, no route line, no next turn. Starting asks for no motion or notification permission; in code the
barometer is used only if motion access was already granted, otherwise climb comes from GPS height.
Right: the route line and the next turn are the page (the brief's "route loop"), numbers readable at a glance, the
note on two lines.
Check: no label on the page is truncated; a recording of 200 m shows a visible line of at least 100 pt.
Builder folder: still there (`Outing.swift`: type styles only changed).

**26. The summary has no picture of the outing and says one thing twice.**
Screen: summary. Crop: `crops/26-summary-after-walk.jpg`.
After a recorded 0.11 mi walk the page shows two numbers and nothing else: no route, no photo, no share. "Climb not
measured" is followed by "No height was measured on this outing."
Right: the recorded line on the terrain, the key numbers, one sentence about the climb.
Check: with at least 2 recorded points the summary draws the route; the page has no two lines with the same meaning.
Builder folder: still there.

**27. The You tab is nearly empty and names a control that was cut.**
Screen: You. Crop: `crops/27-you-tab.jpg`.
Only Saved, Been there, Terrain style and Sounds. No account, restore purchases, privacy, units or delete. "Quiet
clicks on the dial and buttons" refers to the dial, which was cut. Three heading sizes on one page (34, 28, 24).
The Been-there card hides its photo under a grey fog. The style chips run off the right edge with no hint to scroll.
Right: a real You page (profile, patches, settings) with one heading size.
Check: page contains Restore and Privacy; no string contains "dial"; heading sizes used: at most 2.
Builder folder: not re-run.

**28. The map is the stock Apple map with grey blobs.**
Screen: map. Crop: `crops/18-map-pins.jpg` (shot 15).
Flat default map style with "Maps" and "Legal" marks, terrain-tile pins that read as grey blobs, three pins stacked
near the Castro, no title, and the tab bar still says Discover.
Right: a styled map in the app's colours with photo pins that do not overlap.
Check: no two pin frames intersect at the opening zoom; every pin shows a photo.
Builder folder: not re-run.

**29. Filters is a stock glass sheet, and an active filter leaves no sign.**
Screen: Filters. Crop: `crops/29-filters-sheet.jpg`.
The page and the tab bar show through the sheet. Rows report 26 pt high in the accessibility tree (hit area not
measured). With Beach off, the choice survives a relaunch
and nothing on Discover says a filter is on.
Right: an opaque paper sheet with 44 pt rows; "Filters" shows a count when any is off.
Check: sheet background alpha is 1; each row's tappable height is at least 44 pt; with one kind off the Discover label reads "Filters 1".
Builder folder: not re-run.

**30. Credit lines run off the right edge.**
Screen: place. Crops: `crops/30a-credit-runs-off-screen.jpg`, `crops/30b-place-credit-row.jpg`.
"Elevation: Terrain Tiles (Mapzen, AWS Open Data; USGS, NAS" is cut by the screen edge (the line is 503 pt wide on a
402 pt screen). On photo places the row ends "· © O".
Right: the credit wraps to a second line.
Check: every credit text frame ends at or before x 378.
Builder folder: not re-run (`PlaceView.swift` changed by 4 lines).

**31. The ticket's relief blanks when played and its steps say nothing specific.**
Screen: ticket. Crop: `crops/31-ticket-relief-blank.jpg` (shot 66).
Tapping play empties the card to beige (seen 2 s after the tap), then a still picture is back: frames at 15 s and
30 s are identical and the frame at 7 s differs from them by 0.7 percent of pixels. Nothing was captured between 2 s
and 7 s, so a short fly-through in that gap cannot be ruled out. The relief is close to white on white. Steps are generic: "Find parking near the start", "Find your
spot and face the light"; there is no walk step. "Water, A warm layer" has a stray capital.
Right: play runs the fly-through without a blank frame; steps name the car park and the walk.
Check: no captured frame during play is a flat colour; step text contains a place or a distance.
Builder folder: not re-run.

**32. The search arrow is a small target; three other controls report small frames.**
Screens: Discover, ask. Crop: `crops/32-header-small-controls.jpg`.
The arrow that sends a wish reports a 16 x 13 pt frame, and a tap 18 pt left and 16 pt above its centre did not send
the wish (it is the only way to search, see finding 5). In the accessibility tree "Go Pro" is 48 x 18 pt, "Map" is
43 x 56 pt and Filters rows are 26 pt high; a tap 12 pt above "Go Pro" still opened the paywall, so its hit area is
larger than its frame, and the other two were not probed.
Right: the arrow's tappable area is at least 44 x 44 pt; accessibility frames match hit areas.
Check: a tap anywhere within 22 pt of the arrow's centre sends the wish.
Builder folder: "Go Pro" is gone from the Discover header there; the arrow was not re-checked.

**33. "Join" on the friends line does nothing.**
Screen: Discover with `-friends`. Crop: `crops/33-discover-join.jpg` (shot 08).
Tapping Join left the page unchanged. In code it opens the place only when a card in your own feed has the same name,
and is silent otherwise. At this commit the line itself appears only with the debug flag.
Right: Join opens that friend's plan.
Check: UI test taps Join and a ticket or place page appears.
Builder folder: still there (`Discover.swift` `join`).

### Severity 3: polish

**34. Patch page.** Crop: `crops/34-patch-hidden-name.jpg`. With "Hide place name" on, the patch says "A HIDDEN GEM"
but the page still prints "East Peak · Dec 20, 2026" above it. "Share to Stories" is centred on a left-aligned page
and opens the plain share sheet. Check: the subtitle hides the name when the switch is on; the button's left edge is
at x 24.

**35. The tab bar rides above the keyboard.** Crop: `crops/35-ask-tab-pill-over-keyboard.jpg`. While typing a wish
the Discover / Plans / You pill floats over Today's gem. Check: the tab bar is hidden while the keyboard is up.

**36. Hold buttons give no clue until you fail.** Crop: `crops/36-hold-button-after-a-tap.jpg`. "Make the plan" and "Start trip" need a 0.6 s hold. A normal tap
showed nothing in a screenshot 2 s later (the code swaps the label to "Hold to confirm" for a moment). Check: the
resting label or a progress ring tells you to hold.

**37. Wording.** Crop: `crops/37-ask-prompt-and-chips.jpg`. "What view do you want?" (gems.md: "What do you want to see?"); "Come visit East Peak in Mill
Valley, CA."; "2 places within 16 mi"; chips ask no follow-up question; no microphone. Check: strings match gems.md.

**38. Loading states are blank boxes.** Crop: `crops/38-ask-looking-boxes.jpg` (shot 18; Discover loading is shot
03). While looking, results show two empty beige rounded boxes under "Looking..."; Discover loading shows grey boxes.
They read as placeholders. Check: loading shows the wish and a quiet progress line, no empty cards.

**39. The Scout card rests under the tab bar** (crop: `crops/39-scout-card-under-tab-bar.jpg`) on Discover's opening position with `-thursday` (shot 09 shows it
clear after a scroll; shot 08 shows it under the bar). Check: at rest no card is split by the tab bar.

**40. Location label is centred** (crop: `crops/40-location-label-centred.jpg`) in the Discover header; the approved picture has it at the left. (Header rebuilt in
the builder's folder; not re-checked.)

## 3. Already sent today: confirmed at 4ada9b5

| Item | Still shows at 4ada9b5 | Evidence | Builder folder now |
|---|---|---|---|
| Discover top: rock photo under milky fog, outlined chips, Filters and Map at left, Pro in header, same photo twice | Yes. Chip text contrast measures 3.71:1. | `crops/s1-sent-discover-top.jpg`, shot 04 | Top rebuilt in `e054cfd`; "Go Pro" removed; not re-run |
| Today's gem card: flat grey fog, no kind line, terrain tile as second card | Yes ("Good sky tomorrow · 1.3 mi", no kind) | same crop, shots 04, 05 | not re-run |
| Sky screen: place line dark on dark | Yes. 2.66:1 at 7:15 AM | `crops/s2-sent-sky.jpg` | being edited |
| Sky screen: grey page; 6 AM to 3 PM labels against a later time; hour bars; switch looks off | Yes. 4:40 PM is selectable while the right-hand label reads 3 PM (`crops/21b-sky-late-wash.jpg`) | shots 39 to 41 | being edited |
| Small grey "Add" circle on Who's coming | Yes, on the builder and on Who's in | `crops/s3-sent-add-circle.jpg` | not re-run |
| Photo credit row under the Directions / Plan it bar | Yes | `crops/s4-sent-credit-under-bar.jpg` | not re-run |
| Ride together seats screen | Yes, reached from "Seats" on the ticket | `crops/s5-sent-ride-together.jpg`, shot 63 | Screen, button and `-screen seats` removed in `7c778a6` |

Leftovers of the seats feature that are still in the builder's folder: the line "1 of 4 seats in 1 car" on the ticket
(`PlanView.swift:45`, `crops/s6-sent-seats-line-on-ticket.jpg`), and on the plan builder the "Cars" section with chips
1 to 4, "4 seats" and "Not enough seats for everyone yet." (`PlanBuilder.swift:48` to `53`, shot 46).

## 4. Seen in code only (no screenshot proves these)

- The patch's place name is drawn with the system font, heavy, upper case and tracked (`Screens/Outing.swift`,
  `Patch`); house rule is Manrope and Inter only, and no tracked capitals.
- The story card credit is set at 8 pt (`StoryCard`).
- `Friends` returns nobody without the `-friends` flag, so the friends line cannot appear for a real user.
- No use of ActivityKit, WidgetKit or App Intents anywhere in the app target.

## 5. Not checked

- A real phone: GPS, barometer, motion permission, background recording, haptics, sounds, Messages, Instagram Stories.
- StoreKit: prices, purchase, trial, restore with an account (the Restore tap opened Apple's sign-in dialog; nothing
  was entered).
- WeatherKit (it fails in a debug build; the app fell back to Open-Meteo, as its own dump reports).
- The existing unit and UI test suites were compiled but not run.
- Largest text on screens other than the five main ones; dark appearance beyond confirming it is ignored.
- Pinch to zoom in the 3D explorer; hit areas other than the two probed in finding 32.
- "Send" on Who's in with friends chosen only shows the Messages note on the simulator (shot 82); sending was not
  tested. "Change" on the builder returns to the sky screen (works).
- Real ask results for peaks (Overpass was down); results with three unlocked cards.
- Outside links (Terms, "Report a problem", photo credits, Open Settings): destinations read from code, not opened.
- The builder's folder was searched and read only. Nothing there was built or run, so every "not re-run" above is
  open.
- Motion: no screen recording was made, so transitions, the route fly-through and timing were not judged.
- iPhone 17e and 18 Pro Max sizes (those simulators belong to the builder).

## Notes for whoever runs this again

- This folder was committed once while the review was still running (`bfecf1c`, 13 / 20 / 7 findings). Since then:
  finding 41 and shots 82 to 88 were added, findings 1, 10, 25, 29, 31 and 32 were reworded, `sheet-14.jpg` changed,
  `sheet-15.jpg` is new, and every crop was renamed so its number is its finding (the words after the number are
  the same as before, so an old path can be matched by its words).
- My running notes and the first set of crops were moved out of this folder to
  `/private/tmp/claude-501/s/315555025549/scratchpad/cursive-review/` (`notes-raw.md`, `crops-old-*`); nothing here
  depends on them.
- A test driver was added in the review copy only: `ios/CursiveUITests/ReviewWalker.swift` in
  `/Users/rishith/Developer/duo-app-review` (untracked, not committed). It reads a script of taps and writes
  screenshots and accessibility dumps.
- The simulator "Cursive Review" (UDID `DCDA01E8-34A1-4D7C-A06C-3A2CC418D98B`) was created for this review and is
  left booted, in light appearance, default text size, location San Francisco.
