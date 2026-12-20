# One anchor through every change
## Motion study for a run, bike and hike app

**Keep the thing the user acted on in view.** A blue full stop travels left and becomes a letter. A coloured disc shrinks into the next full stop. A caret becomes an audio meter. Each transformation explains how the new state relates to the old one. For our app, the strongest candidate for that role is the start point on the route.

| [Frame 183](frames/00183.jpg) · Two letters rolling | [Frame 426](frames/00426.jpg) · One boundary, two inks | [Frame 918](frames/00918.jpg) · Stable suffix |
|---|---|---|
| ![Separate letter windows](frames/00183.jpg) | ![A circle crosses both type and selection](frames/00426.jpg) | ![A word rotates while the suffix holds](frames/00918.jpg) |

### Reading the measurements

I decoded [reel.mp4](reel.mp4) from start to finish, checked all 1,200 presentation timestamps, then inspected [frames/](frames/) in numerical order on twelve numbered 10 × 10 sheets. I compared all 1,199 adjacent pairs in both the source and the JPEG sequence, revisited the transition windows at larger size and tracked individual elements through the overlapping moves. The source is 1916 × 1078 VP9 at exactly 60 fps, 20.000 s. The H.264 copy has the same dimensions, count and rate. The primary measurements use the VP9 source and supplied frames.

- Frames are **one-based**. Frame n starts at (n − 1) / 60 seconds. Shot ranges include both endpoints. A move from pose a to pose b takes (b − a) × 16.667 ms, rounded once. The last frame displays for a further 16.667 ms.
- Coordinates are in **540 × 304 review pixels**, origin upper left, positive y down. Multiply x by 1916/540 and y by 1078/304 for source pixels. Divide by 540 and 304 for layout fractions. Width and height refer to visible ink or mask bounds. A radius is marked R.
- For each pair I used mean absolute change in 8-bit grayscale at native resolution and mean absolute RGB change on the JPEGs. The largest native change is **30.50 at 488 → 489**. Other prominent local maxima land at 13, 33, 73, 99, 180, 202, 256, 280, 331, 346, 421, 509, 562, 655, 726, 751, 780, 819, 844, 922, 1021 and 1105. These are peaks of activity. The table below uses the first and last visible poses of each component, including quieter lead-ins and tails.
- I tracked light/dark bounds, colour separation, row crossings, local contrast and circle contours. Example masks use (R + 2G + B)/4 below 130 for dark ink, above 175 for light, B − R > 40 and B − G > 12 for the blue dot, R − G > 48 and R − B > 36 for red. I excluded unrelated regions and frame borders, fitted circles to remaining arcs and checked occlusions against neighbouring frames. Flat edges are usually readable to 1–2 px and a frame. Blended or clipped edges can shift by 3–8 px and 2–4 frames. After a disc covers the corners its true radius is unknowable.
- **F** marks a cubic fitted to an observed property. **E** marks a reconstruction from visible landmarks, including deformations where no single transform exists. All curves approximate the render. There is no access to the authoring timeline, spring constants, font files or shader. Colour samples use the full-resolution source. App dimensions and timings are proposals.

## 1 · Shot list

The edit reads as a single connected sequence. These boundaries assign every frame to one dominant composition. Motion continues across them.

| Frames | Time in seconds, end exclusive | Composition and action |
|---|---|---|
| 00001–00020 | 0.000–0.333 | Silver lines trace a moving waveform on near-black. Its tall crest travels left as the ends draw inward. |
| 00021–00067 | 0.333–1.117 | A white centre grows over the waveform. A large sans word resolves from pale grey, ending in a textured blue dot. The dot leads, then drifts back. |
| 00068–00109 | 1.117–1.817 | The word slides left and pales. Its dot stretches in flight, opens a hole and occupies the round letter in a longer word. Letters darken from left to right. |
| 00110–00165 | 1.817–2.750 | The word spreads around its centre. The round letter travels right with a long shaded wake while the left pair moves left. The spread reverses. |
| 00166–00187 | 2.750–3.117 | Blue returns inside the hole. First and fourth letters roll upward separately, carrying replacement letters up from below. The other characters close the gaps. |
| 00188–00247 | 3.117–4.117 | A black disc grows behind the blue letter. Type turns light exactly where the disc passes. The whole word enlarges slowly and a blue haze builds behind it. |
| 00248–00307 | 4.117–5.117 | Focus leaves the word and returns on a much larger blue globe. A light field, dotted mesh, fine lateral waves and a three-choice language control resolve in that order, with overlap. |
| 00308–00355 | 5.117–5.917 | Pointer presses the middle choice. The selection stretches across, a warm patch grows inside the swelling sphere, then fills the screen. Fine contours and a large italic phrase appear. |
| 00356–00398 | 5.917–6.633 | Full warm field. Contours flow beneath slowly drifting type. The pointer arcs toward the final choice and the highlight follows. |
| 00399–00461 | 6.633–7.683 | Paper returns at the bottom corners first. A red disc contracts upward. Five Japanese glyphs grow in sequence, crossing its edge in reverse ink. The pointer exits down-right. |
| 00462–00496 | 7.683–8.267 | Characters fold away from the left. The selector sinks. The red disc moves down-right and shrinks while a larger dark disc grows behind it. Fine smoky ribbons emerge. |
| 00497–00545 | 8.267–9.083 | A small white word grows leftward from the red stop. The ribbons undulate behind it. A low waveform and small direction label open below. |
| 00546–00577 | 9.083–9.617 | Concentric violet bands sweep out from the stop. Black italic lettering takes over inside a white centre. A short violet hook begins to grow above the same dot. |
| 00578–00641 | 9.617–10.683 | The hook draws backward into a question mark, fattens and softly changes colour. The italic word continues to enlarge. The lower waveform peaks, then recedes. |
| 00642–00701 | 10.683–11.683 | A red expansion from the dot inverts the word. The italic face straightens and thickens, the hook straightens into a stem and an outline rings the dot. Repeated outlines fan across the red field. |
| 00702–00732 | 11.683–12.200 | A dark point in the round letter grows through its counter. The neighbouring letters, echoes and waveform disappear while that letter expands. |
| 00733–00780 | 12.200–13.000 | The isolated white oval swells, tilts and develops a fold. It becomes a translucent, twisting loop with moving peach and blue highlights. |
| 00781–00803 | 13.000–13.383 | The loop opens into a long horizontal ribbon. A fine dotted centre line becomes vertical audio bars and a red caret. |
| 00804–00828 | 13.383–13.800 | A white iris expands under the caret. Audio bars change polarity. Tiny characters emerge just left of the caret, enlarging as they move away. |
| 00829–00887 | 13.800–14.783 | A typed phrase assembles. The caret moves right, the waveform runs out of room and collapses into a hairline. Near-still ending. |
| 00888–00963 | 14.783–16.050 | The leading word tips away character by character. A blue italic replacement rises from below. The suffix remains legible. A short waveform opens around the shifting caret. |
| 00964–01048 | 16.050–17.467 | The text shrinks and fades left. The meter travels to centre, widens, then retracts to two heavy dark bars formed from the red centre. |
| 01049–01124 | 17.467–18.733 | The bars lead a leftward shift. Two credit names resolve progressively from tiny glyphs with a separator between them. |
| 01125–01200 | 18.733–20.000 | The credit line eases inward. It looks held at normal speed, with a few pixels of residual settling through the last half-second. |

## 2 · Motion ledger

Read each tuple as CSS `cubic-bezier(x1,y1,x2,y2)`. I normalized the measured property and elapsed time to 0–1, solved the cubic x for each time and fitted y by least squares with a small regularizer toward (.33,.10,.67,.90). Curves belong to the named property. For a colour fade, travel is change in local contrast. For a wipe, animate **radius**, since area varies with its square. Fits include interpolated or corner-limited endpoints where noted.

Unless stated otherwise, use 1× local scale, no additional blur, simultaneous onset, no overshoot and no spring. “Soft” below refers to visible spread in the 540-wide image. The most repeatable response is one acceleration and one brake. A second deliberate move often begins while the first is braking.

### From sound to a word and back to a sphere

| Frames | ms | Property and travel | Curve and secondary motion |
|---|---:|---|---|
| 1–22 | 350 | Wave envelope height 194 → 82, 0.42×. Dense crest x216 → 150 by 11. | F height (.61,0,.56,.12). Crest drift E linear (0,0,1,1). Fine lines keep changing phase. |
| 16–27 | 183 | Visible wave width 527 → 165, 0.31×. | F (.47,.16,.69,.68). Width closes late. Centre hides the last strands by 28. |
| 21–45 | 400 | White iris about (270,152), R5 → 310. | F (.33,.11,.66,.87). R61, 156, 251 at 27, 33, 39. Edge spreads about 11 px mid-flight. |
| 29–40 | 183 | Blue seed centre (343,171) → (394,184), about 5 × 3 → 19 × 19. | F x (.16,.27,.34,.98). Width briefly reaches 22 at 37, about 16% over rest. |
| 30–49 | 317 | First word gains about 230 levels of local contrast. Top rises about 10 px while the baseline settles. | F contrast (.43,.30,.52,1). Right strokes trail by roughly 2–3 frames. |
| 40–68 | 467 | Dot x394 → 378, y184 → 182. | F (.16,0,1,.97). Direction reverses without rebound. |
| 67–85 | 300 | Old leading ink loses about 222 levels of contrast. Left extent x138 → about 80. | F contrast (.43,0,.66,.99). Trailing strokes last about 2 frames longer. |
| 68–102 | 567 | Dot (378,182) → (231,166), Δ(−147,−16). Width 20 → 59 → 53, height 20 → 46 → 42. | F x (.52,.12,.58,.79). Fastest near 88, about 8 px/frame. Horizontal stretch, 2–4 px soft ends. |
| 84–104 | 333 | Replacement leading pair gains about 226 levels. First edge x110 → 103 as it clarifies. | F contrast (.25,0,.67,1). Right side follows by 6–8 frames, dark by about 112. |
| 93–110 | 283 | Hole opens 0 → 36 px across the dot at y164. Blue falls below threshold at 103. | F width (0,.14,.52,1). Ring centre reaches x226. A second faint contour is visible by 103. |
| 110–161 | 850 | Line width 352 → 428, 1.22×. Left edge about 99 → 58. Hole centre 226 → 283. | F width (.29,0,.66,.88). Height decreases 77 → 73. A shaded wake extends about 115 px behind the ring. |
| 161–194 | 550 | Width 428 → 336, 0.79×. Ring travels back about 45 px. | F (.49,.02,.44,.81). Wake is consumed by about 189. |
| 166–200 | 567 | Blue core grows from 4 to 57 wide and travels about 44 px left. | F width (.36,.35,.17,.44). It keeps growing to about 76 wide by 247. |
| 166–198 | 533 | First letter rolls. Its top moves y115 → 94 by 180, then clips. New top y164 around 183 → 115. | F outgoing top to 180 (.59,.21,.73,.52), E arrival (.20,.70,.28,1). Feather top and bottom 8–14 px. |
| 172–201 | 483 | Fourth letter rolls through a roughly 60 px cell. Incoming top about y180 at 186 → 136. | E (.48,.03,.30,1). About 6 frames behind first slot. Neighbours translate, with little vertical motion. |
| 188–215 | 450 | Dark iris R28 → about 348 from (239,160), centre drifting about 6 px left. | F (.46,.13,.75,.90). R56 at 193, 120 at 199, 214 at 205. Motion edge about 8–12 px. |
| 215–247 | 533 | Light word width 360 → 406, 1.13×. Centre stays near x270. | F (.21,.31,.74,1). Blue halo becomes visible around 235. |
| 248–259 | 183 | Peak light ink in the left letter drops 251 → 127. Right edge of the last curved stroke moves about 12 px left. | F contrast (.63,0,.53,.81). Edge broadens from about 1 to 11 px by 254. Ghosts disappear by 261. |
| 248–303 | 917 | Corner brightness 8 → 247. The central glow precedes the corner by about 13 frames. | F corner (.28,.03,.31,1). Broad field and foreground resolve independently. |
| 255–261 | 100 | Focus handoff. Small blue form near (229,164), R39, becomes a disc near (270,152), R114, about 2.9×. | E (.55,0,.30,1). Strongest blend 257–259. An exact continuous outline is obscured here. |
| 261–302 | 683 | Right edge x383 → 361, approximate R113 → 91. | F (.27,.67,.58,1). Edge sharpens by 267. Dotted relief appears around 267–275 and side waves around 280–294. |
| 279–307 | 467 | Disc centre y146 → 121, x270. | F (.12,0,.55,.95). About 18 frames after size begins to settle. It gives back about 2 px by 325. |
| 275–308 | 550 | Control centre y281 → 256. Active capsule about 68 × 23 → 80 × 27. Local contrast SD 5 → 98. | F contrast (.52,.17,.46,.94). The selector arrives as the globe rises. |

### Selection, language and tone

| Frames | ms | Property and travel | Curve and secondary motion |
|---|---:|---|---|
| 291–322 | 517 | Pointer first peeks in near (312,303), lands near (284,260). | E tip (.18,.53,.43,1). E press 320–326, 100 ms to about 0.8×, release 326–332, 100 ms to 1×, both (.3,0,.3,1). |
| 308–354 | 767 | Selection centre x192 → 270. Width about 80 → 98 → 84. | F x (.66,0,.44,.93). Stretch leads centre. Colour switches locally through 327–333. |
| 306–333 | 450 | Outer sphere R92 → 160, 1.74×, y122 → 123. | F through 325 (.60,.09,.84,.62), F right edge 311–333 (.56,.13,.76,.50). These are overlapping descriptions of one acceleration. |
| 322–333 | 183 | Warm inset (270,193) R6 → (269,123) R160, constrained by outer disc. | F effective radius (.12,0,.63,.60). Centre travels about 70 up. Soft 5–10 px band. Its lower edge catches the outer edge first. |
| 333–356 | 383 | Warm disc R160 → at least 325, crosses bottom corners last. | F (.27,.25,.63,.83). White lines change from a dot mesh to long contours. |
| 335–359 | 400 | Italic phrase gains about 165 green-channel levels on the left. First edge x80 → about 97. | F local contrast (.23,.04,.42,1). Right trails about 9–11 frames. Slight tilt levels out. |
| 356–398 | 700 | Italic block drifts about (+19,−6), with contour ridges flowing underneath. | E (.36,.05,.63,.90). The contours move independently of the type. |
| 365–407 | 700 | Pointer tip (290,261) → (353,260) via (318,256). | F x (.49,.06,.59,.92). Shrinks 401–407, recovers 407–413, 100 ms each, about 0.8×, same press curve. |
| 390–438 | 800 | Selection centre x270 → 349, width about 84 → 96 → 73. | F x (.65,0,.41,.99). It becomes dark at the passing edge around 424–429. |
| 391–415 | 400 | Italic phrase fades and slides about 30 px right. Upper ink peak 252 → 62 in green. | F peak (.52,0,.55,.63). Right thins first. |
| 399–461 | 1,033 | Warm field retreats to a disc. R325 → 94 near (270,120). | F (.42,.51,.29,1). R242 at 413, 156 at 425, 111 at 437. Edge narrows from about 4 to 1 px. |
| 412–459 | 783 | Five glyphs scale up from small marks near y143. Centre glyph ink height 2 → about 63 from 413. Group spans x93–448 at rest. | F middle height (.25,1,.47,1). About 1–2 frames per onset, more pronounced phase lag in growth. Middle rises about 18 px. |
| 408–460 | 867 | Pointer drifts down-right approximately (+30,+32) and fades. | E (.39,.05,.31,1). Mostly gone by 440. A faint trace survives through 459. |
| 462–489 | 450 | Characters shrink, drop and converge on the moving disc. Left region loses ink 462–477, right 470–485, 250 ms each. Last white traces persist to about 489. | F regional ink loss (.83,.37,.87,1) and (.76,.25,.79,.80). About 8 frames offset. Individual baselines descend roughly 15–30 px with 3–6 px smear. |
| 462–501 | 650 | Selector centre y255 → about 282 and fades under the new footer. | E (.55,.05,.40,1). Residue at 498. |
| 461–528 | 1,117 | Red disc centre (270,123) → (370,169), width 188 → 26, 0.14×. First lifts to y116 at 480. | F x (.63,0,.27,1), width (.66,.21,.18,1), y from 480 (.47,.35,.21,1). The 7 px lift anticipates the travel. |
| 483–496 | 217 | Dark perimeter appears around the red disc. R71 → about 371, origin moving (288,117) → about (334,144). | F (.46,.24,.78,.90). At 489 R191 and about 14 px of edge spread. Ribbons are revealed inside. |
| 497–536 | 650 | White pair width 12 → 176, moving left from x304 to x175. Lower edge descends about 24 px. | F width (.35,.97,.62,.99). Soft horizontal lead around 498–505, then sharp. Red stop holds near x370. |
| 546–578 | 533 | Four expanding bands at (370,169). Outer R16 → about 405. White core becomes visible around 553 and covers the frame in 417 ms. | F outer through 558 (.56,.15,.84,.71). E core (.52,.07,.66,.84). Approximately 2–3 frames per band. Moving boundaries 8–18 px soft. |
| 557–577 | 333 | First word changes from upright light to italic dark. Its left edge moves x166 → 122. | E (.45,.06,.43,.97). Reverse ink at the inner light boundary, right character first. |
| 568–598 | 500 | Violet stroke starts about (370,152), bends right to x444, up to y22 and curls back left to x340. Approximate centreline length 215–235. | F coloured area (.63,0,.34,.98), E stroke length (.45,0,.30,1). Tip thickness about 3 → 26 px. Dot is separate. |
| 575–626 | 850 | Italic left edge x124 → 98, height about 134 → 151. | F x (.15,.46,.63,.91). Right edge stays near 342. |
| 626–642 | 267 | Left edge backs off about 3 px. Violet colour begins fading at the upper left of the hook. | E (.50,0,.70,.56). No blank pause before red. |
| 642–667 | 417 | Red iris R15 → about 405 under the dot. R49 at 648, 144 at 654, 289 at 660. | F (.53,.06,.67,.85). About 14–19 px motion softness. At 652 it is already reversing the right letter. |
| 645–672 | 450 | Curved mark contracts from about 95 to 29 wide, becomes a straight upright stroke. Italic pair thickens and straightens. | E (.47,.02,.36,1). Outer hook pulls left about 50 px. White rim appears around the dot about 666–674, 133 ms, about 3 px thick. |
| 654–726 | 1,200 | Thin nested outlines spread outward to the frame edges behind the solid letters, about 140 px left and 150 right. | E (.22,.62,.46,1) for spread. Repeated contours about 9–13 px apart at 694. Fade during 705–726, 350 ms, E (.45,0,.55,1). |
| 672–700 | 467 | Heavy first letter recoils inward, x124 → 142 with the dot near 370. | F (.51,0,.50,.95). Reverses into the next enlargement. |

**Background motion.** The long waves bend around their anchor. Here are repeatable measurements of that secondary motion. The first three use the strongest local ridge against a vertically smoothed copy. The last two track the lower extent above a brightness of 22 within x8–139. These are local displacements, so applying them as whole-layer pans would give the wrong result.

| Frames | ms | Feature and vertical travel | Curve |
|---|---:|---|---|
| 279–296 | 283 | Thin blue strand at x105, y112 → 105 | F (.54,1,.78,1) |
| 296–330 | 567 | Same strand turns down, y105 → 122 | F (.27,0,.96,1) |
| 353–405 | 867 | Bright contour on warm field at x18, y87 → 111. Lower contours crowd upward at the same time. | F (.33,.57,.60,1) |
| 495–531 | 600 | Left smoky ribbon opens down, y144 → 180 | F (.10,0,.51,1) |
| 531–561 | 500 | Same edge rises, y180 → 143, then the violet front overtakes it | F (.27,0,.55,.39) |

**The lower waveform repeats with a different envelope.** Its outside ends expand symmetrically and the label rises into the same narrow baseline band. Actual bar heights keep varying inside the envelope. Use measured audio levels for a working meter. A cubic controls the reveal only.

| Appearance | Opening travel | Closing travel | Timing |
|---|---|---|---|
| Soft voice | 493–518, 417 ms, width about 73 → 260, y268 → 254 | 540–567, 450 ms, 258 → about 145 then masked out | F open (0,.17,.57,1), E close (.54,0,.48,1). Height around 16. |
| Question | 569–598, 483 ms, width about 125 → 253, y269 → 255 | 625–650, 417 ms, 251 → about 135, up about 14 | E open (.36,.03,.32,1), close (.52,.04,.48,1). Height reaches 28 near 605. |
| Emphasis | 654–680, 433 ms, about 135 → 246, y266 → 255 | 705–733, 467 ms, 243 → about 140 then fades | E open (.30,.12,.29,1), close (.52,.04,.48,1). Height reaches 31 near 686. |

### From a letter to a ribbon, then a caret and credits

| Frames | ms | Property and travel | Curve and secondary motion |
|---|---:|---|---|
| 702–733 | 517 | A speck about (301,116) grows to a dark field, R1 → about 335. Centre shifts to (291,136). | F from 703 (.78,0,.67,.38). Visible growth pauses behind the white stroke. The outer boundary reappears about 722. Fade neighbours 712–730, 300 ms, E (.37,0,.54,1). |
| 702–744 | 700 | Round letter height 141 → 265, 1.88×. Centre moves about (−19,+22). | F height (.65,.03,.78,.91). Keep the counter open. Height crests around 746–748 before falling. |
| 733–767 | 567 | Outer width 168 → 336, 2×. The silhouette broadens after its height peaks. | F (.82,.67,.76,.96). Right flank folds inward, left side pinches. |
| 742–758 | 267 | Mean brightness of lit surface in central crop 234 → 91. Inner contour shifts from oval to rounded triangle. | F brightness (.40,.16,.45,.84). Start shading before losing the recognisable oval. |
| 767–781 | 233 | Folded width 336 → 292. The near edge crosses the opening. | F (.35,0,.75,1). This is a deliberate contraction, about 13%. |
| 781–807 | 433 | Width 292 → 540. Height 208 → 84 at 799, then rebounds to about 110. | F width (.42,0,.25,.87). Left tip x104 → 0. Right x396 → 539. Wave phase continues behind the iris to 829. |
| 786–815 | 483 | Dotted centre grows from a few marks to a roughly 280 px horizontal meter, starting near y152. | E (.35,.08,.32,1). Bars build from the centre. The middle disappears under the white iris, then reappears dark. |
| 789–817 | 467 | Red caret grows symmetrically at x270, 2 → 98 high. | F from 790 (.54,.08,.52,.89). Settles 98 → 81 by 842 over 417 ms, E (.24,.50,.35,1), a 21% height excess. |
| 804–829 | 417 | White iris centred on caret R5 → 310. R42 at 812, 112 at 817, 196 at 821, 271 at 825. | F (.59,.04,.64,.85). About 14 px of spread at 820. Caret stays sharp on top. |
| 816–835 | 317 | First glyph emerges near x245, reaches left edge x128. Height about 11 → 52. | E (.40,.18,.39,1). Following glyphs emerge roughly 3–5 frames apart, suffix visible by 839. |
| 822–872 | 833 | Caret x270.5 → 378.5, +108. | F (.47,.05,.26,.97). Meter runs right. No cursor blink during travel. |
| 835–880 | 750 | Leading edge returns x128 → 158 after extending 30 px past rest. Line finishes around x365. | F (.26,.37,.17,.87). A separate re-centring move. |
| 846–880 | 567 | Meter right edge x539 → 380. Bar height about 27 → 0. | F right edge (.38,0,.54,.87). Tail disappears by 881. Native change stays below 0.15 for 873–887. |
| 888–942 | 900 | Leading word folds up. First cap y118–169 → a thin sliver near y105. New blue first stroke rises from y176 at 902 to y117 by 940. | F incoming top 902–940, 633 ms (.45,.51,.43,.97). E outgoing (.47,0,.43,1). Faint tilt before colour. Four local blue onsets near 902, 906, 912, 918. Last grey trace near 941. |
| 907–958 | 850 | Caret slides x378 → 408. Suffix shifts about 6 px left. | F x (.50,.07,.31,.93). Meter opens 922–958, 600 ms, width 7 → 69, F (.45,.45,.27,1). |
| 964–1023 | 983 | Red centre travels x408 → 281, thickens from 4 to about 25 across two bars and gap. | F x (.72,0,.69,.80). Dark bars continue to x270 around 1033. |
| 970–1015 | 750 | Left phrase shrinks from about 198 × 53 to near zero, right edge pulls left about 120. | F leading contrast loss (.68,0,.45,.08). Start softening as the meter takes priority. |
| 993–1020 | 450 | Wave width grows from about 75 to 180 and height from about 40 to 80. Red splits into two rails, clearly separate at 1013. | E (.60,0,.38,1). Red dies away by 1024. Two darkest rails remain. |
| 1020–1045 | 417 | Wave contracts 180 → 33 wide including faint tips, height 80 → 38. | F width (.26,.15,.43,.84). Two central bars span about 23 by 1045. |
| 1045–1139 | 1,567 | Left bar x246 → 86. First name grows out to its right from 1049, tiny trailing letters reaching full height in sequence. | F x (.30,0,.48,1). Height about 36 → 29. Leftmost point 4 px beyond final. |
| 1080–1126 | 767 | Second credit first measurable near (475,168), grows up from about 1 → 30 high. Right edge pulls to x445, then returns to x463. | E height (.25,.62,.52,.88). About 31 frames after the first reveal. Separator unfolds in the gap. |
| 1125–1200 | 1,250 | Rightmost ink settles x463 → 449. Total span about 375 → 360, centred at x270. | F right edge (.18,0,.22,.84). Near-hold 1168–1200, only about 3 px of right-edge travel. |

**Fit checks.** Normalized RMS errors against the tracked property are about 0.2% for the travelling blue dot, 0.5% for each selector centre, 0.6% for the retreating warm disc, 0.3% for the typing caret and 1.6% for the ribbon opening. These measure agreement with the tracks, including estimation at clipped ends. They do not establish the original control points. Fine mesh, internal texture, letter outlines and audio-driven bar motion have many degrees of freedom. The curves describe their visible envelopes.

## 3 · Glass and material

Three effects would be easy to confuse in a still. The blue sphere has a **sharp silhouette and moving interior**. The dark loop has a **changing silhouette and a travelling highlight**. The irises have **blur at a moving boundary**. Applying a backdrop filter to every surface would lose those distinctions.

| Evidence | What the pixels support | Implementation estimate for the app |
|---|---|---|
| [155](frames/00155.jpg) · elongated ring | Along y161 the wake goes from almost paper at x158 to dark grey at 248 and ink at 257. It has rounded ends and a hairline top and bottom. The darkest part follows the leading rim. | Draw a capsule clipped between previous and current positions. Use an asymmetric alpha ramp. Reduce its length to zero when motion stops. Reserve it for the route trace. |
| [254](frames/00254.jpg) → [261](frames/00261.jpg) → [267](frames/00267.jpg) · focus | The left glyph edge at y145 goes from about 1–2 px wide at 247 to about 11 px at 254. The globe sharpens before the background clears. | A Gaussian σ around 4–5 review px approximates that 10–90% spread. Crossfade two focal planes. Keep active UI outside both. |
| [300](frames/00300.jpg) · sphere | The right rim at y123 crosses from luma 12 to 228 in 2 px. The internal mesh curls with the shading. A side ribbon disappears behind the globe. No continuous world line can be matched through it. | Use a circular clip, low-frequency texture, one near-white grazing highlight and a separately deforming dot layer. Broad blue wash behind the sphere. No hard drop shadow or uniform outline. |
| [426](frames/00426.jpg) · selector | A single moving boundary splits both the selection fill and the glyphs. Letter positions match on both sides. The pill is about 27 px high with semicircular ends, R13–14. | Composite two registered colour treatments through one mask. Keep text geometry shared. No visible lens displacement is needed here. |
| [489](frames/00489.jpg) and [820](frames/00820.jpg) · speed | Near the horizontal diameter, both edges have roughly 13–15 px of transition. Several narrow contours are visible at 820. The stationary caret cuts cleanly through them. | Estimate moving-edge spread as 0.6–0.8 times travel per frame, capped at 15 review px. Blend 4–8 subframe masks for a high-fidelity render. On device use one feathered distance field. |
| [740](frames/00740.jpg) → [751](frames/00751.jpg) → [776](frames/00776.jpg) → [789](frames/00789.jpg) · loop | Opaque white gives way to warm left-facing and cool lower/right-facing folds. A bright, narrow lip sits next to a broad dark face. Through the opening the field stays near-black. Edges overlap, separate and change curvature. | Use a swept strip with thickness, varying normals and a view-dependent rim. Let reflections move over the form. Preserve a dark interior for definition. A faint local halo suffices. |

**Refraction is uncertain.** Nothing supplies a measurable background grid passing through the loop. The shading could be an opacity composite or a rendered reflective surface. A physical index of refraction, exact tint alpha, light positions and blur kernel cannot be recovered from these frames. There is no recurring rectangular glass card in the reference.

**Proposed glass stack, back to front.** Use the following as starting values in phone points, independently of the 540 px measurements.

1. Crop a real, licensed green-and-black trail photograph around a large quiet area. Keep the route vector and location marker on a separate plane. Cache a softened version of the still.
2. For the figure only, sample that softened picture with a 1–2 pt inward offset at grazing angles, fading to zero toward the middle. Start with 6–10 pt blur behind the body, cool white tint at 18–28%, a forest-toned interior shade at 10–18% and a 0.75–1.25 pt bright rim. Break the rim on the far side. Use the pose normals to move the light.
3. Add one diffuse contact shadow beneath the planted foot, black at 12%, y offset 3 pt, blur 9 pt. Reduce it as the foot lifts. Use no enclosing shadow on a dark photograph.
4. For a stationary sheet, start at 24–28 pt corner radius, 16–22 pt backdrop blur, white at 82–90%, a 1 pt light top edge and a broad black shadow at 7%, y offset 4 pt, blur 16 pt. Use a fully opaque field behind live digits, actions and turn cues. Clip any refraction to decoration.
5. Render type, map labels, input focus, location accuracy and recording state last. When a sheet moves, reuse a cached background and translate the mask. Change the highlight with orientation. Keep the hit geometry and glyph outlines stable.

## 4 · Colour, typography and space

### Source palette

Each hex is the per-channel median of a 9 × 9 patch in a decoded **source** RGB frame, rounded down. Coordinates below are review pixel centres mapped by floor((x + .5) × 1916/540) and the corresponding y formula. The patches describe the encoded appearance. Compression, colour management and texture can shift neighbouring samples.

| Frame | Position → hex | Role |
|---|---|---|
| 55 | (25,25) → `#F7F3F4`, (157,116) → `#110C10` | Warm paper and near-black letter, about 17.6∶1 contrast |
| 155 | (158,161) → `#F2EDEE`, (197,161) → `#E4DFE0`, (230,161) → `#A5A2A4`, (248,161) → `#757374`, (257,161) → `#0F0C10` | Wake density along one horizontal line |
| 220 | (30,25) → `#080509`, (98,146) → `#F3EEEF` | Dark reversal and warm white stroke |
| 300 | (10,10) → `#F2F4F7`, (150,150) → `#E5EEFB`, (342,130) → `#091030`, (225,60) → `#2C7ED8`, (271,101) → `#57B6F9`, (185,118) → `#BCE4F2` | Cool field, halo, sphere shadow, midtone and glints |
| 367 | (255,40) → `#711106`, (25,50) → `#B42209`, (494,42) → `#C07F45`, (268,245) → `#F6F4F7` | Deep red, orange, amber and light selection |
| 461 | (268,51) → `#D21909`, (230,124) → `#F7833F`, (260,200) → `#18080B` | Range within one red disc |
| 523 | (10,10) → `#04060A`, (368,166) → `#FB4A0D` | Cold black with one hot detail |
| 562 | (170,215) → `#281642`, (205,215) → `#8158D2`, (254,215) → `#D3BAFB`, (300,215) → `#F7F3F4` | Four concentric fills, outside in |
| 612 | (395,35) → `#441E8A`, (382,118) → `#8D60D2`, (375,166) → `#E82206` | Cool hook, red stop |
| 694 | (70,50) → `#C62504`, (420,43) → `#F26127`, (208,58) → `#FBF6F7` | Saturated field and heavy white type |
| 751 | (201,95) → `#F2DED1`, (260,65) → `#9F9791`, (354,99) → `#5D607A`, (374,200) → `#897381`, (245,228) → `#98ABD6`, (267,152) → `#0F0B16` | Warm rim, neutral face, cool fold, mauve return, blue light and centre |
| 884, 947 | 884 (378.5,150) → `#F44426`, 947 (197,142) → `#174DA9`, (282,146) → `#3AA4F4` | Caret and two ends of blue italic ink |

**App palette, proposed.** The reel has abstract texture and saturated blue, violet and red. Forest greens and nature photography come from the brief. Start with chalk `#F8FAF7`, ink `#102219`, trail green `#145C3A` and citron `#C3F65D`. Flat ink on chalk is about 15.8∶1, green on chalk 7.6∶1 and ink on citron 13.2∶1 using sRGB relative luminance. Let a small coral marker signal recording with a text label. Reserve colour floods for a bounded photo or route area. Recheck contrast on rendered pixels.

### Type and layout

Sizes are visible **ink height divided by frame width**, measured at rest or at a named pose. They are independent of font em size. Weight numbers are visual estimates. The frames do not identify a unique typeface.

| Frame | Style and estimated weight | Visible height / width | Placement and spacing |
|---|---|---|---|
| 55 | Compact grotesk, medium 500–550, close tracking | 84 / 540 = .156W cap | Whole group x147–394, y109–194. Blue punctuation about .035W across. |
| 114 → 161 | Same sans with the moving ring | 77 → 72 px, .143 → .133W | Span .656 → .793W. Outer margins shrink from about .17W to .10W as spacing grows. |
| 224 → 247 | Light-on-dark medium sans | 94 → 102 px, .174 → .189W | Line expands from .70W to .75W around centre. |
| 310 | Small plain sans 450–500 | about 11–13 px, .020–.024W | Pill x152–231, y242–269. Choice centres about 192, 270, 349. Pitch .145W. |
| 367 | High-contrast italic serif 400, tapered hairlines, tight joins | first cap 64 px, .119W, total 87 px, .161W | x100–430, y85–171. Descenders supply much of the height. |
| 461 | Even-stroke Japanese sans 400–500 | roughly 64–70 px, .119–.130W | Line x93–448. Globe diameter .348W, letters extend substantially beyond it. |
| 523, 612, 694 | Sans 400–450 → italic serif 400 → heavy grotesk 750–850 | first capital 110, 150, 143 px or .204, .278, .265W | Red point stays near (.685W,.556H). Lower label about .02W, compact monospace between mirrored bars. |
| 884 → 947 | Medium sans with a blue italic serif substitution | 51 → 55 px, .094 → .102W | First phrase x158–365, gap to caret 11 px. Caret about 4 × 81. Suffix stays on the baseline. |
| 1200 | Two compact bold signatures | 28 px, .052W | x90–449, precisely two thirds of width. Centre y152. |

Two layouts dominate. A single group sits at (.5W,.5H), or the main object rises to about (.5W,.40H) and a small control sits at .84H. At 310 the disc ends near y215, leaving about 27 px before the pill. At 461 the gap is 24 px. The repeated gap is about one pill high. On a phone preserve that hierarchy using safe areas and content size. Scaling the tiny captions by width would produce about 8 pt of ink on a 390 pt display.

## 5 · How to rebuild the swaps

The source shows a pointer and authored transitions. There is no observable touch drag, flick velocity, cancel threshold or interactive spring. The gesture mapping at the end of this section is a proposed adaptation.

### A. Let punctuation carry the change

1. Lay out both complete runs before animating. Convert the old dot and target letter centre into the same coordinates. Reserve the target letter's advance, hiding only its ink. Draw one shared shape above both runs.
2. From 67 to 85 fade and move the old letter group. Move the shape on the 68–102 curve. Centre checks are (378,182), (362,180), (317,173), (260,166), (231,166) at 68, 76, 85, 94, 102. Keep the lower edge close to y187 as it grows.
3. From 84 reveal the new run left to right. From 93 subtract a concentric hole. Darken the shell as its colour disappears. Hand the solid ring to the new run only after both outlines coincide.
4. Move the ring centre x226 → 283 while spreading the neighbours. Stretch a gradient capsule from the old position to the trailing edge. Close it by shortening the path as spacing contracts. The ring itself retains a clean hole.

### B. Roll just the parts that changed

1. Diff the old and new runs by shaped text clusters. Keep shared characters in a single layer. Interpolate their widths and positions. Use whole words for scripts where a split would break joining or reading order.
2. For the first roll use [177](frames/00177.jpg), [183](frames/00183.jpg), [188](frames/00188.jpg), [194](frames/00194.jpg) and [201](frames/00201.jpg) as checkpoints. Place outgoing and incoming paths one cell height apart in each changed slot. Translate upward, attenuating alpha and vertical scale near both boundaries. Start the second slot about 100 ms later. The blue centre remains independent.
3. For the later, more dimensional swap, pin the suffix baseline at y171. Set local progress per letter with offsets of roughly 0, 4, 10 and 16 frames. Map the old baseline toward the top and compress its vertical scale toward zero. Bring the new face from below with the inverse scale. For a close visual approximation rotate around a horizontal axis, from 0° to −80° for the old face and +80° to 0° for the new one. Those angles are estimates.
4. At [918](frames/00918.jpg) the leading replacement is already tall while the trailing old letters still read. At [926](frames/00926.jpg) the old cap is nearly edge-on and the waveform has begun opening. By [942](frames/00942.jpg) remove the back face. Keep only one accessible label throughout.

### C. Slide a selection and let its colour overtake the canvas

1. Keep option centres fixed at x192, 270 and 349. Advance the pill with the selector curves. Let the leading end move first, then the trailing end. One approximation is to add 12–18 px × sin²(πp) to the interpolated width. Clip the moving mini-meter inside it.
2. For the first exchange, grow the existing outer circle and intersect it with the new warm circle. At [322](frames/00322.jpg) the warm patch starts low. By [327](frames/00327.jpg) its centre is (268,182), R70. At [330](frames/00330.jpg) it reaches the selector. At [333](frames/00333.jpg) use the common outer contour, then fill the corners by 356.
3. Reverse the relationship on the next exchange. Paper surrounds the retracting red field from 399. At [414](frames/00414.jpg) both languages coexist. At [426](frames/00426.jpg) the same contour bisects the first glyph and the active pill. By 438 the pill has settled while the disc continues shrinking.
4. Draw two identical layouts with opposite ink and selected-fill colours. Use the field mask exactly once to composite those layouts. Keep the pointer or finger feedback above them. This prevents dark seams, doubled glyphs and independent colour fades.

```text
q = clamp((time - start) / duration, 0, 1)
p = cubicBezier(q, curve)
Rcover = max(distance(origin, corner) for corner in viewportCorners)
R = mix(Rstart, Rcover + feather, p)
d = distance(pixel, origin) - R
inside = 1 - smoothstep(-feather / 2, feather / 2, d)
output = mix(outsidePremultiplied, insidePremultiplied, inside)
```

Use a positive feather of at least one physical pixel. If the origin also moves, compute coverage at the final origin and check the farthest corner on every resize. For contraction swap the radius endpoints. For the inset multiply inner and outer coverage. Render the foreground seed last.

### D. Collapse a scene into the next anchor

- At [481](frames/00481.jpg) the red object is about 153 wide near (284,116). At [489](frames/00489.jpg) it is about 107 wide inside a dark disc about 382 wide. At [496](frames/00496.jpg) dark covers all corners. Continue the red object's journey to (370,169) while growing the new word leftward. Never scale the whole composition down as one image.
- At 546 emit four concentric fields using a common moving-radius function with about 2–3 frames of delay per layer. At [562](frames/00562.jpg) approximate radii from outside in are 250, 193, 138 and 94 px. Reverse the ink at the innermost edge. Start the hook at 568, before complete coverage. In the warm version at 642 use a single colour front and straighten the stem.
- At [716](frames/00716.jpg) a dark seed sits in the hole, behind the glyph. Expand its field first. Lift the isolated contour into a strip, then separate the ends as the width grows. At 789 seed the caret on the resulting horizontal axis. At 804 expand the new paper underneath. The eye follows a shape that remains visible across all three scenes.

### E. Make it interruptible on a phone

For a route carousel give each page a stable route ID and a common geographic start. Determine horizontal intent after 8 pt with horizontal travel at least 1.3× vertical. Restrict the gesture to the suggestion area so it cannot hijack map pan, back navigation or scrolling. During drag set p directly from clamped horizontal distance divided by page pitch. Drive the pill, masked photo and route emphasis from that same p. Keep the map camera fixed.

On release, project distance by 0.15 seconds of current velocity. Commit one adjacent option past 0.45 page, otherwise return to the original. Animate the remaining fraction over 120–260 ms with (.22,.65,.30,1). If interrupted, start from the current presentation value. Commit accessibility selection and a single haptic only on completion. A cancelled swipe restores the exact old route, metrics and camera. Also provide tap choices and previous/next accessibility actions. Selecting a route never starts recording.

## 6 · Translation to the app

**Design premise.** The map, route and recorded facts are the artwork. Use the reel's continuity, relative scale and occasional flash of colour. Build original paths, figures, photographs, words and sounds. On a 390 pt phone start with 20–24 pt side insets, an 8 pt spacing unit and 16–24 pt gaps between related groups. Allow larger text to reflow. Keep the main action reachable above the bottom safe area.

| State | What the person sees and does | What carries across |
|---|---|---|
| Home prompt | Mostly chalk. A cropped band of deep green trees. One 32–38 pt prompt with editable text and a labelled microphone. Run, Bike and Hike are direct choices. A request such as “Take me on a 3 mile run” resolves into editable activity, distance and start location. | Listening opens a short meter around the caret in 180 ms. On confirmation that point becomes the route origin in 260 ms. Preserve the transcript and offer typing if microphone access is unavailable. |
| Route suggestion | Map fills the upper portion. Below it show actual route distance, climb, surface and an estimated time, with a prominent start action. Distinguish requested distance from planned distance. Show alternatives only when they exist. | Draw the route outward from the pinned start in 360–450 ms. Swap alternatives with the gesture above. Keep the shared start, update the path and replace the metrics as one consistent set. If planning fails keep the request editable. |
| Live activity | A high-contrast next turn and distance take priority. Show time, distance and pace for running, speed for riding, or climb and remaining distance for hiking. Keep recording state and a large pause action visible. | On explicit start, the start marker becomes a small live indicator. A compact glass runner occupies an unused region beside the numbers. It yields its space to imminent guidance, a GPS warning or larger type. |
| Stats | One primary metric at 52–68 pt, two supporting metrics at 22–28 pt, units at 16–18 pt. Tabular numerals, fixed decimal positions, clear units. A tap can promote another metric. | For a user-selected metric change, move the label and value together over 180–220 ms. Use a 100–140 ms dissolve for ordinary updates. Keep elapsed time and recording controls in place. Never roll digits on every tick. |
| Trip summary | After an explicit finish, show measured totals, map trace, splits and elevation. Clearly distinguish saved, saving and failed states. Pair one favourite section of the trace with an original trail image. | Fit the completed path once over 320–420 ms. The live point settles on the end of the route. One bounded citron sweep can acknowledge a successful save. Keep retry available if saving fails. |

**The glass runner.** Build a small original articulated runner with a readable silhouette, separate near and far limbs and an open gap between arm and torso. Use a rigged mesh or drawn pose sequence. During stance keep the planted foot from sliding, counter-rotate shoulders and hips and swing the opposite arm forward. If valid cadence is available, a full left-to-left cycle takes 120 / steps-per-minute seconds. At 170 steps/min that is 706 ms. Smooth changes and stop on pause. For cycling use a crank-led rider and for hiking a slower walking silhouette. Never imply measured cadence from a decorative default animation.

Render the rim and the interior independently. Let the bright side migrate with the limb normals as in the loop at 751–781. Reuse a cached crop of the photograph. Cap active decorative updates at 24–30 fps, only while visible. In low power, reduced motion or always-on states use a static silhouette and the same textual status. Navigation and recording must continue if the renderer is suspended.

## 7 · Ten rules for the outdoor UI

| # | Rule | Failure the reel could introduce and the fix |
|---|---|---|
| 1 | Preserve one spatial anchor. | A full-screen zoom can destroy orientation. Pin the start marker or current position and keep the map heading stable during option changes. |
| 2 | Put critical information on a predictable surface. | Pale ink on the sampled orange `#F7833F` is only about 2.3∶1. Aim for at least 7∶1 on key live text. Increase backing opacity or use solid ink and paper when the photograph changes. |
| 3 | Make the next action readable in a moving glance. | Tiny captions and fine italics disappear in glare. Use sturdy sans numerals, scalable labels, visible units and a single dominant turn cue. Test with large text and sunglasses outdoors. |
| 4 | Keep controls large and stationary. | The source pill would be about 20 pt tall when scaled to the phone. Give frequent live actions at least 56 pt of touch area and clear separation. Pause immediately. Put finish behind a distinct deliberate action. |
| 5 | Give every colour a second signal. | Red and green alone fail in glare and for some colour-vision differences. Pair recording, paused, off-route and saved states with words, distinct shapes and optional haptics. |
| 6 | Reserve motion for changes the user needs to understand. | Expanding rings, perspective rolls and moving horizons can induce discomfort. Limit expansion to a small region. With Reduce Motion use a short dissolve or immediate replacement and freeze the figure. |
| 7 | Keep glass away from navigation detail. | Refraction can move a trail junction or blur a digit. Clip distortion to the figure and decorative photography. Honour reduced transparency with opaque surfaces. |
| 8 | Keep state independent of animation. | A beautiful transition can falsely suggest a recording started or a trip saved. Bind confirmation to the recorder and storage result. Show GPS uncertainty, pending work and recovery actions explicitly. |
| 9 | Budget power for the entire outing. | Live blur, mesh animation and continuous redraw compete with GPS and display power. Cache stills, stop hidden work, drop ornamental frames first and profile energy and heat during a sustained outdoor activity. |
| 10 | Make guidance usable without looking or swiping. | A moving rider cannot chase a changing control. Support optional spoken turns and distinct haptic cues, repeatable directions and tap alternatives. Prioritize the turn over decorative motion and stats. |

**Acceptance checks before shipping.** Scrub the first, middle and last poses at 60 and 120 Hz. Cancel a route drag at 20%, 50% and 90%, then immediately reverse it. Check that the map, metrics, selected ID and accessibility value agree. Repeat with reduced motion, reduced transparency, largest text, location loss and failed save. Run a long session with the screen locked and unlocked. Compare energy, thermal state and dropped guidance events with the decorative renderer disabled. These are proposed tests. The reel supplies no evidence of device performance.

## Ten-line summary

1. The full 1,200-frame sequence is connected by objects that survive each change.
2. The blue dot travels 147 px left in 567 ms before becoming a letter.
3. A moving circle changes the field and the ink through one shared mask.
4. The selector travels about 79 px per choice and stretches before settling.
5. The fastest dark wipe takes 217 ms while its red centre keeps shrinking.
6. The glass effect comes from folds, travelling light and selective softness.
7. Use white space, forest photography and one small burst of colour at a time.
8. Carry the prompt caret into the route start, live marker and completed trace.
9. Keep turns, metrics and recording actions sharp, stable and easy to reach.
10. Preserve the entire activity flow with animation and transparency disabled.
