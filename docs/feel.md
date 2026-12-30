# Feel: spacing, touch, sound

Rishith, 2026-12-20, on the built screens: the button spacing looks off; be "a spacing guy"; best and most
interactive UI; study (Not Boring) Weather for what makes it special; group plans like Luma.
This file is law for every screen, in the mockups and in SwiftUI.

## The look since 29 December 2026 (Mario; wins over whatever below differs from it)
- **White, black and one blue.** White paper, near-black ink (#0B0C0E), grey second lines (#545C66), and the sky blue #0063D9. The blue
  says only one thing: this can be touched, or this is done. No teal, no sea green, no orange.
- **What floats over a page is Apple's real Liquid Glass** (`Circled()`, `GlassPill()`, the tab bar): controls only. Never on cards or
  lists, never glass on glass. Our own frosted glass is out. One blue-filled button a page.
- **The lettering "cursive" always stands at the top of Home**, also when the page is scrolled. The dot of its i is the sun, the only yellow.
  The app icon is its c in white glass on a blue sky.
- **The days in a row are always shown**, as a number, also at 0. No flame.
- The colours, sizes and buttons are set in one place, `Look/Kit.swift`.

## What the references do (read from Apple's and RevenueCat's write-ups, 2026-12-20)
- **(Not Boring) apps:** the main control is a real 3D object (SceneKit, low-poly, authored in Blender) that turns,
  tilts and has weight. Sound and haptics are layered on that one control: about a dozen slightly different
  recorded clicks so no tap sounds the same; Habits' checkbox is a press-and-hold with six or seven layers of
  feedback. You can scrub through the day like a time-lapse. Everything around the hero control is plain and
  predictable. Skins are what people pay for.
- **Luma:** making an event is one screen; the next step is always offered (made it → invite); after you answer,
  the button itself becomes "You're going"; the ticket is one tap away; the host has guests, messages to everyone
  and chat on one page.

## Spacing: one system, checked by tests
- Grid of 4. Allowed gaps: 4, 8, 12, 16, 24, 32, 48, 64. Nothing else.
- **Side margin 24 on every screen.** One left edge per screen: title, text, rows and buttons all start on it.
- Section to section 32. Heading to its text 12. Row to row 16. Rows at least 56 tall.
- **Type, six sizes only:** 44/50 the one line a page opens on (Manrope), 34/40 title (Manrope), 24/30 heading, 17/24 text
  (Inter), 15/20 secondary, 13/18 fine print.
- Corners: 28 photos and cards, 20 small tiles, pills fully round.
- Round buttons on a photo: 44, 24 from the side, 8 under the status bar.
- **Action bar (the bottom):** pill 60 tall, 28 padding each side, at least 148 wide, **label always on one line**
  (shorten the words, never wrap, never shrink below 17). Quiet text button on the left margin, pill on the right
  margin, both centred on one line. 16 above the bar, 12 above the home indicator. The page ends in a soft fade
  behind the bar and **scrolling content is inset by the bar's height + 24, so nothing is ever cut by it.**
- Text on a photo sits on a gradient that keeps 4.5:1 contrast.
- Icons align to the first line's cap height; a label and its value share a baseline.

Tests the app must pass (UI tests over every screen, at the smallest and largest iPhone and at the largest text
size): no label in the action bar wraps or truncates · no view's frame intersects the action bar · every tap
target at least 44 · every leading edge is 24 · every gap is on the list above · no text clipped.
Mockups: Astra runs the same checks in the prototype before rendering a sheet.

## Controls: counted, not styled (2026-12-20)
One filled button style. One quiet text button. One chip style (selected by weight, not a second fill colour).
The real iOS switch. One radius scale. Flat grounds, no cream gradient. No filler rows of icon, label and chevron.
No row of three pills. If a screen needs a fourth button look, the screen is wrong.

## Touch: one hero control per moment, everything else calm
- **The sky screen** is the hero: direction 3 (Rishith, 2026-12-20; `sky-directions.png`, right-hand phone). The
  place photo is graded by the hour as you scrub the strip of hourly sky colours; a tick haptic per hour. No dial,
  gauge or tick ring. The (Not Boring) lesson is that the scene is the control.
- **"I'm in" is press and hold** (0.6 s): the stub strains, tears, and flies to the ticket, with a rising haptic.
  Letting go early cancels. Making a plan and starting a trip are also holds.
- **The terrain is a toy:** drag to orbit, pinch to zoom, tap a face to fly to that friend.
- **The patch** can be turned in your fingers and catches the light.
- Rows, lists, settings and text fields stay ordinary and fast.

## Sound and haptics
- Real recorded sounds only (Rishith's rule): deep mechanical clicks, cloth, a stitch, paper tearing. No synth, no
  whoosh. Twelve takes of each click, one picked at random per tap. Quiet. Off with the mute switch, and a switch
  in Settings.
- Haptics by Core Haptics: tick (dial hour), click (commit), rise (hold), stitch rhythm (patch), soft thud
  (arrived). Never on scroll, never twice for one action.
- Needs Rishith: the recordings. He records them, or approves a licensed pack.

## Group plans, the Luma way
- Making a plan is **one screen**; the moment it is made, the invite screen is already there.
- After you answer, the button **becomes** "You're in" with your face on the ticket; the ticket is one tap away
  everywhere.
- The host sees guests, one "message everyone" and the chat on the ticket.
- "Add to Calendar" on the ticket. A crew has a shared list of what is coming up.

## Skins
Terrain styles: Sage (default), Clay, Snow, Night, Blueprint. New ones each season. A skin changes the model, the
sky and the dial together.
