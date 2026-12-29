# Release gate

Rishith, 2026-12-20: "When we push to the App Store this thing should be 100% consumer ready. Every feature, every
overlapping thing, every screen: worked, tested over and over again by smaller models, then reviewed by you."

Nothing goes to the App Store, or to TestFlight for outside people, until every line of section 3 is ticked with a
date and a path to the evidence. "Ready" is never said from memory.

## 1. The loop
1. **Builder commits** one change, with its tests run.
2. **Testers run** (smaller models: Sonnet or Haiku agents, several side by side, each with one slice). A tester
   works from the last commit in its own copy and its own simulator, never in the builder's folder, and never
   fixes code. Slices:
   - Screens: every screen and state, screenshot at default text, largest text, and on the smallest and largest
     phone. Look at each one.
   - Controls: tap every control on every screen once. Record dead buttons, wrong destinations, traps.
   - Flows: walk each feature in `how-it-works.md` start to finish as a user would.
   - Edges: no network, slow network, location refused, notifications refused, empty account, 40 people in a plan,
     a very long name, a place with no photo.
   - Agreement: every number on a screen agrees with every other (a time, a strip, a verdict, a distance).
3. **Findings** go to `docs/review/<date>/findings.md` with a crop for each, ranked 1 (broken or embarrassing),
   2 (clearly worse than the approved look), 3 (polish), each with one measurable check.
4. **The lead reviews** every finding and every screenshot sheet himself, rejects what is wrong, adds what the
   testers missed, and sends the list to the builder.
5. **Builder fixes.** Then back to step 2.
6. A round is **clean** when it finds no severity 1 or 2. The gate needs **two clean rounds in a row** on the
   exact build that ships.

## 2. Checks a script runs every time
- UI tests on the smallest and largest phone, default and largest text: no two views overlap, nothing sits under
  a floating bar, every tap target is at least 44 pt, no text is cut.
- Text contrast at least 4.5:1 on every screen, sampled from the screenshot.
- Database attack tests 1 to 4 in `backend/supabase/tests`: every line matches its "want".
- Supabase security advisors: only the warnings listed as intended in `how-it-works.md`.
- No key, password or token in the repo or in the app bundle.

## 3. The gate
| # | Must be true | Evidence |
|---|---|---|
| 1 | Every screen and state in the screen list is captured and reviewed by the lead | |
| 2 | No open severity 1 or 2 finding; two clean rounds in a row on the shipping build | |
| 3 | Every feature in `how-it-works.md` works against the real database from a real phone | |
| 4 | Sign in with Apple, purchase, restore and the free limit tested in Apple's sandbox | |
| 5 | Block, report and delete account work from the app; deleting removes files too | |
| 6 | Save from a Reel tested on a real iPhone with a real Reel | |
| 7 | Live location: opt-in per plan, stops and is deleted when the trip ends, tested with two phones | |
| 8 | Credits shown: OpenStreetMap, each photo's author and licence | |
| 9 | Attack tests pass; advisors clean; sign-up limits set in the Supabase dashboard (the bot check stays off: the app cannot answer it yet) | |
| 10 | Privacy manifest, App Privacy labels, terms and privacy pages live | |
| 11 | Rishith has used the whole loop on his own phone for a real outing and says yes | |
| 12 | The first screen of gems is good in the 20 largest US metros: testers read the top 10 "hidden first" places for each and flag anything that is not a place worth a trip (a landfill, a hotel bar, a car park); no flagged place in any top 10, and no grey tile where a photo place exists within reach | 2026-12-20, 13 metros read by the lead: **fails** (section 3.2 of `how-it-works.md`) |

## 4. Log
| Date | Round | Build | Sev 1 | Sev 2 | Sev 3 | Notes |
|---|---|---|---|---|---|---|
| 2026-12-20 | 1 | `4ada9b5` | 14 | 20 | 7 | First full audit, one reviewer on the lead's model, iPhone 17 Pro only. `docs/review/2026-12-20/findings.md`; the 88 full-size shots stay on the Mac, sheets and crops are in git. Lead checked twelve crops by eye: all real. Not covered: a real phone, purchases, the two other phone sizes, motion. Round 2 uses smaller models, several side by side. |
