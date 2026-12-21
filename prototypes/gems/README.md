# Cursive · hidden gems

**A13 edge colour** · [Nine-phone sheet](../../.concepts/gems/A13-edges.png) · [Live comparison](a7.html?sheet&set=path13) · [A12 reference pairs](../../.concepts/gems/A12-path.png)

1. [Moment](a7.html?set=path13&look=1) uses A8 option 2 and the sunrise palette for the best hour at East Peak.
2. [Photo](a7.html?set=path13&look=2) samples the last 48 pt of the visible crop in five equal sections, from left to right. Each section fades towards the same neutral paper. This is also the updated side of [A12](a7.html?sheet&set=path12).
3. [Photo + moment](a7.html?set=path13&look=3) uses [licensed sunrise illustrations](../../docs/media.md) by Cedric Letsch, Taisia Karaseva and Ronan Furuta. The edge colours blend into the sunrise palette before fading to paper. Use [Place](a7.html?set=path13&look=3#place) or [Plan](a7.html?set=path13&look=3#ticket) to jump straight to either example.

The colour stops and photo crops are in `path12.css` and the shared controls are in `buttons.css`. All new variants leave 24 pt above the floating controls. The historical white-base phones on A12 retain their original clearance and low contrast on the city and ticket title. Both sides use the chosen A10 QR ticket with an inert demo link.

Run `node prototypes/gems/path12.cjs --a13 --preview` with Chrome, Playwright, sharp and pngjs. Omit `--a13` for A12. Check the previews in `/private/tmp` before rerunning without `--preview`. The renderer checks crop samples, visible text contrast, tap targets, the space above controls and the final PNG against the review.

**A11 sky preview** · [Four screens and Add](a7.html?sheet&set=daylight) · [Slim strip](a7.html?set=daylight&look=1) · [Sun path](a7.html?set=daylight&look=2) · [Sky wash](a7.html?set=daylight&look=3)

Drag the timeline or use the left and right arrows for one-minute changes. The three directions use an illustrative January sky over Mount Tamalpais, with sunrise at 7:26 AM, sunset at 5:05 PM and low cloud clearing by 9 AM on Saturday. The timeline extends an hour beyond civil twilight on both ends. Sky colours use estimated sun elevation and sample cloud layers. The licensed photos illustrate changing conditions. Use this time previews the choice without creating a plan. Run `node prototypes/gems/daylight.cjs` with Chrome, Playwright and pngjs to write `/private/tmp/A11-sky.png` and check control geometry, time, day and place-label contrast.

**A9 and A10 previews** · [Save from a Reel](a7.html?sheet&set=reel) · [Invite tickets](a7.html?sheet&set=qr)

Try [finding a place](a7.html#finding), [the carousel](a7.html#swipe), [the floating card](a7.html#floating), [manual search](a7.html#manual), [Saved](a7.html#reelSaved) and [empty Saved](a7.html#reelEmpty). The comparison shows a keyboard illustration. The single-screen version uses a text input. Search filters four local examples. The Reel, source links, save confirmations, forecasts and link-only action are simulated. Plan it opens the existing East Peak example. No Instagram data is fetched. The [landscapes and portraits](../../docs/media.md) are licensed illustrations.

The selected QR ticket uses a locally generated ReportLab version 2-L symbol with an inert sample URI. A10 option 0 preserves the previous design for comparison. Run `node prototypes/gems/reel.cjs` with Chrome, Playwright and pngjs to check the flows and write `A9-reel.png` and `A10-ticket.png` to `/private/tmp` for review.

**A8 colour review** · [Eight-phone sheet](../../.concepts/gems/A8-buttons.png) · [Scrub the four skies](a7.html?sheet&set=buttons) · [Restored white path](a7.html?sheet&set=path)

Column 0 preserves the approved white preview. Columns 1–3 share black and white controls. Compare plain paper, a sunrise gradient behind the title, and colour confined to small details. The sky strip covers 5–11 AM. Its colours use the existing fog, sun, forest and bridge photos.

Run `node prototypes/gems/buttons.cjs --preview` with Chrome, Playwright and pngjs. Inspect `/private/tmp/a8-buttons-check.png` at full size, then rerun without `--preview` to export A8. The renderer checks the baseline, 393 × 852 layouts, control counts, tap targets, sunrise text contrast, time scrubbing and drift from the preview.

**A6 fade review** · [Four-phone comparison](../../.concepts/gems/A6-frost.png) · [Live comparison](path.html?sheet&frost)

1. A4 place page, original gradient.
2. Glass edge. The photo reaches 164 pt into the content. Blur increases to 34 px under a 55% warm tint.
3. Full glass. The hill photo extends under the rows. A 42 px blur and 46% warm tint start around the title. A colour adjustment brings out the olive and gold in the hill.
4. The same full glass over sunrise, with a 51% tint and dark text. Scrub the sky strip to change the photo grade.

Run `node prototypes/gems/frost.cjs` with Chrome, Playwright and pngjs to check tap sizes, sample contrast behind the text at the displayed time, verify the A4 crop and render just A6.

**A5 review** · [Eight-phone sheet](../../.concepts/gems/A5-fix.png) · [Live comparison](path.html?sheet&fix=A)

- Compare [Discover A](path.html?fix=A) with [Discover B](path.html?fix=B). A shows an upcoming plan and a floating text bar. [Without a plan](path.html?fix=A&noPlan), the news and Join disappear. B shows saves on the gem and puts Plans and You in the photo header.
- The [navy ticket](path.html?fix=A#ticket) keeps the interactive terrain. The route uses #FF8F4D sampled from the sunrise photo.
- Compare [7, short frost](path.html?fix=short#place) and [8, tall frost](path.html?fix=tall#place). Both use overlapping 2, 6, 14 and 28 px blur masks with a separately masked warm-white tint. The two homes and ticket use tall frost for review.

Run `node prototypes/gems/fix.cjs` with Chrome, Playwright and pngjs. It checks the buttons and tap areas, samples the background behind text, exercises Join and the flight, and verifies the three A4 crops pixel by pixel. The prototype uses sample people and local navigation. Map, filters and profile remain placeholders.

**A4 review** · [Try the six screens](path.html) · [Comparison sheet](../../.concepts/gems/A4-path.png) · [Jump to Sky](path.html#sky). Rishith chose A3 direction 3. Its original crop sits at the far left beside the six new phones. With Playwright and Chrome installed, run `node prototypes/gems/path.cjs` to check the controls, layout and interactions and render this sheet only.

Press Return in Discover or tap the mic for the sample request. Open the first result and tap Plan it. Compare days, drag the sunrise strip or use the arrow keys, then hold Use this time for 0.6 seconds to make the ticket. Keyboard activation works without holding. Tap Invite friends and select individuals or a crew. Weather, timing and people are illustrative. The preview sends no messages or notifications. On browsers without native switch support it shows a visual fallback.

## Earlier Sky studies

 [A3 side by side](sky.html) · [Review sheet](../../.concepts/gems/A3-sky.png). Run `node prototypes/gems/sky.cjs` to check the three controls and render only that sheet. The left image is the actual third screen cropped from the approved type comparison. The other three panels use sample weather windows. The scene uses AWS elevation samples, the section is schematic and the photograph's tint is illustrative. Available park hours are separate from forecast windows. Switches use native Safari support where available and a Chromium preview fallback.

## Earlier A2 studies

The earlier circular clock treatment and recording are superseded. The A4 path above supersedes the earlier control styling.

Open [Discover](index.html) on a 393 × 852 viewport. [Screen register](SCREENS.md) · [photo credits](../../docs/media.md#cursive-hidden-gems). See [Swift tokens](TOKENS.md). Run `node prototypes/gems/render.cjs` with Playwright and Chrome installed for the sheets. Run `node prototypes/gems/record.cjs` with FFmpeg for the silent walkthrough. Output goes to `.concepts/gems/`. Append a group to the render command for an individual sheet. `?sheet&board=plan` displays the ticket group. The interactive version uses URL fragments, for example [dial](index.html#builder), [ticket](index.html#ticket), [RSVP](index.html#guest) and [summit](index.html#summit).

Hold to make a plan, join or start. Early release cancels. Drag the hour ring, orbit the mountain, swipe a Story design or turn the patch. The illustrated route never uses live location. The walkthrough seeks the DOM and WebGL frames at 30 fps and compresses the sequence for design review. It does not measure device frame rate.

The fixture answers “a peak above the clouds for my Insta” with one outing. The [state park](https://parks.ca.gov/?page_id=471) lists the 7 AM opening and paid parking. [Friends of Mt Tam](https://www.friendsofmttam.org/wp-content/uploads/Plank-Walk-Brochure2015-05-01.pdf) describes the rocky 0.3-mile Plank Walk. [Mill Valley sunrise](https://sunrisealmanac.com/us/california/mill-valley/2027/january/) is the reference for January 2. The Mount Tam photos represent the area at different times of day.

The other times, climb, distance from town, forecast, social data, illustrative trail and tracking stats are sample content for visual review. Do not use this mock for navigation. The 7-day trial and prices are draft product copy. All functions are local previews.
