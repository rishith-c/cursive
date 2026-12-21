# Cursive · hidden gems

[Open Discover](path.html) · [Six-screen path](path.html?sheet) · [Sky](path.html#sky) · [Six sun-path states](path.html?sheet&set=daylight) · [Compact Reel list](path.html#matches) · [Reel flow](path.html?sheet&set=reel)

The [design tokens](TOKENS.md) and [screen register](SCREENS.md) follow the [selected designs](../../docs/gems.md). Discover, Place and the ticket use the photo and the light at the chosen moment. The default crops and colour samples are in `path12.css`. The photo credits are in [media.md](../../docs/media.md).

## Try the prototype

Use a 393 × 852 viewport. Press Return in Discover for the example request, open the first result and tap Plan it. Drag along the sun path or use the arrow keys. Hold Use this time for 0.6 seconds or activate it with the keyboard. The ticket follows the selected day and time. Invite friends previews individual and group selection. The QR contains an inert demo link.

The January example uses sunrise at 7:26 AM, sunset at 5:05 PM and low cloud clearing by 9 AM on Saturday. Daylight colours use estimated sun elevation and sample cloud layers. The example disables planning before 7:20 AM and after last light. These times, images, forecasts and people are illustrative. No messages or alerts are sent.

Start at [Finding](path.html#finding), confirm a place or choose [manual search](path.html#manual). Search filters four local samples. Compare [Saved](path.html#reelSaved) and [empty Saved](path.html#reelEmpty). The grey Reel, keyboard on the sheet, saved links and confirmations are simulated. Plan it opens the East Peak example. The prototype makes no Instagram requests.

## Check the screens

From the repository root, use Chrome and Node with Playwright, sharp and pngjs available.

- `node prototypes/gems/path.cjs` checks the photo samples, text contrast, targets, controls, bar clearance and flow through Invite.
- `node prototypes/gems/reel.cjs` checks the compact picker, manual search, saving and opening a plan.
- `node prototypes/gems/daylight.cjs --preview` checks six Sky states and writes `/private/tmp/a14-sky-check.png`. Inspect each phone at full size, then rerun without `--preview`. The export to `/private/tmp/A14-sky.png` requires a pixel-identical preview.

## Archived comparisons

The original renderers for the comparison pages belong to revision `e15be5f`. Use the PNGs for reference. Older page links now open the selected prototype.

[A13 edges](../../.concepts/gems/A13-edges.png) · [A12 path](../../.concepts/gems/A12-path.png) · [A11 Sky](../../.concepts/gems/A11-sky.png) · [A10 ticket](../../.concepts/gems/A10-ticket.png) · [A9 Reel](../../.concepts/gems/A9-reel.png) · [A8 buttons](../../.concepts/gems/A8-buttons.png) · [A7 path](../../.concepts/gems/A7-path.png) · [A6 frost](../../.concepts/gems/A6-frost.png) · [A5 fixes](../../.concepts/gems/A5-fix.png) · [A4 path](../../.concepts/gems/A4-path.png) · [A3 Sky](../../.concepts/gems/A3-sky.png)

## Earlier A2 studies

The earlier circular clock treatment and recording are superseded. The current path above supersedes the earlier control styling.

Open [Discover](index.html) on a 393 × 852 viewport. [Screen register](SCREENS.md) · [photo credits](../../docs/media.md#cursive-hidden-gems). See [Swift tokens](TOKENS.md). Run `node prototypes/gems/render.cjs` with Playwright and Chrome installed for the sheets. Run `node prototypes/gems/record.cjs` with FFmpeg for the silent walkthrough. Output goes to `.concepts/gems/`. Append a group to the render command for an individual sheet. `?sheet&board=plan` displays the ticket group. The interactive version uses URL fragments, for example [dial](index.html#builder), [ticket](index.html#ticket), [RSVP](index.html#guest) and [summit](index.html#summit).

Hold to make a plan, join or start. Early release cancels. Drag the hour ring, orbit the mountain, swipe a Story design or turn the patch. The illustrated route never uses live location. The walkthrough seeks the DOM and WebGL frames at 30 fps and compresses the sequence for design review. It does not measure device frame rate.

The fixture answers “a peak above the clouds for my Insta” with one outing. The [state park](https://parks.ca.gov/?page_id=471) lists the 7 AM opening and paid parking. [Friends of Mt Tam](https://www.friendsofmttam.org/wp-content/uploads/Plank-Walk-Brochure2015-05-01.pdf) describes the rocky 0.3-mile Plank Walk. [Mill Valley sunrise](https://sunrisealmanac.com/us/california/mill-valley/2027/january/) is the reference for January 2. The Mount Tam photos represent the area at different times of day.

The other times, climb, distance from town, forecast, social data, illustrative trail and tracking stats are sample content for visual review. Do not use this mock for navigation. The 7-day trial and prices are draft product copy. All functions are local previews.
