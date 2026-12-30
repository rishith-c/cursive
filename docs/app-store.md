# Cursive on the App Store: the listing (draft, 2026-12-29)

Written from what the app does today. Nothing here promises a feature that is not built. The Apple Watch app is not in the
text yet, because it has not run on a real watch. The plans and prices are in
[pricing.md](pricing.md); no price belongs in the name, subtitle or pictures (2.3.7), and the text must say that the app is
paid (2.3.2). Limits are Apple's: name and subtitle 30 characters, keywords 100, description 4,000.

## Name
**Cursive**

"Cursive" was taken, so in the App Store the app is **Cursive: Views at Sunrise** (25), reserved on 2026-12-29. On the
phone it is still called Cursive.

## Subtitle (27 of 30)
**The view, at the right hour**

## Promotional text (170 at most; can change without a review)
Find the places near you worth the trip, see where the sun will be, and leave at the right time. Then record the walk,
run or ride, all on your phone.

## Description
Know which morning the view is worth waking up for.

Cursive is a paid app: yearly, monthly, or lifetime, paid once. A short demo shows how it works before you choose.

Cursive finds places near you with a view: peaks, lookouts, beaches and quiet spots most people drive past. Each one
comes with a real photo, or its land drawn from real heights, and the hour it looks best.

FIND A PLACE
- Search any peak, beach, lake or park by its name, anywhere in the world.
- Or ask in your own words: "above the clouds", "a peak for sunset", "somewhere to swim".
- Each place shows where the sun rises and sets over it. Drag along the sun path to see any hour of the day.
- What the sky will do at that hour, from Apple Weather, in one line.

IS THE TRAIL GOOD?
- One line answers it, with the best hours to go.
- Temperature as it feels, rain, wind and official warnings, by the hour and for ten days, from Apple Weather.
- The walk before you set off: how far, how steep, how long it takes, and the water to bring.

PLAN IT
- Pick the hour. Cursive works out when to leave and how long the walk in takes.
- One button opens the way there in Apple Maps or Google Maps. Add the plan to your calendar.

GO WITH FRIENDS
- Send a link. Friends join your plan free, and say in, maybe or can't.
- Every plan has its own group chat.

THE SKY, THE EVENING BEFORE
- Turn on "Sky alerts" for a place. When its forecast is good, a message comes the evening before:
  "East Peak, tomorrow 7:23 AM. Fog below, clear above. Leave by 5:55 AM."
- At most two messages in any seven days. A forecast is a chance, not a promise.

GO
- Start the outing when you get there. Cursive records the distance, time, pace, climb and your route, with the screen
  off.
- Or start a run, walk, hike or ride on its own: open, by distance or time, with intervals, or on a loop from where you
  stand.
- The Lock Screen and the Dynamic Island show the distance and time. Pause, resume and finish from there.
- If you stop to look at the view, it pauses by itself and goes on when you walk on.
- Heart rate from your Apple Watch, if you allow it. Finished outings can go to Apple Health as workouts.

REMEMBER IT
- Every outing on the land you crossed, in 3D, with the photos you took on the way.
- Splits, climbs, heart rate zones, and how this time compares with the last time you went there.
- A weekly goal, a streak that forgives a day or two off, and badges for real outings.
- A patch for each planned place you reach, with a card and a short film to share.

YOUR OUTINGS STAY ON YOUR PHONE
The routes, heart rate and photos of your outings are kept on your phone and are not sent to us. You sign in with Apple, Google or your email, and you can delete your account any time.

WHAT YOU PAY FOR
- Best mornings: the next 10 days ranked, near you or around any town you are traveling to.
- Trip watch: if the forecast turns bad for a trip you planned, a message says so, with a better time or place when there
  is one.
- Sky alerts for every place you want to watch, and the best three of each weekend.
- Everything above, with any number of plans and friends.

There is no free version; a friend you invite opens that one plan free.
Yearly and monthly renew by themselves until you cancel, at least a day before the period ends, in the app under You,
Settings, Membership, or in the iPhone's Settings > your name > Subscriptions. After that you keep Cursive until the last day you paid for.
Lifetime is paid once and never renews.

Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://gocursive.vercel.app/privacy.html

Photos in the pictures, from Wikimedia Commons, cropped: "Mt San Jacinto from North" by Wattewyl
(creativecommons.org/licenses/by/3.0), "San Gorgonio Mountain" by Doc Searls (creativecommons.org/licenses/by-sa/2.0),
"Pisgah Crater (25-10-2014)" by Member (creativecommons.org/licenses/by-sa/4.0), "Yosemite 20 bg 090404" by Jon Sullivan
(public domain).

## Keywords (95 of 100)
sunrise,sunset,viewpoint,hike,trail,peak,scenic,fog,above clouds,outdoors,walk,run,ride,lookout

Not used: "Strava", "AllTrails" or any other app's name (Apple rejects them), and words already in the name or subtitle.

## Review notes (for App Review)
- The way in: a language, once. Then three short screens: what Cursive is, with the demo and "Enter invite code"; what you would wake
  up for, in one tap; where you start, by "Use my location" or a typed town. Then the prices. No place is shown or opened before them.
  After paying, one page connects Apple Health and Apple Watch, if something is to connect; its "Continue" leads to iOS's own question
  about Health, where any answer goes on. Then the sign-in page, then Home. Whoever has not paid starts on the prices the next time.
- The prices: a page of their own, over the whole screen, titled "Join Cursive". Monthly and Yearly stand side by side, Lifetime under
  them across the page, chosen from the start and right over the button. Under the button stands what is charged and when, on the way
  in "Enter invite code", then Demo, Restore, Terms and Privacy, and Delete account for whoever is signed in. On the way in it has no cross and no Back, because nothing
  opens without a membership. Opened from inside the app, the same page has a round cross.
- The whole app needs an account, asked for after paying (Rishith's decision, 2026-12-24): Apple, Google, or a code sent to an email address; no
  passwords. Risk: 5.1.1(v) lets Apple reject a required sign-in when the main features do not need one, and it costs
  downloads. `Gate.needed` in `ios/Cursive/Screens/Door.swift` is the one switch to loosen it. App Review signs in with the account below.
- **Sign-in for App Review:** in the field "Or your email" type review@gocursive.vercel.app and tap Continue. This one address asks for a
  password instead of sending a code; the password is in App Store Connect's sign-in fields and nowhere in this repo. It is an ordinary
  account, made by hand in Supabase.
- Sign in with Apple is first on the sign-in page (4.8). Deleting an account made with it asks Apple for a fresh code and our server tells
  Apple to end Cursive's access (`leave-apple`, needs its three secrets).
- To try the chat: make a plan, tap "Invite friends", then "Share link". On a second device open the link, or tap
  "Enter invite code" on the first screen or under the prices, and answer "I'm in". The chat is on the plan, for both. Someone who was invited opens that plan
  without paying; the rest of the app needs a membership.
- User content (guideline 1.2): the name page has the Terms and says abuse is not allowed; slurs and threats are refused by
  the server; hold a message to report it or block its sender; friends have the same under "..."; reports reach us and
  are dealt with within 24 hours; the support address is on You > Settings > About.
- Account deletion (5.1.1): You > Settings > Account and security > Delete your account. It deletes everything on the server at once.
- Location is asked by iOS when "Use my location" is tapped on the way in, and precise location again when an
  outing starts, each with its reason.
- To see recording: tap "Start" at the foot of the screen, choose a sport, then "Start" again. Walk a few steps outside, or use a
  simulated location. Lock the phone to see the Live Activity with Pause, Resume and Finish. Finish needs a pause and two
  taps, so a pocket cannot end it.
- Background location is used only while an outing is being recorded, to keep recording with the screen off. The blue
  location indicator shows the whole time. It stops when the outing is finished.
- HealthKit: asked on one iOS page, and optional. Reads heart rate, resting heart rate and date of birth (to judge the heart rate),
  and past workouts with their route, walking, running and cycling distance and active energy, brought in only when the person
  asks. Writes each finished outing as a workout with its route, distance and, where a watch measured it, active energy. Nothing
  from Health is sent to us; it stays on the person's own iPhone, in its own backup and on the Apple Watch.
- Photos: read only, to show the photos taken during an outing on its route.
- Background audio: only the spoken cues during a workout, its steps, miles, turns and end (You > Settings > Spoken cues).
- Motion: steps and the barometer, for cadence and climb.
- Notifications are asked for once, after the first plan is made or a friend's plan is joined, or when a sky alert is
  turned on ("Sky alerts" on a place). Sky alerts are
  made on the phone from the forecast, with no push server.
  Background refresh reads a newer forecast while a place is watched, and new chat messages. A message comes only when the
  forecast is good, so there may be none during a review.
- Paying: no free version and no free trial. A membership is Monthly or Yearly, or Lifetime, a one-time purchase,
  which is chosen from the start. "See how it works" on the first screen, and "Demo" on the prices, play one made-up morning in 20 seconds and open nothing else. What is charged and when, and how to cancel, are on
  the purchase screen, with Restore and links to the Terms (Apple's standard licence) and Privacy. A member sees their plan
  and the next payment under You > Settings > Membership, and cancels from there on Apple's own page. Only Lifetime has
  a launch price: $80 until it becomes $120 on April 1, 2027, as planned in App Store Connect.
- Weather data: Apple Weather (WeatherKit). Its attribution is on You > Settings > About.
- Place data: OpenStreetMap, Apple Maps and Wikipedia; photos: Wikimedia Commons, each with its author and licence one tap away (the small "i" on it) and in the list under About. The land the
  app draws itself: elevation from AWS Terrain Tiles (open data), and in the United States aerial photos by the US Geological Survey
  (The National Map, public domain).

## The seven screenshots
The files are `docs/store/1.jpg` to `7.jpg`, and the same in `docs/store/6.3-inch/`, the size Apple requires. Both sets are in
App Store Connect (2026-12-29). Apple also asks for pictures of the Apple Watch app: there are none yet.
Made on 2026-12-29 from the real app on the largest iPhone (6.9 inch, 1320 x 2868) with live places, photos and forecasts, by
`CursiveUITests/StoreShots.swift`, then framed as `ios/scripts/store-shots.py` does it. One short line above each, in Manrope, ink
on paper. No device frame. The first two decide whether someone downloads.

| # | Line above it | What the screen shows |
|---|---|---|
| 1 | Know which morning is worth it | Home: the next good morning around Joshua Tree and the days around it |
| 2 | See the best hour before you go | That place, its best hour, the drive and the way there |
| 3 | Find your next place outdoors | Search: "half dome" |
| 4 | See the way up in 3D | The way up on Apple's 3D map, over the whole screen |
| 5 | Follow your way as you go | An outing on its way (sample) |
| 6 | Bring friends. They join free | A plan and who is coming (sample friends) |
| 7 | Badges for real outings | The badges (sample outings) |

## Privacy answers in App Store Connect
Collected, linked to the person, not used for tracking, for app functionality only: Email Address; Name; User ID; Emails or Text
Messages (the chat); Photos (a profile photo, optional); Other User Content (shared plans, friends, reports); Coarse Location (the home town in a
profile, optional); Physical Address ("Meet here first" in a shared plan, optional); Contacts (who is friends with whom, which Apple
counts as a social graph; the phone's address book is never read). The same nine are in `PrivacyInfo.xcprivacy`.
Precise location: sent for a search and not kept, so not "collected" under Apple's meaning.

## Submitting
Every step, in order, is in [APPSTORE.md](../APPSTORE.md).
