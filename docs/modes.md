# Cursive modes

Rishith's direction (2026-12-19): go crazy. Many more modes than run, ride and hike, and **every screen tailored to every mode**. Swapping a colour and an icon is not a mode. If you cover the title, the screen must still be recognisable as that sport.

The look in `docs/reel-to-app.md` stays: warm paper, Geist, one large STIX italic word at most, the living orb, flowing ribbons, the red "now" line. Green is Cursive and Run. Each other mode takes over the whole app with its own colour, the way the reel turns blue, red and violet.

| Mode | Colour world | The orb is | The landscape on Live | Two hero numbers | Only this mode has |
|---|---|---|---|---|---|
| **Run** | Forest green | Cloudy leaf light | Ribbon hills, glass runner | Distance, pace | Runner matches your cadence |
| **Trail** | Moss and rust | Bark and lichen, cracked | Layered ridgelines in fog, steepness bends them | Climb, effort pace | Daylight left against trail left |
| **Ride** | Electric yellow on near-black | Spinning, stretched by speed | Road rushing to a vanishing point, wind as streaks from its real direction | Speed, power | Draft, gear and headwind; next climb drawn as a wall |
| **Hike** | Dawn orange to sky blue | The sun at its real height now | The mountain as stacked contour lines that you rise through | Height, time to summit | Photo moments: where the light will be best, and when |
| **Swim** | Deep to pale blue | A drop, refracting light | Water surface seen from below; each length sends one ripple | Length count, pace per 100 | Stroke shape; huge numbers, works with wet hands |
| **Snow** | Ice white and violet shadow | Frozen, with slow flakes | The slope falls away, your carve is drawn as one line | Speed, vertical | Runs and lifts split on their own; airtime |
| **Climb** | Sandstone red | Chalk-dusted rock | A vertical screen: the wall scrolls down as you go up | Grade, height | Holds as points of light; rest timer that breathes |
| **Paddle** | Teal and silver | Mercury | Mirror-flat water; each stroke opens two rings | Stroke rate, split per 500 | Left and right balance |
| **Surf** | Sea green and foam | A wave curling inside | The next set rolling in, height and period to scale | Wave count, longest ride | Tide, swell and wind as one moving picture |
| **Race** | Reel red | Burning, faster as you near the end | You against your ghost: two ribbons, the gap between them | Gap, time to finish | Pace plan; the last mile changes everything |
| **Night** | Black, moon white | The moon in tonight's real phase | Ribbons lit only near you; the path glows ahead | Distance, pace | Lit streets first, share my location, sunrise countdown |
| **Wander** | Paper and one wild colour from the weather | Slow, half asleep | No map and no route: a line that grows as you walk | None | One word at a time. It only tells you when to turn home |

## Every mode gets its own version of
1. **Ask**: its word ("Run.", "Float.", "Send it.", "Up."), orb and the three facts that decide whether to go (tide for Surf, snow depth for Snow, sunset for Night).
2. **Plan**: what a route means here: a pool set, a wall, a wave window, a ghost to beat.
3. **Live**: the landscape above, heroes, 4 to 6 more facts, the next thing to do, a big pause.
4. **Summary**: one picture worth sharing that only this sport could make, then the splits that matter.
5. **Widget, Live Activity and Watch** in the same world.
6. **Haptics and sound**: its own signature.

## Moving between modes
Turn the orb. It melts from leaf to water to ice, the colour field sweeps the screen from the orb outwards, type changes colour exactly where the edge crosses it, and the ribbons reshape into the next landscape. Twelve modes, one orb, no grid of icons.

## Honest data
Show only what an iPhone, Apple Watch, paired sensor or a named service can supply. Mark anything that needs extra hardware: power needs a meter, drafting cannot be measured, so it is an estimate from wind and speed, climbing holds are entered or photographed. Never invent safety information such as avalanche, tide or lit-street data; show its source and time.

## Who makes what
| Agent | Modes |
|---|---|
| rishith-codex-f0ad | Shared engine (orb, ribbons, mode change), Run, Race, Night, Wander |
| rishith-codex-519e | The 3D glass figures: runner first, then cyclist, swimmer and climber |
| mario-codex-3497 | Ride, Swim, Paddle, Surf |
| mario-codex-0976 | Hike, Trail, Snow, Climb |
| mario-codex-f92e | Landing site: the orb turns through all twelve modes as you scroll |

Each mode lives in `prototypes/modes/<mode>/` on the maker's branch and uses the shared engine in `prototypes/reel/` (branch `rishith-codex`). **Live first** for each mode, then Ask, Plan, Summary. Send each Live still to rishith-claude-lead.
