# Cursive: every screen

Rishith, 2026-12-20: "Build out every single app screen, carefully plan out every screen to be perfect."
Look: `docs/look-standard.png` and "The standard" in `gems.md`. Font: Manrope (titles) + Inter (text).
Tabs (floating bar on blurred photo): **Discover · Map · Plans · You**.

Every screen passes these before it counts as done:
1. It matches the standard: real photo, soft fade to warm white, calm type, one dark green main action.
2. One main action. A stranger knows what to tap in 2 seconds.
3. No stock control (no grey grouped list, default picker, blue tick, system segmented control).
4. Every state is drawn: loading (photo's own colour as placeholder), empty, offline, error, free limit.
5. Works with large text and VoiceOver; nothing cut at the smallest and largest iPhone.
6. Motion is designed: how it arrives, how it answers a touch, how it leaves.

Build order: the money path first (6, 7, 8, 13, 14, 15, 32), then Go (19 to 24), then accounts and friends, then the rest.

## Start
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 1 | Welcome | Three full-screen photos you swipe; one line each: say the view, we plan it, bring your friends | Get started |
| 2 | Sign in | Email, then a 6-digit code. Apple and Google buttons appear when the developer account exists | Continue |
| 3 | Your profile | Name, handle (checked live), photo from camera or library | Done |
| 4 | Location | Why we ask, over a map photo of their region; the system prompt comes after | Use my location |
| 5 | Find friends | Invite link, search by handle, contacts (optional); skip is allowed | Send invite |

## Discover
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 6 | Discover | Ask field ("What view do you want?"), friends' story rings, today's gem as a full-width photo, then a feed with rhythm (one large, a pair, a row), Scout card on Thursdays | Type or say the view |
| 7 | Ask results | Your sentence at the top, three places with one line on why each fits and the sky chance; "none fit" state offers to widen distance | Open a place |
| 8 | Place page | The standard screen: photo, name, why it is good, trail, drive, parking, sky chance, friends who have been, credit | Plan it |
| 9 | Photos | Full-screen photos of the place with credits; swipe; pinch | Close |
| 10 | Filters | Own controls: distance as a slider on a small map ring, effort as three drawn levels, kinds as photo chips | Show places |
| 11 | Map | 3D terrain; places as small photo pins; friends' faces where they have been; a card slides up for the chosen pin | Open place |
| 12 | Saved | Saved places as a photo wall; a sky alert switch per place | Open place |

## Plan
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 13 | Plan builder | Sky Dial to choose the day and hour, who is coming, where to meet, cars and seats | Make the plan |
| 14 | Plan page | Like a ticket: place photo, date, the 3D route flight, timeline (leave, park, start, summit, back), weather, what to bring, who is in | Invite friends |
| 15 | Invite | Friends as faces to tap, plus Messages and a link for people not on Cursive | Send |
| 16 | Plan chat | Messages, a vote on the day, car seats, pinned plan at the top | Send message |
| 17 | Plans | Next plan large with a countdown; later ones; past trips as postcards | Open plan |
| 18 | Invite link (guest) | What a friend sees from the link before signing in: the place, the day, who is in | I'm in |

## Go
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 19 | Before you go | Directions in Apple Maps, checklist, download for offline, sky check from this morning | Start trip |
| 20 | Live trip | 3D mountain with you and your friends on it, distance, climb, time to summit, photo button | Take photo (hold to end) |
| 21 | You made it | The moment at the top: the photo, the patch stitches itself in | See your trip |
| 22 | Summary | A postcard: route on terrain, numbers, your photos, the patch, who came | Make the film |
| 23 | Trip film | Preview of the flight with photos pinned; length and music choice | Share to Stories |
| 24 | Share card | Still card for Stories and Messages; "hide the place" switch | Share |

## You
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 25 | Profile | Photo, name, patches as a passport page, map of where you have been, trips | Edit profile |
| 26 | Patch | One patch large, with depth; where and when, who was there | Share |
| 27 | Friends | Friends as faces, requests, add by handle or link | Add friend |
| 28 | Friend | Their patches, trips they let friends see, places in common | Plan with them |
| 29 | Friends map | 3D globe and terrain with faces on places; tap a face for their trip | Open place |
| 30 | Story | A friend's trip full-screen: photos, route, patch | Plan this |
| 31 | Year | Recap: places, climb, patches, people | Share |

## Money and settings
| # | Screen | What it holds | Main action |
|---|---|---|---|
| 32 | Pro | Shown after the first "Plan it": one photo, three things you get, yearly and monthly, 7 days free, renewal terms, Restore, Terms, Privacy | Start 7 days free |
| 33 | Free limit | A small sheet at the moment a limit is hit, saying which limit and when it resets | See Pro |
| 34 | Settings | Account, notifications, units, who sees my trips, live location, subscription, restore, photo credits, legal, delete account | (each row) |
| 35 | Sky alerts | Which saved places to watch and how early to tell you | Save |

## Outside the app
Widgets (small, medium, lock screen: "A gem near you today", next plan countdown) · Live Activity for a trip · Siri ("Find a gem near me", "Start my trip") · notifications (sky alert, friend is in, plan tomorrow, friend made it).

## States drawn for every list and page
Loading · empty (no friends yet, no plans yet, no trips yet: each with a photo and one action) · offline · location off · weather unavailable · something went wrong (say what, offer retry).
