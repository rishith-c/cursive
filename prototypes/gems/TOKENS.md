# Cursive · iPhone design tokens

Use the [live path](path.html), [Sky states](path.html?sheet&set=daylight) and [compact Reel list](path.html#matches). The [decisions in gems.md](../../docs/gems.md) select A13 photo + moment, A11 sun path and A9 compact list. Historic comparison sheets are for context. Measurements are points on a 393 × 852 canvas at the default content size. Allow Dynamic Type and scroll instead of clipping.

## Type

| Style | Family | Weight | Size / line |
|---|---|---|---|
| Photo title | Manrope | 700 | 34 / 40 |
| Selected time | Manrope | 700, tabular | 56 / 64 |
| Section title | Manrope | 700 | 24 / 30 |
| Reading and actions | Inter | 400, 550 for actions | 17 / 24 |
| Supporting text | Inter | 400 | 15 / 20 |
| Captions | Inter | 400 | 13 / 18 |

Use sentence case. Use tabular digits for the changing time. Apply tracking of −0.04 em to titles and −0.025 em to reading text. Use native TTF versions of the same fonts for Swift, with their OFL notices. Web specimens use WOFF2.

## Layout and controls

- Use 24 pt margins and gaps of 4, 8, 12, 16, 24, 32, 48 or 64. Use 32 between sections, 12 below headings, 16 between rows. Minimum row height is 56. Minimum touch target is 44 × 44.
- Use radius 28 on photos, 20 on small tiles. Round photo controls measure 44 with a 22 pt glyph, 1.85 pt stroke, 24 side inset and 8 below the status area. Frost uses 68% white and 20 pt blur. Respect Reduce Transparency.
- Keep one filled action per screen. On paper its fill is ink with white text. On a photo reverse those colours. Use a 345 × 56 continuous rectangle, 16 pt corners, 28 horizontal padding and a single-line 17 pt label. The quiet text action occupies the 44 pt row above. On the reference phone the stack runs from y 728 to 828. Leave at least 24 pt clear above the entire stack, including credits and weather. On other devices measure the actual safe area and controls.
- Float Discover, Plans and You as words in a single frosted white capsule. Height 60, side inset 32, bottom inset 25. Bold the selection. Map sits beside Filters. The scroll view ends 24 above the capsule. Keep the surrounding area clear of backing strips, borders and duplicate indicators.
- The search field leads Discover. When friends are going, show the stacked portraits, one line of news and Join. Omit the row otherwise. In Who’s coming use 52 pt circles with 15/20 labels 8 below. Add shares the same baseline and has white fill, a 1 pt ink outline and a 24 pt plus.

## Colour and material

| Token | sRGB |
|---|---|
| Paper | #FCFCFA |
| Ink and primary action | #0B0C0E |
| Inverse label | #FFFFFF |
| Hairline | #0B0C0E at 12% |
| Route | #FF8F4D |
| Relief from low to high | #1D3856 · #849DB6 · #D5E2EE |
| Relief sky and horizon | #CBDFF0 · #F7FBFF |

Choose a licensed image that matches the selected hour and conditions. Sample five equal horizontal regions across the final 48 pt of its visible crop, before the legibility tint. Interpolate the samples left to right. Blend the edge into the matching sky light and then into neutral paper. Keep the title readable at 4.5:1 or higher and preserve photo detail above the transition.

The sunrise example uses amber #F69B50, coral #DF653C and rose #994A43. The matching hero crops and sampled colours are in [path12.css](path12.css). Blur progressively at 3, 8, 18 and 42 pt. Blend paper over the colour at 12% by 48 pt, 35% by 100, 78% by 164, 96% by 216 and 100% by 260. The plan uses 27% at 48 for its title. Recompute the samples for a different crop. Keep the page below white.

## Sun path

- A single continuous 345 × 112 panel has a 20 pt radius. Calculate the sky colour by solar elevation and cloud cover. Draw the sun’s curve in white at 1.5 pt. A white 16 pt marker grows to 24 while dragging, with a thin guide below. It rides the curve at the chosen minute. The example in [daylight.js](daylight.js) uses sample cloud layers and January light, with 7:26 AM sunrise and 5:05 PM sunset.
- Begin an hour before civil dawn and end an hour after civil dusk. Hour labels are 13/18 below the panel. The forecast interval has a 2 pt underline and a 15/20 caption. Use “Day’s best window” outside the indicated interval so the forecast stays distinct from the selected time. Omit the line when there is no window. Distinguish overcast skies from too little low cloud. Use an explicit dark-hours message when the view is unavailable.
- The wash, photo, time, verdict, marker and accessible value update together. Let the actual sky show through when the clear morning photo takes over. Its top 88 pt average #E2E0F5 in the reference crop. Give the slider an adjustable action. Use plain day names and ratings, bold the selection and use the native iOS alert switch. Keep access restrictions separate from the sky forecast.

## Reel, ticket and touch

- The compact share sheet has a 28 pt top radius, 24 pt side padding, 24/30 title and up to three 76 pt rows with an 84 × 76 photo, name, distance and save mark. A row tap confirms the place. Offer None of these and Save the link only. Keep the sheet in the host app.
- On the plan ticket use the QR of the invite link with “Scan to join”. The prototype QR is a local demo. Keep the quiet zone clear. The chat leads to packing and voting.
- Build the mesh from the credited elevation samples. One directional light, height ramp, fine 12 m contours and soft terrain shadows. Cloud level and route must come from real data for a real outing. Orbit with one finger, zoom with two. Use a more vertical camera for filtering and a close summit view on the trip.
- Use interruptible springs with 0.35–0.50 s response and 0.8–0.9 damping fraction. Press to 97%. Hold 0.6 s for join, create, start or finish. Early lift cancels. Preserve a single accessible confirm action.
- Expand the tapped photo in 0.50 s, transfer the title, lift the query in 0.44 s and stagger results by 0.064 s. Fold the ticket in 0.50 s. Tear each stub in 0.52 s. Fill votes in 0.42 s. Draw the flight over 1.6 s, reveal stitching over 1.24 s, turn the postcard in 0.54 s. Reduce Motion uses a 0.14 s dissolve.
- Native feedback uses a detent per hour, rising hold, single commit, summit impact and stitching. No scroll haptics. Use only licensed or supplied recordings. The browser demo is silent.
