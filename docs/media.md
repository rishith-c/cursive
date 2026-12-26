# Media in the iOS app

## Sky photos (Sky screen)

Four free Unsplash photographs under the [Unsplash License](https://unsplash.com/license), which permits commercial use
and adaptation. Each is cropped to sky and cloud, or sky and one far ridge silhouette (no recognisable land), because the Sky screen shows them for
any place whose own photo does not show the chosen hour's light. Files are in `ios/Cursive/Resources/Sky/`; the
screen credits each one under the window line while it shows.

- `sky-fog.jpg`: sun rising over a sea of fog, by [Cedric Letsch](https://unsplash.com/photos/mkL577yq8h4). Shown at a golden hour with a good above-the-clouds verdict.
- `sky-sun.jpg`: the sun on a far ridge line at sunset, sky and one far ridge silhouette, cropped just under the crest (no bay, valley or roads), by [Ronan Furuta](https://unsplash.com/photos/n0PX6aAPDNs). Shown at a clear evening golden hour, except at a beach or a lighthouse, where the computed sky shows instead.
- `sky-walk.jpg`: overcast cloud sea, cropped into the cloud below the warm haze of the original and desaturated 88 % (the sheet's `grayscale(.88)`), by [Kevin Wolf](https://unsplash.com/photos/x-2VGzBYL74). Shown under overcast.
- `sky-mist.jpg`: mist at blue hour, by [Karthik Sreenivas](https://unsplash.com/photos/yClh_CmtLNg). Shown at night.
- `sky-message.jpg`: the whole frame of the same photo, 1200 px wide. Shown behind the message on the Pro page.

The originals are the prototype's photos (`prototypes/gems/photos/` on the codex worktree, listed in its `docs/media.md`).

## Tree grain (the land of an outing)

`ios/Cursive/Resources/Land/trees.jpg`: conifers beside a road on Mount Tamalpais, by [Kshitij Lawate](https://unsplash.com/photos/AZU52yc86Vs), free under the
[Unsplash License](https://unsplash.com/license), scaled to 750 px wide. Only its light and dark is read, tiled small over
the hills as grain; the picture itself is never shown. The shape of the land is measured elevation.
