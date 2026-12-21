# Cursive screen register

[Current path](path.html?sheet) · [Sky states](path.html?sheet&set=daylight) · [Compact Reel flow](path.html?sheet&set=reel) · [Design tokens](TOKENS.md)

| Screen | Filled action | Quiet action | Text choices | Switch |
|---|---|---|---|---|
| [6 Discover](path.html#discover) | — | Join, Map, Filters | 3 examples | — |
| [7 Ask results](path.html#results) | Open top pick | Filters | — | — |
| [8 Place](path.html#place) | Plan it | Directions | — | — |
| [13 Sky](path.html#sky) | Use this time | Back | 3 days | 1 |
| [14 Ticket](path.html#ticket) | Invite friends | Add to Calendar | — | — |
| [15 Invite](path.html#invite) | Send in Messages | Copy link | — | — |

Discover also has the search field and three text tabs. Join only appears with a friend’s plan. Sky has an adjustable sun path. Its primary is disabled outside the example’s available hours. Place has three round controls. The ticket has two, an interactive relief and a Scan to join QR.

The [compact list](path.html#matches) shows three tappable rows plus None of these and Save the link only. [Manual search](path.html#manual) filters the local examples. [Saved](path.html#reelSaved) includes the source and suggested time. [Empty Saved](path.html#reelEmpty) teaches the share gesture.

## Archived A2 screens

Every numbered row below has an HTML view at `index.html#key`. The sheet names match `.concepts/gems/A2-<group>.png`. Status **rendered** means layout and sample content are in the prototype. Service-backed actions are previews. The current briefs are [screens](../../docs/screens.md), [feel](../../docs/feel.md) and [group motion](../../docs/motion-group-share.md).

| # | Group | Key | Screen | Status |
|---|---|---|---|---|
| 1 | start | [welcome](index.html#welcome) | Welcome carousel | Rendered |
| 2 | start | [signIn](index.html#signIn) | Email sign in and #code verification | Rendered |
| 3 | start | [setup](index.html#setup) | Photo, name and handle | Rendered |
| 4 | start | [location](index.html#location) | Location explanation | Rendered |
| 5 | start | [find](index.html#find) | Find friends | Rendered |
| 6 | discover | [discover](index.html#discover) | Ask, stories and nearby feed | Rendered |
| 7 | discover | [results](index.html#results) | Three results and #none | Rendered |
| 8 | discover | [detail](index.html#detail) | Place and #relief fallback | Rendered |
| 9 | discover | [photos](index.html#photos) | Place photos and credit | Rendered |
| 10 | discover | [kit](index.html#kit) | Distance, effort and category filters | Rendered |
| 11 | discover | [map](index.html#map) | Nearby map | Rendered |
| 12 | discover | [saved](index.html#saved) | Saved spots and alert switches | Rendered |
| 13 | plan | [builder](index.html#builder) | Sky Dial and group setup | Rendered |
| 14 | plan | [ticket](index.html#ticket) | Live ticket with route flight, QR, packing and chat | Rendered |
| 15 | plan | [invite](index.html#invite) | Friend selection and sharing | Rendered |
| 16 | plan | [chat](index.html#chat) | Plan group chat | Rendered |
| 17 | plan | [plans](index.html#plans) | Upcoming and past plans | Rendered |
| 18 | plan | [guest](index.html#guest) | Guest invitation and RSVP | Rendered |
| 19 | go | [before](index.html#before) | Directions, checklist and sharing choices | Rendered |
| 20 | go | [live](index.html#live) | Live trip, climb and summit countdown | Rendered |
| 21 | go | [summit](index.html#summit) | Summit and stitched patch | Rendered |
| 22 | go | [summary](index.html#summary) | Postcard, terrain and album | Rendered |
| 23 | go | [film](index.html#film) | Vertical film preview | Rendered |
| 24 | go | [share](index.html#share) | Still share with name control | Rendered |
| 25 | you | [profile](index.html#profile) | Profile and passport | Rendered |
| 26 | you | [passport](index.html#passport) | Patch detail | Rendered |
| 27 | you | [friends](index.html#friends) | Friends and requests | Rendered |
| 28 | you | [friend](index.html#friend) | Maya’s profile | Rendered |
| 29 | you | [friendsMap](index.html#friendsMap) | Friends relief view | Rendered |
| 30 | you | [story](index.html#story) | Maya’s Story | Rendered |
| 31 | you | [year](index.html#year) | Annual recap | Rendered |
| 32 | money | [pay](index.html#pay) | Trial, reminder, renewal and plan selection | Rendered |
| 33 | money | [limit](index.html#limit) | Weekly plan limit | Rendered |
| 34 | money | [settings](index.html#settings) | Preferences, subscription, credits and legal | Rendered |
| 35 | money | [alerts](index.html#alerts) | Saved place alerts | Rendered |
| 36 | plan | [vote](index.html#vote) | Day vote with sky chances | Rendered |
| 38 | plan | [packing](index.html#packing) | Shared packing list | Rendered |
| 39 | go | [album](index.html#album) | Shared album | Rendered |
| 40 | go | [crew](index.html#crew) | Saved crew | Rendered |
| 41 | share | [share](index.html#share) | Postcard, #stub, #fabric, #numbers, #poster and #film | Rendered |

## Other views

- **Money** shows #loading, #empty, #offline, #denied, #weather, #error, #emptyFriends and #emptyPlans. **You** includes #emptyTrips. These are reusable state studies. Each data source still needs its own runtime handling.
- **Terrain** compares the fallback hero, ticket, tracking, friends, postcard, film, passport, dial and guest ticket. The WebGL mesh uses real Mount Tamalpais elevation samples. The stylized cloud heights, weather, route and other people's positions are fixtures. Never use them to navigate.
- **Dial** compares 5 AM, 7:26 AM and noon. **Skins** compares Sage, Clay, Snow, Night and Blueprint.
- **Native work pending** includes accounts, permissions, speech, contacts, validated routes, forecast, billing, push, calendar, shared state, camera, deep links, map directions, legal destinations, export and external posting. The QR encodes a mock Cursive deep link. The reminder requires notification authorization and scheduling.
- **Outside this phone prototype** are widgets, Siri, notifications, Live Activity and Dynamic Island, recorded sound and Core Haptics. Do not claim physical-device accessibility or performance results from a browser screenshot.
