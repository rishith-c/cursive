# Cursive on your iPhone, and how the app is built

For the App Store, follow [APPSTORE.md](../APPSTORE.md). This page is for trying the app on your own iPhone and for working on it.

You need a Mac with Xcode 27 and its iOS platform, an iPhone with iOS 26 or later, and a cable. Nothing else has to be installed: no packages.

## 1. Get the code

```sh
git clone https://github.com/rishith-c/duo-app.git
cd duo-app
open ios/Cursive.xcodeproj
```

Put `ios/Config/Backend.xcconfig` in place: Rishith has it. It holds two lines, `SUPABASE_URL` and `SUPABASE_KEY` (the publishable key, never a secret one). Git ignores it; never commit it. Without it the app still opens, but finds only places from Apple's maps and has no friends.

## 2. Prepare the iPhone

1. Connect it by cable, unlock it and tap **Trust**.
2. Settings > Privacy & Security > **Developer Mode**: on. The iPhone restarts; unlock it and confirm. If Developer Mode is not listed, open Xcode > Window > Devices and Simulators with the iPhone connected, then look again.

## 3. Sign with your own account

1. Xcode > Settings > Accounts: add your Apple ID.
2. In the **Cursive** project, choose your **Team** for each of the three targets: Cursive, CursiveWidgets and CursiveWatch. A free account is shown as "Personal Team".
3. Give the three targets bundle identifiers of your own that belong together, such as `com.yourname.cursive`, `com.yourname.cursive.widgets` and `com.yourname.cursive.watchkitapp`. In the Build Settings of CursiveWatch, set **WKCompanionAppBundleIdentifier** to the first of them. Keep them the same every time, so updates replace the app and keep its data.
4. **With a free account:** remove "Sign in with Apple" under Signing & Capabilities of the Cursive target. Free accounts cannot use it. Everything else works.

Do not commit these changes. Before you pull, throw them away (this undoes every local change to that file): `git restore ios/Cursive.xcodeproj/project.pbxproj ios/Cursive.entitlements`

## 4. Install

1. Choose your iPhone at the top of the Xcode window and press **Run**. With an Apple Watch paired, the watch app comes along; if it does not, install it from the Watch app on the iPhone.
2. The first time, the iPhone may refuse to open the app: Settings > General > **VPN & Device Management**, tap your Apple ID, then **Trust**. This needs internet.

A free Apple ID signs for 7 days; then connect the iPhone and press Run again. Do not delete the app first, or your outings go with it. A paid developer account signs for up to a year. A build from Xcode never charges anybody: buying there is only played.

## What the app reads

| What | From where |
|---|---|
| Places in the US | our server (`Engine/PlacesAPI.swift`); the data is OpenStreetMap's |
| Places everywhere else, and searching by name | Apple's maps (`Engine/PlaceSearch.swift`), outdoor places only |
| What you typed | on the iPhone: our own reader (`Engine/Wish.swift`), and Apple's on-device model where there is one (`Engine/WishModel.swift`) |
| Weather | WeatherKit in Release builds. Debug builds read Open-Meteo, whose free tier is not for commercial use: it must never ship (`SpacingLintTests.testOpenMeteoIsDebugOnly`) |
| Photos | first the ones picked by eye (`Engine/Curated.swift`), then Wikimedia Commons and Wikipedia if they pass the checks in `Engine/Photos.swift`; without one, the place's own land or Apple's map |
| 3D maps | Apple's realistic map (`Look/World.swift`), and Apple's street map for an outing without a place (`Look/WayMap.swift`) |
| The land in films and stills | our own, from the AWS Terrain Tiles and USGS aerial photos (`Engine/Terrain.swift`, `Engine/Aerial.swift`, `Look/LandRenderer.swift`), only ever around the place of a plan |
| Words | 57 languages, in `Resources/Languages`, chosen in the app (`Core/Tongue.swift`) |

## Looks and app icons

A look is an app icon and the light behind the top of the pages: `Theme` in `Engine/Wardrobe.swift`, with how it is unlocked. Its icon is `Cursive/Icons/Icon-ID.icon`, made for Icon Composer; the build takes in every one of them (`ASSETCATALOG_COMPILER_INCLUDE_ALL_APPICON_ASSETS`), about 2 MB each. Its two pictures for the page are in `Assets.xcassets/Looks`, its background is a table of colours in `Look/Grounds.swift`. The ID stands in people’s settings and in the icon they wear: never change one.

To see them in a debug build: `-tab You -screen themes|backgrounds|lockedlook|newlook|newlooks`, with `-allthemes` (all of them open), `-wear fire` and `-icon fire` (that background, that icon) or `-themesample` (as far as a modest person has come). `-held search|workout|mornings|icon` does what choosing it with the app’s icon held does, one second after the launch.

## Checks

| From `ios/` | What it does |
|---|---|
| `scripts/appstore.sh check` | builds what would ship, unsigned, and checks it; sends nothing |
| `scripts/words.py` | lists every text of the app and the watch app that a language still lacks |
| `swiftc -swift-version 6 Cursive/Core/*.swift Checks/main.swift -o /tmp/cursive-checks && /tmp/cursive-checks Cursive/Resources/run.json` | the numbers of a run, without a simulator |
| `xcodebuild test -scheme Cursive -only-testing:CursiveTests -destination 'platform=iOS Simulator,name=iPhone 18 Pro'` | every unit test, about 4 minutes |
| `TEST_RUNNER_MONKEY=300 xcodebuild test -scheme Cursive -only-testing:CursiveUITests/MonkeyTests -destination 'platform=iOS Simulator,name=iPhone 18 Pro'` | presses everything by chance for 300 seconds and writes down each step: finds crashes and pages with no way out. `TEST_RUNNER_SEED=2` goes another way, `TEST_RUNNER_ARGS="-language de"` adds launch arguments |

What only a real iPhone can show is in [docs/phone-tests.md](../docs/phone-tests.md).

## Opening a page directly

Debug builds take launch arguments, for pictures and tests. Some that help: `-osmfixture -peaks -skyfixture good -pro` (made-up places and a good sky), then `-open "sunrise above the clouds" -screen results|place|sky|builder|ticket`, `-screen pro|map|mornings|weekend|search`, `-tab Plans -screen ticket|route|people`, `-tab You -screen settings|badges|history`, `-outing live|paused|finished|splits`, `-firstrun -firstrunreset`. The rest are in `Engine/Dump.swift`. `-asks 6,20` starts a run six seconds after the launch and once more twenty seconds later, as Siri would; `-weekend 4 -taps 9` taps the weekend’s message nine seconds in.
