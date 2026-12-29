# Outing checks that need a real iPhone

The simulator has no GPS hardware, no barometer, no heart rate, no sun and no battery. It also does not suspend apps the
way a phone does. These checks prove what the tests cannot. Run them on a real iPhone with a Release-like Debug build,
Location set to "While Using", Motion and Health allowed, and Live Activities on. Write down the date, the iPhone, the
iOS version and the result of each check. A check fails if any line under "Expected" is not true.

Before each check: open Cursive, plan an outing to any place within 2 km, and press Start.

## 1. Thirty minutes locked and paused

Steps
1. Walk for 2 minutes. Press Pause in the app.
2. Lock the phone and put it in a pocket for 30 minutes. Do not open the app.
3. Take the phone out and look at the Lock Screen.
4. Tap Resume on the card. Walk for 2 minutes. Pause. Tap Finish, then "Finish the outing".

Expected
- After 30 minutes the card still says "Paused" and shows Resume and Finish. It never says "Open Cursive".
- The moving time on the card did not change during the pause.
- After Resume the app records again: the distance grows on the card within 30 seconds.
- In History the moving time is about 4 minutes. The elapsed time is about 34 minutes.

## 2. Recording in the background

Steps
1. Walk or run for 20 minutes with the phone locked in a pocket. Do not open the app.
2. Unlock the phone, open Cursive, and finish the outing.

Expected
- The route in the summary has no straight jump: it follows the streets you walked.
- The distance is within 3% of a map measurement of the same way.
- The blue location pill or arrow showed in the status bar the whole time.

## 3. GPS accuracy, and lost GPS

Steps
1. Walk a known loop with open sky (a running track is best: 400 m a lap) for 4 laps.
2. Walk into a building or an underground car park for 2 minutes, then walk out again.

Expected
- 4 laps record as 1.55 to 1.65 km.
- Inside the building, within 30 seconds, the app says "GPS lost" and the card says "GPS lost". Both moving times stop
  at the same number and the sub line says "at last GPS".
- Outside again, both say the same moving time again. The gap is counted once, the same in the app and on the card.

## 4. Battery

Steps
1. Charge to 100%. Close every other app. Set brightness to 50%.
2. Record a 60-minute outing with the phone locked, then a 60-minute outing that is paused for all 60 minutes.

Expected
- The moving hour uses at most 10% of the battery.
- The paused hour uses at most 4% of the battery.
- Settings > Battery shows Cursive with "Background Activity" and nothing unusual for other apps.

## 5. Saving to Apple Health

Steps
1. Finish an outing that lasted more than 1 minute.
2. Open the Health app > Browse > Activity > Workouts.
3. Finish a second outing that lasted less than 1 minute.
4. Turn on Airplane Mode, finish a third outing, then turn Airplane Mode off and open Cursive again.

Expected
- Outing 1 is in Health once, with the right type (hike, run or ride), time, distance and route.
- Outing 2 is not in Health.
- Outing 3 is in Health once, after Cursive was opened again. It is never there twice.
- Deleting an outing in Cursive leaves it in Health, as the app says.

## 6. Heart rate

Steps
1. Wear an Apple Watch that is paired with the phone. Record a 15-minute run.
2. Take the watch off for 2 minutes in the middle.

Expected
- The heart rate shows in the app within 1 minute of Start, and agrees with the watch within 5 beats.
- With the watch off, within 60 seconds the heart rate goes away; it does not show an old number.
- The summary shows an average heart rate.

## 7. Automatic pause

Steps
1. Make sure automatic pause is on. Walk for 3 minutes.
2. Stand still at one spot for 3 minutes. Then walk on for 3 minutes.

Expected
- Within about 1 minute of standing still the app and the card say "Paused".
- The moving time does not grow while you stand. It goes back to the moment you stopped.
- When you walk on, it goes on by itself, without a tap, within about 30 m.
- In History the moving time is about 6 minutes; elapsed is about 9 minutes.

## 8. Live Activity in sunlight

Steps
1. On a sunny day, outside, with brightness on Auto, record an outing.
2. Look at the Lock Screen card and the Dynamic Island at arm's length, moving and paused.
3. With gloves off, tap Pause, Resume and Finish on the card.

Expected
- The distance and the time on the card can be read in one glance at arm's length.
- The paused card is grey and still readable.
- Each button reacts within 1 second, and the app agrees with the card when opened.

## 9. After iOS ends the app

Steps
1. Record for 2 minutes. Open the App Switcher and swipe Cursive away.
2. Look at the Lock Screen. Tap Resume.
3. Record for 1 minute, pause, swipe Cursive away again. Tap Finish, then "Finish the outing".

Expected
- After the swipe the card says "Paused" with Resume and Finish. If iOS ended the app without telling it, the card says
  "Paused" and "Open Cursive" within 60 seconds and its clock stops; Pause on it then shows Resume and Finish.
- Resume opens Cursive on the outing, and it goes on with the same distance. The time while the app was closed is not
  counted as moving.
- Finish saves the outing; it is in History when Cursive is opened.
- Each tap reaches Cursive within a few seconds. Time it: on the simulator, under load, a tap took 5 to 16 seconds to
  reach the app, and "Finish the outing" counts for 15 seconds after the first tap reaches it. The simulator test of this flow
  (`testTheButtonsAfterAKill`) passes only now and then on a loaded Mac, so this check on a phone is the real proof.

## 10. In a pocket

Steps
1. Record a 10-minute walk with the phone locked in a trouser pocket.

Expected
- The outing was not paused or finished by itself. Finish needs Pause first and two taps, so a pocket cannot end it.

## 11. Apple Watch

Needs a paired Apple Watch. If Cursive is not on it, install it from the Watch app on the iPhone.

Steps
1. In Cursive on the iPhone: Workouts, Run, Start. Do not touch the watch.
2. Run for 5 minutes. Look at the watch, then pause on the watch and resume on the iPhone.
3. Finish on the iPhone. Open the Health app > Browse > Activity > Workouts.
4. Start a second run on the iPhone, leave the iPhone at home, run for 5 minutes with the watch alone, and come back.
5. Start a run on the watch without the iPhone near. Finish it there. Bring the iPhone near and open Cursive.

Expected
- The watch opens Cursive by itself within 10 seconds of Start, and shows the same time and distance within 5 seconds.
- Pause and resume work from either side, and both show it within 5 seconds.
- Health has each run once, with a heart rate and a route.
- With the iPhone away, the watch goes on and the way is whole once they meet again.
- The run made on the watch alone is in History, once.
- An hour of running uses at most 15% of the watch's battery.

## 12. The map in 3D

Steps
1. Start an outing with a walk (a hike to a peak is best). Turn, tilt and pinch the map with two fingers while you walk.
2. Leave it alone for 10 seconds. Then turn the map's sheet off by locking the phone, and unlock it again.
3. Climb for five minutes with the phone locked in a pocket, then look at it again. Do the same on the way down.

Expected
- The map turns and tilts without a stutter, and the two big numbers stay readable in the sun.
- It goes back to you by itself. Your dot and the way done are where you are.
- After the pocket your dot is on the way within a second, not on another slope and not under the numbers.
- The phone does not get hot: an hour with the map open uses at most 25% of the battery.

## 13. Without a network

Steps
1. Plan an outing at home. Turn on Airplane Mode and open Cursive again.
2. Start the outing, walk for 5 minutes, finish. Then turn Airplane Mode off.

Expected
- The plan opens, with its times. What needs the network says so in one line and does not load for ever.
- The outing is recorded and saved, with its route.
- Back online, the pages fill in without closing the app.

## 14. Directions, search and languages

Steps
1. Open a place, tap Directions, and choose Apple Maps. Do it again and choose Google Maps, once with its app on the phone and once without.
2. Search for a lake you know, a mountain in another country, and "3 mile run".
3. Settings > Language: choose another language, look at Home and at a place, and go back.

Expected
- The maps app opens with the way to the place, not to the middle of a wood beside it.
- The places are outdoors, and none is a shop or a restaurant.
- Every page changes at once, without closing the app.

## 15. The Action button, and the light of another day

Steps
1. Shortcuts app: new shortcut, action "Start a workout" from Cursive, activity Run, distance 3 miles. Put it on the Action button (Settings > Action Button > Shortcut) and press it with the phone locked.
2. Open a place whose page names a day later this week. Tap that line, then choose another day and "Use this time".

Expected
- Cursive opens, counts down and records a run with 3 miles as its goal.
- The light opens on the day and minute the place's page named. Every day of the forecast can be chosen, and the page then names the new one.
