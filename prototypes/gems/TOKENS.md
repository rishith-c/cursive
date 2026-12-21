# Cursive · Swift design tokens

**Current direction** · Rishith chose [A3 direction 3](../../docs/sky-directions.png). Use [the A4 path](path.html) for the six review screens. One navy action, one quiet text action, one plain text chip style and the native iOS switch. The Discover ask field takes the primary position.

Use [the approved place page](../../docs/look-standard.png), pairing 03, and [feel.md](../../docs/feel.md). The reference canvas is 393 × 852 pt. Values below are points at the default content size. Apply Dynamic Type to text and let rows expand.

## Type

| Style | Family | Weight | Size / line |
|---|---|---|---|
| Photo title | Manrope | 700 | 34 / 40 |
| Section title | Manrope | 650 | 24 / 30 |
| Reading and actions | Inter | 400, 550 for actions | 17 / 24 |
| Supporting text | Inter | 400 | 15 / 20 |
| Captions | Inter | 400 | 13 / 18 |

Use sentence case. Use tabular digits for the changing time. Apply tracking of −0.04 em to titles and −0.012 em to reading text. Use native TTF versions of the same fonts for Swift, with their OFL notices. Web specimens use WOFF2.

## Layout

- The only gaps are 4, 8, 12, 16, 24, 32, 48, 64. Use 24 horizontal margins. Use 32 between sections, 12 below headings, 16 between rows. Rows have a minimum height of 56. Minimum hit area is 44 × 44.
- Photos and cards have radius 28. Small tiles use 20. Pills have a continuous half-height radius. Frosted circle controls are 44, inset 24 and 8 below the status area. Icons are 22 with rounded caps and 1.85 stroke, aligned to the first text line.
- Action bar has a quiet leading action and one trailing filled pill. Label stays on one line at 17 or larger. Pill height is 56, horizontal padding 28, minimum width 148. Leave 16 above and 12 above the home indicator. Inset scrolling content by the bar height plus 24. Use a soft fade and preserve bottom safe area. At accessibility sizes move the secondary action into content and give the primary action the full usable width.
- Discover, Map, Plans and You share a flat tab bar 24 from the edges. Show selection in bold navy on paper. Use plain 44 pt portraits.

## Colour and material

| Token | sRGB |
|---|---|
| Paper | #FFFEFA |
| Ink, CTA and selected text | #142B48 |
| Secondary | #545D68 |
| Hairline | #152E48 at 12% |
| Route | #F25717 with warm white casing |
| Golden light | #D6973E |

Keep the page flat warm white. Confine grading and the fade to the hero photo. Hero image is cover-cropped behind the status bar. Begin blur below the subject, rising to 10–14 pt around the title. Fade the photo between 72% and 95% of its height. Add neutral ink behind white labels until contrast reaches 4.5 to 1. Frosted buttons use white at 53%, a 1 pt white 47% edge and 20 pt background blur. Respect Reduce Transparency with opaque fills.

## Relief and touch

| Skin | Low | Mid | High | Sky | Horizon |
|---|---|---|---|---|---|
| Sage | #506E57 | #DBCE9E | #FFF9EE | #ABC9CE | #F8EFDA |
| Clay | #824831 | #E29469 | #FFE4C8 | #E6AF91 | #FFF2DE |
| Snow | #607888 | #C6D6DB | #FFFEFD | #9FBACF | #FDFBF6 |
| Night | #142630 | #486073 | #ABBDC0 | #142438 | #5A7281 |
| Blueprint | #184577 | #337BB6 | #9DDADF | #20639A | #88B6CE |

- Build the mesh from the credited elevation samples. One directional light, height ramp, fine 12 m contours and soft terrain shadows. Cloud level and route must come from real data for a real outing. Orbit with one finger, zoom with two. Use a more vertical camera for filtering and a close summit view on the trip.
- On [Sky](path.html#sky) set the time in Manrope 700 at 56/64 with tabular digits. Scrubbing changes time, verdict and photo grade together. Show a continuous sky strip, one thin line with the forecast window and a plain rating below each day. Mark selection with weight. Give the strip an adjustable accessibility action and speak the day and time. Keep park access constraints separate from weather.
- Use interruptible springs with 0.35–0.50 s response and 0.8–0.9 damping fraction. Press to 97%. Hold 0.6 s for join, create, start or finish. Early lift cancels. Preserve a single accessible confirm action.
- Expand the tapped photo in 0.50 s, transfer the title, lift the query in 0.44 s and stagger results by 0.064 s. Fold the ticket in 0.50 s. Tear each stub in 0.52 s. Fill votes in 0.42 s. Draw the flight over 1.6 s, reveal stitching over 1.24 s, turn the postcard in 0.54 s. Reduce Motion uses a 0.14 s dissolve.
- Native feedback uses a detent per hour, rising hold, single commit, summit impact and stitching. No scroll haptics. Use only licensed or supplied recordings. The browser demo is silent.
