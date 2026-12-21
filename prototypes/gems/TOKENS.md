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
- Map stays beside Filters in Discover. The original 60 pt capsule with 32 pt side margins and a 25 pt bottom inset was a drawing for a single phone. Apply the placement rules below when implementing the bar.
- The search field leads Discover. When friends are going, show the stacked portraits, one line of news and Join. Omit the row otherwise. In Who’s coming use 52 pt circles with 15/20 labels 8 below. Add shares the same baseline and has white fill, a 1 pt ink outline and a 24 pt plus.

## Bottom navigation · iPhone

1. **Keep three destinations stable.** Discover, Plans and You each own their navigation history. Keep the same order, including on empty tabs. Keep actions within their destinations. Use short, visible labels and expose selection to VoiceOver. [Apple HIG · Tab bars](https://developer.apple.com/design/human-interface-guidelines/tab-bars)
2. **Place the bar low and centered.** The middle and lower display tend to be easier to reach one-handed. Spread taps across equal cells and keep end labels inset. Test opposite corners with either hand on small and large phones. There is no universal thumb distance. [Apple · Designing for iOS](https://developer.apple.com/design/human-interface-guidelines/designing-for-ios) and [one-handed reach study](https://doi.org/10.1080/10447318.2018.1554320)
3. **Respect the live bottom safe area.** Anchor the interactive capsule inside it and keep the home indicator and swipe-up path clear. Do not draw a second indicator. Recalculate after rotation and keyboard or size changes. A18 illustrates a 34 pt inset on one portrait device. The built bar adds 12 pt, while the options explore 0–8 pt extra. These are Cursive choices. [Apple HIG · Layout](https://developer.apple.com/design/human-interface-guidelines/layout) and [Gestures](https://developer.apple.com/design/human-interface-guidelines/gestures)
4. **Give every tab at least 44 × 44 pt.** The full cell responds. Expand for larger type, preserve readable labels and use more than colour to identify the selection. Check contrast on both light paper and dark photography. Use opaque material with Reduce Transparency. [Apple HIG · Buttons](https://developer.apple.com/design/human-interface-guidelines/buttons) and [Accessibility](https://developer.apple.com/design/human-interface-guidelines/accessibility)
5. **Float above scrolling content.** The iOS 26 tab bar admits content underneath. Minimizing on downward scroll is optional, and reverse scrolling can expand it. Keep the three Cursive tabs available at full size. Clip matte frost and shadow to the capsule. Omit full-width backing, rules, glow and a second scroll-edge veil. [Apple WWDC25 · Build a SwiftUI app with the new design](https://developer.apple.com/videos/play/wwdc2025/323/)
6. **Reserve space for the last row.** Use a bottom [SwiftUI safe area inset](https://developer.apple.com/documentation/swiftui/view/safeareainset%28edge%3Aalignment%3Aspacing%3Acontent%3A%29) with 24 pt spacing and the actual bar height. Count the system inset once. During scroll a photograph can continue behind the bar. Fade only passing text and controls over the 32 pt above it and prevent occluded taps. At rest the last item must clear the whole capsule by 24 pt or more. A18 shows both situations. [Cursive clearance decision](../../docs/gems.md#action-bar-never-covers-content-rishith-2026-12-20-night)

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

## Card frost · A16 option 1

Use [the second column in A16](../../.concepts/gems/A16-fade.png) for the Discover card, tiles and photo rows. Keep the crop aligned through the caption. The page treatment above applies to full-screen heroes. All lengths below are points from the top of the card.

| Crop | Sharp through | Ramp length | Full frost at | Soft / final Gaussian σ | Clip radius |
|---|---:|---:|---:|---:|---:|
| Discover 345 × 337 | 145 | 110 | 255 | 3 / 15 | 28 |
| Tile 166.5 × 220 | 76 | 80 | 156 | 3 / 10 | 20 |
| Plans 345 × 184 | 40 | 72 | 112 | 3 / 12 | 28 |

1. Size to fill and clamp the crop at all four edges, extending by four final σ on each side. Render soft and final copies from the same opaque sRGB crop. Multiply σ by the raster scale. Measure the top of the first text line again after wrapping or a type-size change. End the ramp there and move its start up by the tabulated length.
2. For each pixel of the final blur, convert sRGB to OKLab. With lightness L and chroma C in unit coordinates, use `L′ = max(L, 0.75 + 0.245 × L^1.4)`. Preserve hue. Keep C up to 0.05, then use `C′ = 0.05 + 0.045 × (1 − exp(−(C − 0.05)/0.045))`. This rolls strong yellows off gently. Never increase source chroma. Reduce C′ only as needed to fit sRGB at that hue and lightness. Leave neutral pixels neutral.
3. Let `t = (y − start) / length`. For `S(u)`, clamp u to 0…1 and return `u²(3 − 2u)`. Mix sharp into soft by `S(t/0.65)`, then mix that result into the lifted final blur by `S((t − 0.16)/0.84)` in display sRGB. Keep the varying photo all the way down. A single opaque composite replaces the original. Clip once after compositing to prevent a dark outline. Cache per crop.
4. Test #0B0C0E across every text rectangle at 4.5:1 or better, including the bottom corners of the composite in the luminance check. Run `node prototypes/gems/reviews.cjs 16` and repeat with `16 dark` and `16 white`. The fixtures use grove.jpg and the bright sky of hills.jpg. The implementation is in [a16.js](a16.js) and [review-colour.js](review-colour.js).

## Photo headers and You · A21

Use [A21](a21.html) for the 13 screens in the [theme sheet](../../.concepts/gems/A21-theme.png). This supersedes the old fixed colour examples for these headers. Keep the page paper white. Reuse the plan photo for chat, packing, the ticket and the invite. Keep compact results on paper with 112 × 120 thumbnails, category, distance and height together, and the forecast on its own line. Filters and Saved already fit.

1. Measure the title and subtitle as one block. Anchor its bottom 12 pt above the photo edge. Reserve at least 84 pt for sharp imagery, then 110 pt for A16’s 3 to 15 pt blur and lift, then 6 pt of full frost **before** the first line. The minimum header height is 84 + 110 + 6 + measured block + 12. Grow for multi-line text and Dynamic Type. Round raster row indices to whole pixels. The last 68 pt dissolve into paper. Keep ink text and derive the colour solely from the crop.
2. At 393 pt width, chat, packing and Pro use 280 pt, ticket 288, builder 300, invite 340, sky 352, place 376 and onboarding 566. Keep at least 24 pt between content and the action stack. The ticket uses the local demo QR and the plan’s route. The view and weather values in this sheet are examples.
3. Start **You** with this week’s distance, outings and climb on a single History target with the A19 land. Clip only the 345 × 202 land to radius 28. Leave 12 pt below the land before the title. The caption and History link stay outside the clip. Follow with compact Saved, Been there, Settings and Go Pro rows, then the A18 option 3 floating bar. Saved opens its own tile grid.

## Sun path · A17 option 2

Use the right panel of [A17 final](../../.concepts/gems/A17-final.png). [sunpath.js](sunpath.js) is the reference renderer. These are sRGB inputs indexed by solar elevation in degrees.

| Elevation | −18° | −12° | −6° | 0° | 6° | 12° | 20° | 32° |
|---|---|---|---|---|---|---|---|---|
| Zenith | #081932 | #152F4D | #244A6C | #34638A | #3C79A3 | #347EAE | #206EA3 | #145C99 |
| Horizon | #1B3251 | #555C75 | #D38779 | #FF914C | #FFD689 | #FFF0CF | #DBEDF5 | #B7E3F6 |

1. Map x / (width − 1) linearly to local time. Get geometric solar elevation e for that instant. Convert both palettes to OKLab D65. Interpolate each channel with cubic Hermite splines. The slope at each knot is the difference between its two neighbours divided by their angular separation. Use one-sided slopes at the ends and clamp samples outside the table.
2. Average the spline at e + [−2, −1, 0, 1, 2] × step with weights [1, 4, 6, 4, 1] / 16. **Step is 5° at the zenith and 2° at the horizon.** This softens both blue transitions while preserving the warm horizon. Keep the solar curve, marker, verdict and cloud forecast at the original instant.
3. Define S(t) = u²(3 − 2u) where u = clamp(t, 0, 1). At v = y / (height − 1), mix zenith toward horizon by S((v − 0.12) / 0.89). Mix that result toward OKLab [0.39 + 0.44 S((e + 15) / 24), −0.012, −0.021] by 0.84 × clamp(0.16 low + 0.74 mid + 0.42 high, 0, 1), using fractional cloud coverage.
4. Convert back to clamped sRGB and apply static triangular dither of ±1.4 code values to all three channels together before rounding to bytes. Cache per forecast and size. Scrubbing only moves the marker and updates the readout.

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

## Workout Live Activities

Use [A20](a20.html) to compare distance, moving time and sunrise. Each group shows the Lock Screen, compact and detached minimal islands, then expanded. Hike includes the whole Lock Screen. The wallpaper, clock, camera space and corner shapes illustrate the context. iOS owns the actual chrome.

1. For 393 × 852 portrait, allocate 52.33 × 36.67 pt **per compact side**. Minimal is 36.67–45 × 36.67. Lock Screen and expanded are each 371 wide and 84–160 high. A20 uses 160 and 152 respectively, with at least 14 pt around Lock Screen text. Use the system’s proposed size at other widths. In limited width, collapse to the 28 × 28 symbol and drop trailing text if necessary. See [Apple’s size table](https://developer.apple.com/design/human-interface-guidelines/live-activities#Specifications).
2. Keep the Island black. Use the leading symbol and trailing metric around the camera, then repeat their meaning when expanded. Keep essential content inset. Let the Lock Screen use a custom background. Show at most one main value and two supporting values. Aim for at least 7:1 text contrast outdoors. Check Dynamic Type, Always-On and reduced luminance on device. See [Apple’s Live Activities guidelines](https://developer.apple.com/design/human-interface-guidelines/live-activities).
3. Use a single 48 pt Pause or Resume button in expanded and Lock Screen views. Implement with a `LiveActivityIntent` in the app target. Respect system authentication. Keep compact and minimal free of buttons. A tap opens the current outing, a long press expands the Island. Leave scrubbing, orbit and confirmed finish in the app. See [WidgetKit interactivity](https://developer.apple.com/documentation/widgetkit/adding-interactivity-to-widgets-and-live-activities).
4. Pausing freezes moving time and position. Sunrise follows wall time. Quiet the imagery and change the symbol and wording together. Arrived means the summit was reached while the workout is still active. Tapping opens its summary via `widgetURL`. End the activity when recording ends. The Island disappears immediately and a final Lock Screen summary can remain briefly. See [Apple’s lifecycle guidance](https://developer.apple.com/design/human-interface-guidelines/live-activities#Best-practices).

A20 uses fixed A19 sample values, the same illustrated route and local elevation mesh, and the existing licensed fog and mist photos. The browser exercise simulates Pause and Resume only. Run `node prototypes/gems/reviews.cjs 20` to check geometry, contrast and state changes. The phone context is a browser rendering. Native authentication, deep links and sensor updates require device testing.
