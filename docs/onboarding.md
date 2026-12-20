# Onboarding and the first phone build

Rishith (2026-12-19): run Cursive on Mario's phone with the full onboarding. This is the first real build: `ios/`, SwiftUI, iPhone.

## Onboarding: one continuous take, under 90 seconds
One orb stays on screen from the first second to the first run. It never cuts; every step is the orb, the type or the ribbons changing. One question per screen, answered with a tap.

1. **"Wait."** Paper, the word, its full stop is the orb. It wakes, with one soft haptic.
2. **"Hello."** Cursive in one sentence: say where you want to go and how far, it does the rest. Sign in is not needed.
3. **"What moves you?"** Turn the orb through the twelve modes. The whole screen becomes each one. Tap to keep as many as you like. Modes not built yet say "Coming soon".
4. **"How far is easy?"** Drag the ribbon to a distance. Miles or kilometres.
5. **"What for?"** Feel better, go further, get faster, see new places.
6. **Location**, asked with its reason, then the system prompt: to draw your route and measure distance.
7. **Health**, same way: heart rate, sleep and past workouts, to judge how recovered you are. Say plainly that it stays on this phone.
8. **Motion**, for cadence, then **notifications**, only for turns and finished runs.
9. **"Run."** Their own first suggestion, with their real numbers. The orb opens into the app.

Every permission can be skipped and the app still works, showing "No heart rate yet" rather than an invented number. Going back is always possible. Reduce Motion, Dynamic Type and VoiceOver work. Onboarding shows once; Settings can replay it.

## What works in the first build
Onboarding, Ask, Plan, Live and Summary for Run, with real GPS distance, pace, elevation and time, heart rate and cadence when available, pause and resume, and runs saved on the phone. No accounts, no server, no analytics. Nothing made up on a real run: sample data appears only in a mode clearly marked Demo.

## Installing it on Mario's iPhone (Mario's Mac)
The laptop's owner does the Apple steps: signing in to Xcode, plugging in and trusting the Mac, Developer Mode, and every permission prompt. A free Apple ID is enough for testing; such a build stops opening after about 7 days and is installed again. Agents never type passwords or accept prompts for him.
