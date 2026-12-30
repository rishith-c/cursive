# Cursive: every screen

Rishith, 2026-12-20: "Build out every single app screen, carefully plan out every screen to be perfect."
This is the app as it stands in the code on 2026-12-29. Look: `Look/Kit.swift` and `Look/Scene.swift`;
`docs/look-standard.png` shows where it began. Font: Manrope (titles) + Inter (text).
Tabs (one pill of Liquid Glass): **Home · Plans · You**, and beside them the blue **Start** button. While something is recorded, a
line at the top of every page leads back to it instead.

Every screen passes these before it counts as done:
1. It matches the standard ([feel.md](feel.md), the look since 29 December): white paper that a real photo or a blue sky melts into,
   calm type, few words, and one blue (#0063D9) for what can be touched. One blue-filled button. What floats is Liquid Glass.
2. One main action. A stranger knows what to tap in 2 seconds.
3. No stock control (no grey grouped list, default picker, blue tick, system segmented control).
4. Every state is drawn: loading (a morning's sky, never a grey box), empty, offline, error.
5. Works with large text and VoiceOver; nothing cut at the smallest and largest iPhone.
6. Motion is designed: how it arrives, how it answers a touch, how it leaves.

## Start
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 1 | Language | Once: "Choose your language", with the phone's own language chosen | Continue |
| 2 | First screen | A mountain at first light, "Find a sunrise worth waking up for.", the demo, "Enter invite code" | Find my morning |
| 3 | What would you wake up for? | A mountain view, Sunrise by the sea, Surprise me | (each row) |
| 4 | Where will you start? | Location, or a town by name | Use my location |
| 6 | Demo | One made-up morning in twenty seconds, five moments, marked "Demo" the whole time | See prices |
| 7 | Prices | "Join Cursive": Monthly, Yearly, Lifetime ([pricing.md](pricing.md)), what is charged, "Enter invite code" on the way in, the demo, Restore, Terms, Privacy | Buy the chosen one |
| 8 | Connect | Once, after paying: Apple Health | Continue |
| 9 | Sign in | Apple, Google, or an email address and a six-digit code | Email me a code |
| 10 | Your profile | Name, username (checked live), photo | Continue |
| 55 | Protect your account | Once, after the account is made or at the next sign-in: a second code for signing in. "Not now" is always there | Turn on |

Who has paid already sees "Skip" on the first screens. Who comes with an invitation goes from the code to signing in, and then sees
only Plans.

## Home
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 11 | Home | The lettering, always there, with Search and the map beside it; the best mornings side by side; Nearby: near places first, within 30 minutes, 1 hour or 2 hours by car, each with its real way by road | Open a morning |
| 12 | Search | Names, wishes and amounts while you type, the last five places, a few ideas for this land | Open a place |
| 13 | Ask results | The best place as the page, with the sky over it, the others under it; "none fit" offers to look farther | Open a place |
| 14 | Best mornings | The next ten mornings here or in any town, those of the coming week before the rest, best first; a day past a week says its date; This weekend is the same page | Open a morning |
| 15 | Map | Apple's satellite map on real heights, places as small photos, names on or off | Open a place |
| 16 | Filters | Which kinds of place to show, one switch each | (each switch) |
| 17 | Place | Photo under the clock, name, how far, Directions, when to go, Sky alerts, and Weather, Walk, Drive and Sunrise | Plan it |
| 18 | Photo | The place's photo, large, with who took it | Close |
| 19 | Weather | Temperature, wind, rain, humidity, UV, the next days, official warnings (they come without hours, so only for a time within two days) | Back |
| 20 | Walk | The way in 3D, distance each way, climb, how hard it is, water to bring, daylight left | Back |
| 21 | Drive | The way, how long, parking | Directions |
| 22 | Daylight | The place's own land in the light of the hour; drag the sun; every day of the forecast; a switch to Apple's satellite map | Use this time |

## Plans
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 23 | Plans | The next plan as the page, the others under it, invitations with their answers, "Enter invite code" | Open the plan |
| 24 | Plan builder | Day and time, the sky then, who comes, where to meet | Make plan |
| 25 | Plan | Photo, Leave, Arrive and the light, the sky of that hour with a better time if there is one, who is in, Chat, Route, Bring, Calendar | Directions, and Go beside it |
| 26 | Route | The whole way in 3D, with times, weather and parking | Back |
| 27 | Bring | What to take, by the weather and the walk | Back |
| 28 | Who's in | Who comes, who was asked; a person opens, to report or block | Back |
| 29 | Invite friends | Friends on Cursive, Contacts, Messages, a link | Send |
| 30 | Chat | The newest messages of that plan; report and block | Send |
| 31 | Invite code | Paste a link or a code | Open |

## Start and go
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 32 | Start | Run, walk, hike or ride; open, distance or time; ready-made ones | Start |
| 33 | Find a loop | Up to three loops from here, with their turns | Start |
| 34 | Steps | A ready-made workout, step by step | Start |
| 35 | Live | The way on the 3D map, distance, time, pace, the step of the workout, spoken cues on or off | Pause, then Resume or Finish |
| 36 | Live to a place | The same with the place ahead: how far, how long, the light left | Pause, then Resume or Finish |
| 37 | Summary | The way in 3D with the photos taken there, the numbers, splits, new badges, Compare visits, GPX, delete | Done |
| 38 | Film | A preview of the short film; the first and last 200 m on or off | Save film |
| 39 | Patch | The place as a round picture, a card for Stories, its name on or off | Done |
| 40 | Splits, Compare | Each mile; your visits to one place side by side | Back |

## You
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 41 | You | The days in a row, always shown, without a flame; the week, badges, the latest route; Saved, Friends, Settings | (each part) |
| 42 | Week | The goal in days a week, the streak, the month | Set a goal |
| 43 | Badges, one badge | All 15, earned and to come; when, and how far it is | Share |
| 44 | History | Week, month, year; the longest and fastest; all outings; one day | Open an outing |
| 45 | Saved | Saved places and places you have been to | Open a place |
| 46 | Friends, a friend | Requests, friends, add by exact username; the plans you share; remove, block, report | Add |
| 47 | Profile | Photo, name, username, home area | Edit |

## Money and settings
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 48 | Membership | The member's pass, the plan and the next payment, or its last day once it is cancelled. Another plan; cancelling is on Apple's own page; Restore | (each row) |
| 49 | Settings | Profile, Membership, Account and security; Spoken cues, Auto-pause, Apple Health; Sky alerts, Language; Privacy, Terms, About | (each row) |
| 50 | Account and security | Signed-in phones, Require Face ID, found by username, blocked people, a copy of your data, sign out, delete account | (each row) |
| 51 | Apple Health | What is connected, bringing in past workouts | Connect |
| 52 | Sky alerts | Which saved places are watched | (each switch) |
| 53 | Language, Privacy, Terms, About | One page each | Back |
| 54 | Require Face ID | The way to the iPhone's own lock in three steps: hold the icon, tap it, confirm. Cursive has no lock of its own | Close |

## Outside the app
Live Activity on the Lock Screen and in the Dynamic Island while something is recorded · Siri and Shortcuts (start, pause, resume, finish,
the week, the streak, the best morning) and the Action button ("Start a
workout") · notifications made on the phone (a place looks good tomorrow, the weekend, a plan's sky has changed, a new message or
invitation, a new time, a plan called off).
There are no Home or Lock Screen widgets.

## States drawn for every list and page
Loading · empty (no friends yet, no plans yet, no outings yet) · offline · location off · weather unavailable · something went wrong (say
what, offer to try again).
