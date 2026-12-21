# Tech stack (2026-12-20)

The whole build, one page. "Built" was checked in branch `gems` (commit 682850a) today; the rest is planned.
Rule: the fewest parts that fully do the job. No server we run ourselves, no paid AI calls.

## The phone app
| Job | Choice | State |
|---|---|---|
| Language, UI | Swift 6, SwiftUI, Observation | built |
| iOS target | project says 27.0. Lower to 26.0 unless a used API needs 27: every phone still on 26 is a lost install | to check |
| Local data | SwiftData (plans, trips, patches, cached places) | built |
| 3D mountain | **RealityKit**. `TerrainView.swift` uses SceneKit today; Apple soft-deprecated SceneKit in 2025, so move it before more is built on it. Mesh from AWS Terrain Tiles (open data), cached on the phone. Skins are material sets | SceneKit built, move planned |
| Maps, directions | MapKit, CoreLocation. Driving directions open Apple Maps | built |
| Trip tracking | CoreLocation, CoreMotion, HealthKit (optional, asked only at first trip) | built |
| Sky | WeatherKit in the app. Our own "above the clouds" score from cloud cover by layer against the summit height. Open-Meteo in debug builds only | WeatherKit imported; needs the paid account to run |
| "Ask for a view" | Apple's on-device model (FoundationModels) turns the sentence into a structured search; a keyword parser when the model is not available. Facts always come from tools, never the model | built |
| Haptics, sound | Core Haptics, AVAudioEngine, real recordings only | haptics started |
| Payments | StoreKit 2 direct, StoreKit test file for tests. No RevenueCat: one part fewer, and it would take 1% above $2.5K a month | built |
| Trial reminder | local notification on day 5 (UserNotifications) | planned |
| Calendar | EventKit, asked only when "Add to Calendar" is tapped | built |
| Widgets, Live Activity, Siri | WidgetKit, ActivityKit, App Intents | planned |
| Trip film | RealityKit frames + photos written by AVFoundation | planned |
| Sharing | ShareLink; Instagram Stories sticker needs a Meta app id | planned |

## The backend: Supabase project `cursive` (us-west-1)
| Job | Choice | State |
|---|---|---|
| Accounts | Supabase Auth, six-digit email code. Sign in with Apple after the paid account | tables built, app not connected yet |
| Data | Postgres with row-level security on every table (profiles, friendships, plans, members, messages, votes, cars, seats, items, locations, crews, trips, patches) | built, 2 intended advisor warnings |
| Live ticket | Supabase Realtime, one channel per plan | tables published, app not connected |
| Places | `places` table with PostGIS filled from OpenStreetMap and Wikimedia Commons photos (credits shown); search through `search_places(...)` and `get_places(ids)`; details in `how-it-works.md` section 3 | live |
| Photos | curated table of Wikimedia Commons and Unsplash photos with credit; users' photos in Supabase Storage | curated heroes built in app |
| Sky alerts, Scout | hourly job (pg_cron) calling an Edge Function: WeatherKit REST, cached per 5 km cell, then push | planned |
| Push | APNs from an Edge Function, also for the shared Live Activity | planned, needs the paid account |
| Who is Pro | the app sends its signed StoreKit transaction to an Edge Function, which checks it and sets `pro_until` | planned |
| Funnel numbers | one `events` table (ask, plan, invite, paywall, trial, paid) plus App Store Connect analytics and MetricKit. No analytics vendor | planned |

## Outside both
- Invite links: universal links on our own web address with a small static page (also the App Store fallback and,
  later, the App Clip). Until the address exists: the join code on the ticket and a `cursive://` link.
- Tests: Swift Testing for logic, XCUITest for the spacing rules in `feel.md`, StoreKitTest for the purchase.
- Privacy: location only on request; live location is opt-in, plan members only, deleted when the trip ends;
  in-app account deletion; privacy manifest and App Privacy labels before review.

## Limits to respect
- Supabase free: 500 MB, 200 live connections, pauses after a week idle. Pro ($25) before launch.
- WeatherKit: 500,000 calls a month across dev, beta and production. Cache by cell and hour; never call per scroll.
- OpenStreetMap public query server refuses bulk pulls: load once into our table.

## Needs Rishith (money or his accounts)
Apple Developer Program ($99 a year) · a web address (about $12 a year) · Supabase Pro ($25 a month) at launch ·
Meta app id for Stories · the final prices (`pricing.md`).
