# Snow world in Metal

Use a full-screen triangle and a single fragment pass. Build the CPU assets outside the draw loop. Keep coordinates in metres, time in seconds and light in linear RGB until the final filmic curve. The world uses +x right, +y up and +z forward. Flip Metal's vertical coordinate only if needed. The fragment coordinate in snow.frag starts at the bottom left. The type mask starts at the top left.

## Inputs

| GLSL uniform | Metal equivalent | Meaning |
|---|---|---|
| resolution | float2 | Drawable pixels |
| time | float | Monotonic elapsed seconds excluding pauses |
| track.x | float | Ground speed in m/s. Convert mph by multiplying by 0.44704 |
| track.y | float | Positive downhill grade, the ratio of vertical drop to horizontal distance |
| track.z | float | Turn amplitude in radians, used for camera roll |
| track.w | float | Heart rate in bpm. The example varies exposure by about one percent per beat. Use constant exposure if missing |
| sun | float3 | Unit vector toward the sun in camera heading space, from the site, UTC timestamp and heading. See [solar.js](../../reel/solar.js) and the [US Naval Observatory algorithm](https://aa.usno.navy.mil/faq/sun_approx) |
| low | bool | Skip near-edge motion samples and secondary soft-shadow rays |

The prototype uses an explicit Tahoe sample with constant telemetry. For changing speeds integrate speed × elapsed time in the host and pass accumulated metres in place of time × speed. Feed signed, filtered roll directly when available. The demo's periodic roll is only for the still study.

## Render order

1. Generate a seeded 512² RGBA8 repeat noise texture, a 2048 × 1024 premultiplied RGBA8 atlas of four fir trees, and a transparent 1179 × 2556 mask of the two Geist readings. Use mipmapped linear sampling. Update the mask only when formatted values change. A single-channel mask suffices.
2. March the displaced powder surface. If the ray misses, march the distant granite ridges and shade snow by slope and solar visibility. Composite the forest from back to front with depth rejection and atmospheric extinction.
3. Shade the powder with relief normals, ambient cavity darkening, shadow rays, projected tree occlusion and facet glints. Sample along travel for peripheral blur.
4. Blend the reading mask into scene light before the ski intersections. Intersect the curved tips, steel edges and topsheets, then integrate backlit spray. Apply exposure and tone mapping. Use a linear output with an sRGB attachment or the shader gamma curve with a non-sRGB attachment, never both.
5. On tap, show controls separately. Under Reduce Motion render a single still and redraw only for data or control changes.

## Local check

Run `node prototypes/modes/snow/check.cjs` from the repository with Playwright on NODE_PATH. On Apple M5 Pro, Chrome WebGL2 through ANGLE Metal, the test used three warm-up frames then twelve timed draws per size. A one-pixel readback forced completion. Times exclude browser compositing, asset creation and screenshot encoding.

| Pixels | Median | p90 |
|---|---:|---:|
| 295 × 639 | 1.3 ms | 1.4 ms |
| 393 × 852 | 2.4 ms | 2.8 ms |
| 1179 × 2556 | 9.5 ms | 9.8 ms |

No iPhone measurements yet. Profile sustained GPU time and thermal state on hardware. Start at logical size, target a 16.67 ms frame including app work, then reduce to 75% and enable low if necessary. Cache the distant skyline per heading, shorten the tree loop and trim small spray layers before reducing the typography or removing the track edge. Avoid synchronous readback outside the benchmark.
