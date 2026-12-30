# Tech stack (2026-12-29)

The whole build, one page. "Built" was read in the code today, on branch `mario/search-and-photos`; part of it is not
committed yet. "Not made" means what it says.
Rule: the fewest parts that fully do the job. No server we run ourselves, nothing paid for maps, search or AI.

## The phone app
| Job | Choice | State |
|---|---|---|
| Language, UI | Swift 6, SwiftUI, Observation. No outside packages. Xcode 27 builds it | built |
| iOS target | 26.0, iPhone only. What only iOS 27 has is used where it is there | built |
| Local data | SwiftData for places and outings. Plans, the last places near you and the waiting messages are small files on the phone | built |
| Maps | MapKit. Apple's satellite map on real heights turns, tilts and pinches (`Look/World.swift`, `Look/WorldPage.swift`): start, live, route, walk, splits, summary, compare, You. The drive and the map of places use the same pictures. The page where a workout is set up shows quiet streets (`Look/WayMap.swift`) | built |
| Directions | open in Apple Maps or Google Maps, as the person likes (`Look/Directions.swift`) | built |
| Our own land | Metal (`Look/LandRenderer.swift`): heights from AWS Terrain Tiles (open data), in the United States with photos from the air (USGS, public domain, `Engine/Aerial.swift`), in the light of the hour. For Daylight, the first screens, the demo, films, the Lock Screen card and places without a photo. Cached on the phone | built |
| Recording | CoreLocation and CoreMotion (steps, barometer). Written to disk at least every 20 seconds, so an outing survives a closed app (`Core/Tracking.swift`, `Phone/LiveRun.swift`) | built |
| Workouts | run, walk, hike, ride: open, by distance or time, ready-made with steps, and loops from Apple Maps (`Core/Workout.swift`, `Core/ReadyMade.swift`, `Phone/Routes.swift`). The phone speaks the cues (`Phone/Voice.swift`) | built |
| Apple Health | HealthKit, optional. Reads heart rate, resting heart rate, date of birth and workouts; writes each finished outing as a workout with its route; brings in past workouts (`Phone/Health.swift`, `Phone/HealthImport.swift`) | built; live heart rate not tried with a real sensor yet |
| Apple Watch | none: Cursive is for the iPhone alone (Mario, 2026-12-29). The watch app it had is in git at `c6e533b` | out |
| Languages | 57 to choose from, on the very first page and in Settings (`Core/Tongue.swift`). A language has its words when its folder is in `Resources/Languages`. `ios/scripts/words.py` lists every text a language still lacks | built: all 57 are in, no text is missing. No native speaker has read them yet |
| Sky and weather | WeatherKit, asked by the phone. Our own "above the clouds" score from cloud by height against the summit. Open-Meteo in debug builds only | built; WeatherKit has to be switched on for the App ID (`APPSTORE.md`, step 2) |
| Search | our places server and Apple Maps by name; a sentence is read on the phone, by word rules first and by Apple's own model (FoundationModels) when they name no kind of place, for two seconds at most. Facts always come from tools, never the model | built |
| Haptics, sound | Core Haptics. The small sounds of the buttons are only prepared: no recording is in the app yet | haptics built, sounds not |
| Payments | StoreKit 2 direct, StoreKit test file for tests. No RevenueCat: one part fewer, and it would take 1% above $2.5K a month | built |
| Calendar | Apple's own event page (EventKitUI), opened with "Calendar" on a plan. It needs no permission | built |
| App lock | the iPhone's own, "Require Face ID", from the menu of the app's icon. No app can read or set it, so a page shows the way (`Screens/FaceIDPage.swift`). Cursive itself asks for Face ID only before two-step sign-in is changed and before the account is deleted (`Engine/Owner.swift`) | built |
| Live Activity, Dynamic Island | ActivityKit (`ios/CursiveWidgets`): distance, time, the way on its land, Pause, Resume, Finish | built |
| Siri, Shortcuts, Action button | App Intents (`Phone/Shortcuts.swift`, `Phone/SiriIntents.swift`): start the last sport, a named one or a run by length; pause, resume, finish; the week, the streak, the best morning. 22 sentences in each language (`AppShortcuts.strings`) | built, not tried with Siri |
| Units | miles or kilometers, Fahrenheit or Celsius, each as the iPhone has it until it is chosen in Settings (`Core/Measures.swift`) | built |
| Home and Lock Screen widgets | WidgetKit | not made |
| Film of an outing | our own land, drawn with Metal and written with AVFoundation (`Look/ReplayFilm.swift`): upright, about 12 seconds, no sound. Only for an outing to a planned place | built |
| Sharing | Apple's share sheet: film, place and badge pictures, the route as GPX, the invitation. An Instagram Stories sticker needs a Meta app id | built; sticker not made |

## The backend: Supabase project `cursive` (us-west-1)
| Job | Choice | State |
|---|---|---|
| Accounts | Supabase Auth: Apple, Google, or a code by email, and for whoever wants it a second code from the Passwords app. The key to it stays in this phone's Keychain | connected; Apple and Google still have to be switched on for everybody (`APPSTORE.md`, step 7) |
| Data | Postgres with row-level security on every table, 14 migrations. The app uses profiles, friendships, plans, members, messages, blocks and reports. Votes, cars, seats, lists, live locations, crews, trips, patches, saves and `entitlements` are on the server and no screen uses them | live |
| Shared plans and chat | the app asks again: every 2.5 seconds in an open chat, every 20 seconds on Plans. Supabase Realtime is not used | live |
| Places | `places` table with PostGIS filled from OpenStreetMap, Wikipedia and Wikimedia Commons photos (credits shown); search through `search_places(...)` and `get_places(ids)`; details in `how-it-works.md` section 3 | live, United States only |
| Photos | only profile photos are ours, in Supabase Storage. Photos of places load from Wikimedia Commons, with author and licence | live |
| Edge Functions | `join`: the web address in an invitation. `leave-apple`: tells Apple when someone deletes their account; it needs three secrets (`APPSTORE.md`, step 7) | live |
| Sky alerts, trip watch | no server: the phone reads the forecast in the background and makes the messages itself. iOS decides when it may look, so one can come late or not at all | built on the phone |
| Push | none. New messages and invitations are told when iOS lets the app refresh | not made |
| Who is a member | the phone checks Apple's signed purchase. The server does not know who paid | built on the phone |
| Numbers | App Store Connect only. No analytics in the app | nothing to build |

## Outside both
- Invite links: the address of the `join` function, which opens the app with the code. Without the app it leads nowhere
  yet; a page that sends people to the App Store needs the app to be there first.
- The web pages (home, help, privacy, terms) are made in `docs/web` and stand at gocursive.vercel.app. Privacy and terms
  come from the texts in the app (`ios/scripts/web.py`). On 29 December the pages online were still those of 25 December.
- Tests: XCTest for logic, XCUITest for the screens, StoreKitTest for the purchase.
- Privacy: location only while the app is in use, and in the background only for an outing being recorded; account
  deletion and a copy of your data in the app; privacy manifest in the app. App Privacy labels: `APPSTORE.md`, step 9.

## Limits to respect
- Supabase free: 500 MB, and it pauses after a week idle. Pro ($25) before launch.
- WeatherKit: 500,000 calls a month across dev, beta and production. Cache by cell and hour; never call per scroll.
- OpenStreetMap's public query server refuses bulk pulls: load once into our table.

## Needs Rishith (money or his accounts)
Supabase Pro ($25 a month) at launch · the switches and keys in `APPSTORE.md`, step 7 · his yes to the prices
(`pricing.md`) · later, if wanted: a web address of our own (about $12 a year), a Meta app id for Stories.
