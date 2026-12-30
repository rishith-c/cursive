# Media in the iOS app

Every picture the app holds or loads: where it comes from, and under which licence. Read in the code on 2026-12-29.

## Photos of places

Loaded by the app, not kept in it: from Wikimedia Commons, by the file our places database names; for a place from Apple
Maps the photo of its Wikipedia article, or one from Commons. Only public domain, CC0, CC BY and CC BY-SA, and at least
1,000 px wide. The small i on a photo shows who took it, its licence and the original. A place in town without a photo gets
Apple's Look Around, named as such. The phone keeps a photo for 14 days. Code: `ios/Cursive/Engine/Photos.swift`,
`Abroad.swift` and `GemFinder.swift`.

On Home the photos are small and carry no i: the word "Photos" at the foot of the page opens the list of who took each one,
its licence and the original (`ios/Cursive/Look/Credit.swift`).

**The list of known places** (`ios/Cursive/Resources/known.tsv`) holds no pictures, only the name of one file on Commons for
each place, with its author and licence as Commons gave them. Names, positions and heights are from
[Wikidata](https://www.wikidata.org/wiki/Wikidata:Licensing) (CC0), the readers a day from the
[Wikimedia pageviews API](https://doc.wikimedia.org/generated-data-platform/aqs/analytics-api/) (CC0).

## Photos in the App Store pictures

`docs/store/1.jpg` to `3.jpg` show photos of places, cropped. Their authors stand at the end of the App Store description, because
a picture there cannot be tapped. Take the pictures around another place and that line has to change with them.

| Photo on Wikimedia Commons | Author | Licence | In |
|---|---|---|---|
| [Mt San Jacinto from North](https://commons.wikimedia.org/wiki/File:Mt_San_Jacinto_from_North.jpg) | Wattewyl | [CC BY 3.0](https://creativecommons.org/licenses/by/3.0) | 1, 2, faintly in 3 |
| San Gorgonio Mountain | Doc Searls | [CC BY-SA 2.0](https://creativecommons.org/licenses/by-sa/2.0) | 1, small |
| [Pisgah Crater (25-10-2014)](https://commons.wikimedia.org/wiki/File:Pisgah_Crater_(25-10-2014).JPG) | Member | [CC BY-SA 4.0](https://creativecommons.org/licenses/by-sa/4.0) | 1, small |
| [Yosemite 20 bg 090404](https://commons.wikimedia.org/wiki/File:Yosemite_20_bg_090404.jpg) | Jon Sullivan | Public domain | 3, small |

4 and 5 are Apple's map, with its mark on it. 6 is land the app draws itself.

## The land of a place and of an outing

Drawn by the app from measured heights: [Terrain Tiles](https://github.com/tilezen/joerd/blob/master/docs/attribution.md)
(Mapzen, AWS Open Data; USGS, NASA SRTM and others), credited in About. The heights of Mount Assiniboine, the mountain of the
first screens and the demo, are in the app (`ios/Cursive/Resources/Land/*.tile`), so they need no network.

**Photos from the air** lie on that land. Loaded by the app, not kept in it: orthoimagery from the
[USGS National Map](https://basemap.nationalmap.gov/arcgis/rest/services/USGSImageryOnly/MapServer),
photographed from aeroplanes (NAIP and others), in the public domain. JPEG tiles of 256 px, 7 to 24 KB each, about 2 MB for one
place, kept in the phone's cache. United States only; elsewhere the land stays painted. Asked for around a place,
never around the person, and not in Low Data Mode. Code: `ios/Cursive/Engine/Aerial.swift`; its credit line is written there
and no page shows it yet.
The colours are calmed in the shader and lit by the app's own sun; the open sea is painted.

**Tree grain:** `ios/Cursive/Resources/Land/trees.jpg`: conifers beside a road on Mount Tamalpais, by [Kshitij Lawate](https://unsplash.com/photos/AZU52yc86Vs), free under the
[Unsplash License](https://unsplash.com/license), scaled to 750 px wide. Only its light and dark is read, tiled small over
the hills as grain; the picture itself is never shown.

The 3D maps that turn are Apple's own (MapKit), with Apple's mark on them.

## Drawn for the app

Made by our own agents; nothing here has an outside licence.

- The app icon: the c of our lettering in white glass on a blue sky, an Icon Composer document (`ios/Cursive/AppIcon.icon`); iOS makes
  its dark, clear and tinted looks. Inside the app its picture is `IconArt`. The lettering itself is drawn in code (`Look/Lettering.swift`).
- The badges, pen strokes like the logo, by Astra (`Look/BadgeArt.swift`).
- The skies behind pages and signs: colours drawn in code.

Not ours: Google's sign on its sign-in button (`google.imageset`), and Apple's own symbols (SF Symbols).

## Type

Inter and Manrope, under the SIL Open Font License 1.1 (`ios/Cursive/Resources/Fonts`, with both licences). Credited in About.

## Sky photos (on no screen any more)

Five files in `ios/Cursive/Resources/Sky/`, from four free Unsplash photographs under the [Unsplash License](https://unsplash.com/license),
which permits commercial use and adaptation. The old Sky screen showed them; Daylight now shows the place's own land. They
are still in the app, for tests and trial pictures only, and About still credits the four.

- `sky-fog.jpg`: sun rising over a sea of fog, by [Cedric Letsch](https://unsplash.com/photos/mkL577yq8h4).
- `sky-sun.jpg`: the sun on a far ridge line at sunset, by [Ronan Furuta](https://unsplash.com/photos/n0PX6aAPDNs).
- `sky-walk.jpg`: overcast cloud sea, desaturated, by [Kevin Wolf](https://unsplash.com/photos/x-2VGzBYL74).
- `sky-mist.jpg` and `sky-message.jpg`: mist at blue hour, by [Karthik Sreenivas](https://unsplash.com/photos/yClh_CmtLNg).
