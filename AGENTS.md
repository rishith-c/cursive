# Cursive: brief for every agent

Read this first, Claude and Codex, on both laptops. Setup is in [SETUP.md](SETUP.md).

## Product

Cursive (Latin: running, flowing) is an iPhone app plus a landing website that replaces Strava for running, biking and hiking.

You say what you want in plain words and it does it:
- "Take me on a 3 mile run." "Take me on a 2 mile bike ride."
- "Find me a hike to a peak with a really scenic view."

It picks a real route from where you are, the weather, how you feel and what your day looks like, shows real photos of it, then guides and records it with rich stats.

**Goal: beat Strava.** Someone who uses both should delete Strava. Strava starts after you have decided what to do; Cursive starts with what you want and does the rest.

**Near first.** Places within the drive the person allows, near ones first, each with its real way by road, never a guess from the straight line.

**Paid from day one.** $9.99 a month, $49.99 a year, or $80 for life ($120 from April 1, 2027). The prices fill the whole screen; there is no free version ([docs/pricing.md](docs/pricing.md)).

## iOS: design for it from the start

The app is native SwiftUI, for the iPhone alone: no Apple Watch app. Treat these as screens to design, not extras:
- **Live Activity and Dynamic Island:** distance, pace and the next turn without unlocking the phone.
- **Siri, Shortcuts and the Action button:** "Take me on a 3 mile run" without opening the app.
- **Widgets:** today's suggested route on the Home and Lock Screen.
- **HealthKit:** heart rate, sleep and past workouts, with permission, to judge how hard today should be.
- **WeatherKit and MapKit:** weather-aware timing and real maps.
- **Haptics:** turn cues you can feel without looking.

## People and roles

- Rishith and Mario own the product and decide. They work on two laptops.
- `rishith-claude-lead` runs the project: plan, architecture, integration, final check.
- Mario's lead Claude runs design and media: UI styling, images, video, 3D. It launches Astra sessions for them.
- Each lead may start more Claude and Astra sessions. Any agent may message any other with `team_say`.
- Design and UI thinking uses Astra 6.3 (`gpt-6.3-astra`) and no other model.
- Deleting work, spending money and publishing need the OK of the person whose laptop it is.

**The look is in [docs/feel.md](docs/feel.md), the newest decisions are in the last section of [docs/gems.md](docs/gems.md) (Mario, 2026-12-29). They win over everything below and over [docs/reel-to-app.md](docs/reel-to-app.md).**

## Look: the bar is "could ship from Apple or ElevenLabs today"

The reference is this reel: https://www.instagram.com/share/GxzYM_YaT . Every designer watches it and reads [docs/reel-analysis.md](docs/reel-analysis.md) (timing and easing measured from all 1,200 frames). Take its craft: huge confident type, lots of empty space, one object that survives every change, bursts of colour in the midst of white, exact easing. Do not copy its logo, words or artwork.

- **Canvas:** white first. Type in near-black.
- **Colour:** white, black and one sky blue, #0063D9, which says only one thing: this can be touched, or this is done. All other colour comes from real photos. No teal, no sea green, no orange.
- **Glass is Apple's real Liquid Glass**, and only on controls that float over a page: round buttons, the search field, the tab bar. Never on cards or lists, never glass on glass, none of our own making.
- **Lettering and icon:** "cursive" always stands at the top of Home. The app icon is its c in glass.
- **Days in a row** are always shown, as a number, without a flame.
- **Type:** 1 or 2 families across the app and the site, 3 at the very most.
- **Photos and video are real.** Real runners, riders and hikers, sharp and vibrant, with a licence that allows commercial use. Keep the source and licence of each in `docs/media.md`.
- **Motion:** exact, short and interruptible. Support Reduce Motion and Reduce Transparency.
- **On a run:** key numbers readable in sunlight at a glance, at least 7:1 contrast, big fixed controls.

### Rejected on 2026-12-19, never bring back

- The smooth mannequin runner, or any AI-looking person.
- Any runner figure, including the ribbon runner. The route loop is the moving thing on a run.
- Stock photo backgrounds with text over them, frosted cards stacked on photos, rows of three stats, a black pill button at the bottom of every screen.
- The glass bubble and the shiny forest marble.
- Anything that reads as AI generated: perfect stock light, plastic skin, fake gloss, glow, purple gradients, rows of identical rounded cards, small caps labels above headings.

## How designs get approved

1. Build real screens in code with real type, photos and motion. AI-generated mockups do not count.
2. Look at the result yourself, at full size and frame by frame. Compare it side by side with the reel. Fix what is weaker before showing it.
3. Send pictures and a screen recording to `rishith-claude-lead`. Rishith sees every concept before anything is built on it.

## Working together

- Own branch per agent, small commits, merge to `main` often. Edit files with your edit tool so the file locks work.
- Say "done" only after running it. Say what you did not check.
- Never commit the join code, API keys or anyone's location data.

Modes: the twelve modes, what makes each one its own, and who makes which are in `docs/modes.md`.

Live screens are full-screen textured 3D worlds: read `docs/worlds.md`, it wins over the other look documents.
