# Cursive on the App Store: the listing (draft, 2026-12-21)

Written from what the app does today on branch `pro` (gems merged at 7db706c, sky alerts and weekend picks in). Nothing
here promises a feature that is not built. Free and Pro are the limits in `FreeTier` (ios/Cursive/Engine/Store.swift):
change both together. Limits are Apple's: name and subtitle 30 characters, keywords 100, description 4,000.

## Name
**Cursive**

The name must be free on the App Store. If it is taken, "Cursive: Views at Sunrise" (25) is the fallback. Only the
owner can reserve it in App Store Connect.

## Subtitle (27 of 30)
**The view, at the right hour**

## Promotional text (170 at most; can change without a review)
Find the places near you worth the trip, see where the sun will be, and leave at the right time. Then record the walk,
run or ride, all on your phone.

## Description
Know which morning the view is worth waking up for.

Cursive finds places near you with a view: peaks, lookouts, beaches and quiet spots most people drive past. Each one
comes with a real photo and the hour it looks best.

FIND A PLACE
- Places near you, with real photos and their authors.
- Ask in your own words: "above the clouds", "a peak for sunset", "somewhere to swim".
- Each place shows where the sun rises and sets over it. Drag along the sun path to see any hour of the day.
- The sky for that hour, from Apple Weather: low cloud, high cloud, rain and wind.

PLAN IT
- Pick the hour. Cursive works out when to leave and how long the walk in takes.
- Add it to your calendar.
- If the forecast for your plan turns bad, its page says so.

GO WITH FRIENDS
- Send a link. Friends say in, maybe or can't.
- Every plan has its own group chat, for who drives and who brings coffee.
- Add friends by username.

THE SKY, THE EVENING BEFORE
- Turn on "Tell me when the sky is good" for a place. When its forecast is good, a message comes the evening before:
  "East Peak, tomorrow 7:23 AM. Fog below, clear above. Leave by 5:55 AM."
- High places wait for fog below the summit. The others wait for a sunrise or sunset with some cloud to catch the light.
- At most two messages in any seven days. A forecast is a chance, not a promise: open the message and the plan is checked
  against the newest one.
- On Thursday evening, up to three places with a good sky that weekend.

GO
- Start the outing when you get there. Cursive records the distance, time, pace, climb and your route, with the screen
  off.
- The Lock Screen and the Dynamic Island show the distance and time. Pause, resume and finish from there.
- If you stop to look at the view, it pauses by itself and goes on when you walk on.
- Heart rate from your Apple Watch, if you allow it. Finished outings can go to Apple Health as workouts.

REMEMBER IT
- Every outing on the land you crossed, in 3D, with the photos you took on the way.
- Splits, climbs, and how this time compares with the last time you went there.
- A patch for each place you reach, and a card to share.

YOUR OUTINGS STAY ON YOUR PHONE
Your routes, heart rate and photos are kept on your phone and are not sent to us. You need a name only to plan with
friends, and you can delete it any time.

CURSIVE PRO
- Best mornings: the next 10 days ranked, near you or around any town you are travelling to.
- Trip watch: if the forecast turns bad for a trip you planned, a message says so, with a better time or place when there
  is one.
- Sky alerts for every place you want to watch.
- All three weekend picks, every Thursday evening.
- Also: unlimited plans, the light all day at every place, films without our name and every land style.
Free: the best of the coming mornings, sky alerts for one place, the first weekend pick and one plan a week with any
number of friends. Joining a plan and its chat are always free.
7 days free, then monthly or yearly. Cancel any time in Settings at least a day before the trial ends.

Terms: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
Privacy: https://gocursive.vercel.app/privacy.html

## Keywords (95 of 100)
sunrise,sunset,viewpoint,hike,trail,peak,scenic,fog,above clouds,outdoors,walk,run,ride,lookout

Not used: "Strava", "AllTrails" or any other app's name (Apple rejects them), and words already in the name or subtitle.

## Review notes (for App Review)
- The whole app needs an account (Rishith's decision, 2026-12-24): Apple, Google, or a six-digit code sent to an email address; no
  passwords. Risk: 5.1.1(v) lets Apple reject a required sign-in when the main features do not need one, and it costs
  downloads. `Gate.needed` in `ios/Cursive/Screens/Door.swift` is the one switch to loosen it. App Review signs in with the account below.
- **Sign-in for App Review:** under "Or use your email" type review@gocursive.vercel.app and tap Continue. This one address asks for a
  password instead of sending a code; the password is in App Store Connect's sign-in fields and nowhere in this repo. It is an ordinary
  account, made by hand in Supabase.
- Sign in with Apple is first on the sign-in page (4.8). Deleting an account made with it asks Apple for a fresh code and our server tells
  Apple to end Cursive's access (`leave-apple`, needs its three secrets).
- To try the chat: make a plan, tap "Invite friends", then "Share link". On a second device open the link, or tap Plans >
  "Join with a code", and answer "I'm in". The chat is on the plan, for both.
- User content (guideline 1.2): the name page has the Terms and says abuse is not allowed; slurs and threats are refused by
  the server; hold a message to report it or block its sender; friends have the same under "..."; reports reach us and
  are dealt with within 24 hours; the support address is on You > About.
- Account deletion (5.1.1): You > your name > Account and security > Delete your account. It deletes everything on the server at once.
- Location is asked by iOS the first time Discover looks for places near you, and precise location again when an
  outing starts, each with its reason.
- To see recording: open any place, tap "Plan it", then "Start" on the plan. Walk a few steps outside, or use a
  simulated location. Lock the phone to see the Live Activity with Pause, Resume and Finish. Finish needs a pause and two
  taps, so a pocket cannot end it.
- Background location is used only while an outing is being recorded, to keep recording with the screen off. The blue
  location indicator shows the whole time. It stops when the outing is finished.
- HealthKit: reads heart rate during an outing; writes finished outings as workouts with their route. Only after the
  person allows it. Nothing from Health leaves the phone.
- Photos: read only, to show the photos taken during an outing on its route.
- Motion: steps and the barometer, for cadence and climb.
- Notifications are asked for when a sky alert is turned on ("Tell me when the sky is good" on a place), or when a free
  trial starts, for the reminder before it ends. Sky alerts are made on the phone from the forecast, with no push server.
  Background refresh reads a newer forecast while a place is watched, and new chat messages. A message comes only when the
  forecast is good, so there may be none during a review.
- Subscriptions: "Cursive Pro" monthly and yearly with a 7-day free trial. The price, the trial and how to cancel are on
  the purchase screen, with links to the Terms (Apple's standard licence) and Privacy.
- Weather data: Apple Weather (WeatherKit). Its attribution is on You > About.
- Place data: OpenStreetMap and Apple Maps; photos: Wikimedia Commons, each with its author and licence on screen.

## The seven screenshots
The finished files are `docs/store/1.jpg` to `7.jpg`.
Made from the real app on the largest iPhone (6.9 inch, 1320 x 2868) with live places, photos and forecasts, by
`CursiveUITests/StoreShots.swift` and `LockScreenUITests`, then framed by `ios/scripts/store-shots.py`. One short line above
each, in Manrope, ink on paper. No device frame. The first two decide whether someone downloads.

| # | Line above it | What the screen shows |
|---|---|---|
| 1 | Know which morning is worth it | The first run's reveal: Mount Tamalpais at its next sunrise, and when to leave |
| 2 | The next 10 days, ranked for you | Best mornings near San Francisco (Pro) |
| 3 | Ask for the view you want | "A peak for sunset", asked in words |
| 4 | See where the sun will be | A place's land in the light of the coming day |
| 5 | Plan it together in one group chat | The chat of a plan (sample friends) |
| 6 | Your walk, with the screen off | The simulator's real Lock Screen during a sample outing |
| 7 | Every outing on the land you crossed | A finished sample outing on its 3D land |

## Privacy answers in App Store Connect
Collected, linked to the person, not used for tracking, for app functionality only: Email Address; Name; User ID; Emails or Text
Messages (the chat); Photos (a profile photo, optional); Other User Content (shared plans, friends, reports). The same six are in `PrivacyInfo.xcprivacy`.
Precise location: sent for a search and not kept, so not "collected" under Apple's meaning.

## Submitting, in order
On App Store Connect, by the owner of the developer account:
1. **Business:** Paid Apps agreement accepted, bank and tax filled in, status Active. Subscriptions do not sell before that.
2. **Developer site, Identifiers:** `app.cursive` with HealthKit, WeatherKit (Capabilities and App Services) and Sign in with Apple;
   `app.cursive.widgets` with nothing extra.
3. **App:** iOS, bundle `app.cursive`, SKU `cursive`, category Travel, second Health & Fitness. Support address
   https://gocursive.vercel.app/support.html, privacy address https://gocursive.vercel.app/privacy.html.
4. **Subscriptions:** group "Cursive Pro"; `app.cursive.pro.monthly` $4.99 and `app.cursive.pro.yearly` $29.99, each with a 7-day
   free introductory offer, a name, a description and a picture of the Pro page for review. On the version page, add both under
   "In-App Purchases and Subscriptions": the first ones must go in with the app.
5. **Texts, pictures, App Privacy, age rating:** from this file. Say yes to chat and user content in the age questions.
6. **Sign-in for review:** review@gocursive.vercel.app and its password, and the review notes above.
7. **Build:** Xcode, Settings, Accounts: the developer account. Target Cursive and the widgets, Signing: that team. Any iOS Device, Product,
   Archive, Distribute App, App Store Connect. `ios/Config/Backend.xcconfig` must be on that Mac (it is not in git).
8. **Supabase:** Apple provider on, client IDs `app.cursive,app.cursive.prototype`. For deletions: a Sign in with Apple key from the
   developer site, saved as the secrets APPLE_TEAM_ID, APPLE_KEY_ID and APPLE_KEY of the Edge Functions.
9. **Google:** Google Cloud, Audience: publish, or only test accounts can use Google.
10. **TestFlight on a real iPhone, before Submit:** all three ways in, buy and restore Pro in the sandbox, the forecast, a real walk
    with the screen locked, a chat between two phones, delete the account.
