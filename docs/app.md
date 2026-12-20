# The full app, no backend

Rishith (2026-12-19): make the full app with all twelve modes and all the cool features, without a backend. Apple's on-device models, optimised for **iOS 27**, so you can just say "hey, I want to go on a 3-mile run". This replaces "What works in the first build" in `docs/onboarding.md`.

## Talk to it
- Hold the orb, or say it to Siri. Speech is turned into text on the phone, the orb moves with the voice, and typing always works too.
- `SystemLanguageModel` through `LanguageModelSession`, on the device only, never `PrivateCloudComputeLanguageModel`. Guided generation (`@Generable`) fills one plain type: mode, distance or time, how it should feel, place, scenery, when, with whom.
- The model understands and chooses words. **It never makes up facts.** Route, distance, climb, weather, recovery and past runs come from tools the app gives it, and the app checks every number.
- It asks back, one short question at a time and only when the answer changes the plan: "Hills or flat?", "You slept five hours. Make it an easy two?"
- During a run: "how am I doing?", "take me home", "slower", answered aloud in a sentence.
- When the model is unavailable (older iPhone, Apple Intelligence off, still downloading), a small parser handles distances, times, modes and places, and the app says which one is in use.

## "Do you want to come?"
Invite a friend from any plan: the share sheet sends the route, time and pace as text with a link that opens the plan in Cursive. No server and no live location in this version. Assumption to confirm with Rishith.

## Everything else
- All twelve modes from `docs/modes.md`, each with its own Ask, Plan, Live and Summary, built from one shared engine with one file per mode. Where a number needs hardware the phone lacks, say so and leave it out.
- Routes: MapKit walking and cycling directions joined into loops near the asked distance, showing the real distance found. Spots come from MapKit search.
- Live Activity and Dynamic Island, Lock Screen and Home Screen widgets, Siri, Shortcuts and Action button through App Intents, haptics per mode, spoken cues, workouts saved to Health if allowed, share picture from Summary, history and trends.
- Apple Watch app: after the phone build runs.
- Everything stays on the phone. No accounts, server, analytics or keys. Apple's map and speech services are the only outside help, and speech stays on the device.
- A clearly marked Demo for every mode, so all of it can be seen indoors.

## Order
1. Onboarding, talking to it, Run complete, Demo. Installable on Mario's phone.
2. Live Activity, Siri, widgets, inviting a friend.
3. The other modes, one at a time, as their designs pass.
