# The reel, shot by shot, as Cursive

Rishith's instruction (2026-12-19): break the reel down frame by frame and copy it for the UI. This file is the design. Copy composition, scale, timing and easing. Use our own words, data, colours and artwork; never ElevenLabs' or Bezier's name, logo or texture files.

## What the reel does that we did not

- One thing on screen: a word, the orb, and at most one small line under it. No cards, panels, stat rows, stock photo backgrounds, or text over photos.
- The word is huge: on the phone it spans the width between 20 pt margins.
- The orb is alive: a moving, blurred, richly coloured texture with a dotted mesh inside. It is never a flat dot.
- The background is flat, near-white `#FAF6F6` or near-black `#08070A`. Colour floods the full screen for a moment, then leaves.
- Screens never fade into each other. A circle grows out of the orb and text inverts exactly at its edge.
- Words change by rolling letter by letter in perspective. The letters that stay do not move.

## Second reference: the still look (Rishith, 2026-12-19)

Rishith likes the cover of an "ESG report": a pure white page, one real dried tulip photographed in extreme close-up, cut out with no background, far larger than the page and running off three edges, every vein sharp, deep red against white. In the bottom left corner, two short stacked words in a tall, narrow, regular-weight grotesque, set very tight. Nothing else.

**The reel decides how things move. This cover decides how a screen looks when it is still.**

- **The subject is real and macro.** One cut-out natural thing per place or activity, from a real photograph, razor sharp with rich colour and deep blacks: fern frond, wet leaf, moss, bark, wildflower, feather, stone. Green for Run, red-orange for Ride, violet for Hike.
- **The plant is chosen (Rishith, 2026-12-19: "perfect"):** the backlit monstera leaf, https://images.unsplash.com/photo-1775149723915-94270cef3d66 . Every plant after it matches its light: lit from behind so the leaf glows, deep green with near-black veins, a thin warm edge where light comes through, pure white around it.
- **Dreamy light.** Light slowly moves through the leaf as if the sun were shifting behind it, with a very soft bloom into the white at the edges only. The veins stay sharp. No glow outlines, no sparkles, no lens flare.
- Every earlier look (concepts 1 to 6, the forest photo screens, the ribbon runner) is gone. Do not reuse any part of it.
- **It is huge and cropped.** It covers about half the screen, runs off two or three edges, and may pass behind or in front of the type. White stays at least 40% of the screen.
- **The orb is a window onto it.** Small, the orb shows a moving close-up of that same petal or leaf. Where the reel floods the screen with colour, the orb opens and the real thing grows past the edges onto white.
- **No rectangles of photo, no fades over photos, no landscapes with text on top.** Cut-outs only.
- **Type:** tall, narrow, regular weight, tight tracking and leading, two short lines stacked, usually low and left. It replaces the wide grotesque in the reel. Start from Archivo (SIL OFL) at a narrow width. The serif italic stays for a single feeling word.
- **Live run:** the ribbon loop takes its colours and fine veins from the same petal or leaf.

## The look is the ElevenLabs reel, copied exactly (2026-12-19, newest, wins over everything below)

Rishith: the fonts and layout look AI made. Make it nicer and dreamier, an exact copy of the reel's look. The narrow Archivo type, the hairline tables and the annual-report styling are **out**. Keep the information, change how it is shown. Never use ElevenLabs' name, logo, words or footage.

**Type, matched by overlay on the frames.** Two families only:
- A medium-weight, normal-width grotesk with tight tracking, as in "Wait." (frame 55) and "Type it." (884). Never condensed.
- A high-contrast italic serif for the one emotional word on a screen, as in "Plus près." (367), "Go?" (612) and the blue "Hear" (947). One per screen at most.
- Figures in the grotesk, tabular. Small labels in the grotesk too, sentence case.

**Colour:** warm paper `#F7F3F4`, not pure white. Ink `#110C10`. Where the reel is blue, red or violet, ours is a living green: deep `#06281A`, forest `#0B6B45`, leaf `#3FAE6A`, pale `#CFEBD3`, with the reel's red line `#F44426` for "now". A dark version `#04060A` for night runs, as in frame 523.

**The parts to copy:**
| Reel | In Cursive |
|---|---|
| Living orb, cloudy light moving inside, fine dotted contour (300, 461) | The assistant and your effort: its colour and speed follow heart rate. The full stop in the headline is the same orb, small (55) |
| Type changes colour exactly where the orb crosses it (461) | The change from Ask to Route, and from Go to Live |
| Translucent ribbons of fine lines (300, 523, 694) | The hills. Real elevation sets the height |
| Pearl ribbon ring (751) | The material of the 3D runner: pearl glass with soft coloured light in green |
| Soft rings opening (562) | Go |
| Flowing contour lines over colour (367) | The map and the route's terrain |
| Pill choices, dark when selected (300, 461) | Run, Ride, Hike, and every choice in the app |
| Red line and waveform (860, 947) | Now, splits and the heart-rate trace |
| Haze around the orb, letters that fold and blur (612, 183) | Every change of state |

**Information without tables:** one hero number or word, then facts as short, loose groups of plain type with generous space, a number large and its label small and grey under it. More facts come on a swipe or a pull of the sheet, not by shrinking type. No hairline grids, no boxes.

## Rishith's latest direction (2026-12-19), wins over everything else here

- He likes the Ask and Route look: pure white, tall narrow type, the backlit leaf.
- **Do not repeat the leaf.** It appears large on Ask only, and as a smaller part of Route. No other screen shows it.
- **Show much more information.** Every screen answers the runner's real questions, with lots of statistics.

### How to show a lot and stay premium

- Set it like the inside pages of a fine annual report: one very large number or phrase, then a dense, exact grid of small type on hairlines. Big against small does the work, with strict alignment and white space around groups.
- The data is the picture: elevation, pace, heart rate and splits drawn large and precisely, edge to edge, in green, near-black and one warm accent. The reel's waveform, ribbon and red scrub line are the language for these charts.
- Still banned: card boxes, rows of three identical stats, icons beside every label, photo backgrounds, glow.
- Frosted glass only for things that float: the map controls and the pull-up sheet.

### Live, revised by Rishith (after seeing the information version)

- Pace and distance are the two huge numbers, side by side or stacked, about equal.
- **A 3D person made of fading liquid glass runs on the screen, at your pace.** This replaces the earlier ban on runner figures, for this figure only. It has to look like a film render, never like AI.
- The hills become dreamy and wavy: long soft flowing strands, like silk in slow wind, that the runner moves over. The real elevation still sets their height.
- Keep the other facts, smaller. Keep the next turn and the big pause button.

**The runner:** a real, anatomically correct body, a real recorded human run, physically based glass. Clear at the leading edges, frosting and then dissolving into strands behind, which join the hills. Lit softly from behind on white, with green picked up from the hills. Running clothes and shoes as glass folds, hair, a real face turned away or softened. No smooth mannequin head, no bubble, no rainbow edge, no neon.

### What each screen must show

| Screen | Content |
|---|---|
| **Ask** | The phrase and leaf, plus: weather now and the best hour to go, how recovered you are and why (sleep, resting heart rate), miles this week against your usual, next calendar event |
| **Route** | Name, distance, time, climb, steepest part, surface, shade, weather while you are out, water and toilets, finish time; full elevation profile; a real map one tap away; two other routes to compare |
| **Go** | Target pace and heart-rate zone, first turn, GPS and watch status, the big Go |
| **Live** | Distance huge; time, current and average pace, heart rate and zone, climb, cadence, distance left, finish time; next turn; elevation profile with your position. Swipe for splits, then map |
| **Summary** | Splits for every mile; pace, heart rate and climb on one shared axis with the scrub line; bests; effort against your usual; what to do tomorrow |
| **Progress** | Weeks and months, trends for pace at the same heart rate, time in zones, shoes' mileage |

Live keeps its three most important numbers readable at arm's length, with at least 7:1 contrast. Numbers must agree with each other: distance, time and pace have to multiply out.

## Shot map

| Reel frames | Reel | Cursive screen | What it does |
|---|---|---|---|
| 1-26 | White strand waveform on black | **Listening** | The strands are your voice, live from the microphone |
| 27-40 | Waveform collapses to a white disc that floods | Listening to Ask | You stopped talking |
| 40-80 | "Wait." with the orb as the full stop | **Ask:** "Run." | What it understood |
| 80-105 | Orb slides into the word as a letter | "Run." becomes "3.0 mi" and the orb is the zero | Distance understood |
| 105-180 | "Slower": the o pulls away and leaves a long shaded trail | **Distance control** | Drag the zero: the trail stretches and 3.0 becomes 3.5, 4.0 |
| 180-235 | Black disc opens from the orb, text inverts | Confirm | Tap the orb |
| 235-325 | Orb fills the centre, dotted mesh inside, thin strands behind, three small choices below | **Route** | The mesh is the route's real terrain; the choices are Run, Ride, Hike, or three routes |
| 325-430 | Pill slides and stretches; its colour floods the screen with contour lines and a serif italic word | Change activity | Run is green, Ride is red-orange, Hike is violet dusk. The lines are real map contours |
| 430-500 | Flood shrinks back to the orb, the word inverts across its edge | Route chosen | Name of the place across the orb |
| 500-560 | "Go." on black, orb full stop, strands, tiny meter with [whispers] | **Ready:** "Go." with [easy] | The small meter is today's effort, from sleep and heart rate |
| 560-585 | Rings burst out of the full stop | Start | Tap Go |
| 735-780 | The O fills the screen and becomes a ring | Start to Live | |
| 751-870 | Ring loosens into a ribbon loop | **Live run** | The loop is your route's shape. It flows at your cadence and its colour is your effort. One huge number in the middle: 1.42. Swipe changes which number |
| 870-905 | Loop opens into a wave crossed by a red line and a waveform | **Stats** | The wave is your run; the red line is where you are looking. Drag it to read pace, heart rate or climb |
| 905-990 | "Type it." typed at the red line | Summary: "Ran it." | Typed as the trip saves |
| 925-960 | "Type" rolls over to "Hear" in blue serif italic | "Ran it." rolls to "Felt *easy*." | How it felt; tap to correct it |
| 990-1045 | The red line splits into two bars | **Pause** | The live line splits into the two pause bars |

On the live screen the main number is at least 96 pt, with at least 7:1 contrast, and pause is a large target.

## Working method

1. Rebuild the reel's own still at the named frame first, at the same position and scale, next to the original. Only when the two match in weight, size, spacing, texture and colour depth, swap in our content.
2. Then match the motion, frame number against frame number at 60 fps, with the easings in [reel-analysis.md](reel-analysis.md).
3. Compare by overlay, not by memory. Send the lead the pair: reel on the left, ours on the right.

## Type

One neo-grotesque, medium weight, tight tracking, and one sharp serif italic for a single feeling word. Choose by overlaying letterforms on frames 60, 260, 365 and 590. A tiny monospace only for the [easy] meter label.
