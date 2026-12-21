# Motion, the group plan and sharing

Rishith, 2026-12-20: add meaningful, Apple-quality animation; make the group plan and sharing amazing.
This adds to `screens.md` and `gems.md`; the look stays `look-standard.png`.

## Motion: every animation explains something

Rules
- Nothing moves for decoration. Each motion answers "where did that come from", "what changed" or "what did my touch do".
- Springs, not timed curves (response 0.35 to 0.5 s, damping 0.8 to 0.9): they can be interrupted and reversed mid-way by the finger.
- A haptic goes with every moment that matters (detent, sent, friend joined, summit).
- Nothing loops while you read. Only the route flight and the patch run longer than 0.6 s.
- Reduce Motion on: the same moments become cross-fades; nothing is lost.
- 120 Hz on the phone; a dropped frame is a bug.

The moments
| Where | What moves | What it tells you |
|---|---|---|
| Discover to place | The photo you tapped grows into the page header; the title rides with it | This page is that photo |
| Scrolling a place | The header photo stretches on pull, blurs and darkens as text passes, the title settles into the bar | Where you are on the page |
| Ask | Your sentence lifts to the top; three places are dealt out, each tinted by its own photo; the sky ring fills to its chance | It understood, and how sure it is |
| Sky Dial | Dragging the ring changes the whole sky behind the page from dawn to noon to dusk; a cloud layer rises and falls against the peak's outline; a click at each hour | When the peak is above the clouds |
| Plan it | The place page folds down into a ticket with a perforated edge | A plan is a real thing you now hold |
| Invite | A stub tears off the ticket for each friend and flies to their face | Who got one |
| Friend says yes | Their face slides onto the ticket and into a car seat; the "who's in" ring grows | The group is forming |
| Day vote | Bars grow as votes land; the winner settles and the Sky Dial turns to it | What the group chose |
| Route flight | The camera flies the trail from the car park to the summit on 3D terrain | What the day will be |
| Live trip | Friends' faces move on the mountain; the climb line draws along the elevation profile | Where everyone is, how far is left |
| Summit | The patch stitches itself, thread by thread, with a stitch-rhythm haptic | You earned it |
| Summary | The postcard turns over to show the route on its back | The trip is now a keepsake |
| Buttons | Press sinks 3%, release springs back; the green pill fills left to right while sending | Your touch landed |

## The group plan: one live ticket everyone holds

1. **Live ticket.** The plan page is shared and updates for everyone at once: who is in, the day, the cars, the list.
2. **One-tap answer.** In, Maybe, Can't, from the invite or the notification. Later: a web link so friends without the app can answer by name, then get the app.
3. **Day vote with the sky.** Each option shows its above-the-clouds chance ("Sat 6:50, good" beside "Sun 6:51, poor"), and Cursive marks the one it would choose.
4. **Cars and seats.** A driver offers seats; friends tap a seat. The ticket shows who rides with whom and when each car leaves.
5. **Who brings what.** A short list (headlamp, snacks, speaker, blanket); tap to claim. Cursive pre-fills it from the place and the hour.
6. **The night before.** One message to the group: the sky update, when to leave, what to wear.
7. **On the day.** Opt-in live location, only for people in the plan, only until the trip ends: "Maya is 10 minutes from the car park", "everyone's here".
8. **One shared album.** Everyone's photos from the trip land in one place; the trip film uses all of them.
9. **Crew patch.** Everyone who came gets the same patch with the crew's names stitched under it.
10. **Crews.** Save the group ("Sunrise crew") and invite it again in one tap; a count of trips together.

## Sharing: made to be posted

1. **Trip film** (vertical video): the 3D flight with your real route, everyone's photos pinned on it, the patch at the end.
2. **Four card styles:** postcard, ticket stub, patch on fabric, numbers over the photo. One swipe to change; "hide the place" on each.
3. **Invite card for Stories:** "Sunrise at East Peak, Saturday. Who's in?" with a link sticker to the plan.
4. **"Plan this"** on any friend's trip: copies their plan with your own day and people.
5. **A code on the ticket** to join in person by pointing a camera at it.
6. **Live Activity** during the trip that friends in the plan also see.

Needs Rishith later: a web address for invite links and their previews in Messages; the paid developer account for
join-without-installing; a Meta developer app id to post straight to Instagram Stories with a sticker.

## New screens (added to the list in screens.md)
| # | Screen | Main action |
|---|---|---|
| 36 | Day vote (inside chat and the ticket) | Vote |
| 37 | Cars and seats | Take a seat |
| 38 | Who brings what | Claim |
| 39 | Shared album | Add photos |
| 40 | Crew | Invite the crew |
| 41 | Share styles | Share |

## 3D terrain is a designed digital model, not satellite photos (Rishith, 2026-12-20)

He saw the raw satellite terrain in the built app and asked for "digital 3D images to make it look nice".
- Every map-like picture in Cursive is **our own 3D relief model** of the real mountain: a clean matte surface shaded
  sage green to warm sand to pale rock by height, soft light from one side, fine contour lines, long soft shadows,
  the route as one warm line, friends as faces standing on it. The look is Astra's relief drawing in A2-discover
  ("Nearby") and A2-plan (plan page), made real.
- **The cloud sea:** a soft translucent cloud layer sits at the forecast cloud height, so the peak visibly rises
  out of it when the chance is good and drowns when it is poor. Turning the Sky Dial raises and lowers it.
- Used for: the place page when no great photo exists, the plan's route flight, the live trip, the friends map,
  the summary postcard, share cards and the trip film.
- Built in SceneKit or RealityKit from real elevation data (Terrain Tiles open dataset on AWS, terrarium PNG;
  credit its sources on the credits screen). Apple's satellite imagery is no longer shown anywhere; Apple Maps is
  used only for driving directions.
- Other 3D objects in the same style: the patch, the ticket, the globe of friends.
