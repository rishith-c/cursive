# Cursive source ledger (read 2026-12-21)

Uses judged separately:
- A = facts only: read pages or an API by program for place names, coordinates and mention counts. Store no text, no pictures.
- B = pictures: show the source's photos in the paid iPhone app, with credit.

Default is NO. Verdicts: YES / YES WITH KEY OR ACCOUNT / PAID / NO / NOT READ.

How this was read: pages were opened with the web-fetch tool, which returns a summary of each page. The short quotes below come through that summary, so check the exact wording on the page before anyone relies on a clause. Direct downloading of robots.txt with curl is blocked on this machine, so robots.txt was read through the same fetch tool or not at all. No accounts, keys, logins or downloads were made.

Sorted: keyless first, then needs key/account, then paid, then NO, then NOT READ.

## Ledger

| Source | A facts | B pictures | Deciding text (under 15 words) and page | Credit / share-alike | Limits | Key = account? | Cost |
|---|---|---|---|---|---|---|---|
| Wikidata | YES | NO (it holds no photos; image links point to Commons) | "released into the public domain under Creative Commons Zero" https://www.wikidata.org/wiki/Wikidata:Licensing | None required (credit is polite) | Wikimedia API limits below | No | Free |
| Wikipedia | YES, through the official API or dumps only (see note 1) | NO (text site; photos come from Commons or are local "fair use" files) | "these licenses do allow commercial uses of your contributions" https://foundation.wikimedia.org/wiki/Policy:Terms_of_Use | Text is CC BY-SA 4.0: credit and keep share-alike if we reuse text. For facts only, nothing is stored. | Bot with a proper User-Agent: 200 requests/min, 3 at once, https://www.mediawiki.org/wiki/Wikimedia_APIs/Rate_limits ; no User-Agent: 10/min | No. Needs a descriptive User-Agent with contact info (policy page). | Free |
| Wikivoyage | YES, API or dumps only (note 1) | NO (images are Commons, see below) | "automatically licensed under the CC BY-SA 4.0 License" https://en.wikivoyage.org/wiki/Wikivoyage:Copyleft | Text: credit and share-alike. Facts only: nothing to share. | Same Wikimedia limits | No | Free |
| Wikimedia Commons | YES (file descriptions, coordinates, licence tags) | YES, per file, only for CC0, public domain, CC BY, CC BY-SA. Skip NC/ND and photos of identifiable people | "Confirm that the file is available under license terms that suit you." https://commons.wikimedia.org/wiki/Commons:Reusing_content_outside_Wikimedia | Credit the photographer, not the uploader; name and link the licence; say if edited. CC BY-SA edits must stay CC BY-SA. | Same Wikimedia limits | No | Free. Note: people, trademarks and privacy rights can still block use ("may require the explicit agreement of the subject"). Owner or lawyer should sign off on the licence list. |
| OpenStreetMap data (planet files / regional extracts) | YES (peaks, viewpoints, waterfalls, beaches, parks, with coordinates) | NO (no photos) | "You are free to copy, distribute, transmit and adapt our data." https://www.openstreetmap.org/copyright | Must credit OpenStreetMap and say the data is under ODbL. ODbL share-alike applies to a derived database we publish. Ask a lawyer before merging OSM facts into our own place database that we ship. | Not applicable to extracts | No | Free |
| OSM main API and openstreetmap.org pages | NO (not for read-only use) | NO | "not for read-only purposes or projects" https://operations.osmfoundation.org/policies/api/ . robots.txt also asks "do not scrape" and disallows /api/, /node/, /way/ | n/a | Access may be withdrawn for commercial services | n/a | n/a |
| Overpass API (public overpass-api.de) | YES for light use; see note 2 | NO | "relying on the public instances as backend" is called problematic https://dev.overpass-api.de/overpass-doc/en/preface/commons.html | Same ODbL duties as OSM | About 10,000 requests/day and 1 GB/day as a guideline | No | Free. For an app backend run our own instance or use extracts. overpass-api.de/robots.txt would not load (not read). |
| USGS GNIS (place names) | YES | NO (no photos) | "USGS-authored ... considered to be in the U.S. Public Domain" https://www.usgs.gov/information-policies-and-instructions/copyrights-and-credits (the GNIS download page itself states no licence) | Credit "U.S. Geological Survey" is asked, not required | Bulk files; search tool caps at 2,000 rows | No | Free |
| Overture Maps (places, base, divisions) | YES on licence. Places mostly CDLA Permissive 2.0; Foursquare part is Apache 2.0; base/divisions are ODbL | NO (no photos) | "Foursquare data is under Apache 2.0" and Places sources "most under CDLA Permissive 2.0" https://docs.overturemaps.org/attribution/ | Credit "Overture Maps Foundation"; carry per-source notices; ODbL themes carry share-alike. | None read | Whether download needs an account was not stated on the page I read. Download page not read. | Free |
| Common Crawl (index and data) | YES for finding which pages exist, with care (note 3) | NO | "may be subject to separate terms of use" for crawled content https://commoncrawl.org/terms-of-use | Every site we then read keeps its own terms and robots. Common Crawl terms also make us indemnify them for AI/ML use. | Index server is "heavily rate limited"; IP can be blocked 24 h https://commoncrawl.org/faq | No key stated | Free |
| RIDB / Recreation.gov API | YES (facilities, recreation areas, coordinates) | NOT READ, so NO (the page says nothing about photo rights) | "no need to contact us before incorporating Recreation.gov data" https://recreation.gov/use-our-data | Asked, not required: "Data Source: Recreation.gov" | Not stated on the page. A third-party site says 50 requests/min (not confirmed). | Page does not say. Third-party sites say a free key comes from a RIDB profile. Treat as YES WITH KEY OR ACCOUNT until the docs page (which would not load) is read. | Free |
| NPS API | YES WITH KEY OR ACCOUNT | YES WITH KEY OR ACCOUNT, only for pictures NPS made itself and credit as NPS. Skip third-party photos | "generally considered in the public domain" (NPS-made material) https://www.nps.gov/aboutus/disclaimer.htm ; also "your responsibility to determine what permission(s) you need" for third-party content | If republished commercially, the notice "must include a reference to the original U.S. Government work" (example: "No claim to original U.S. Government works"). Credit NPS is appreciated. Do not use the Arrowhead logo. | 1,000 requests/hour per key; blocked 1 hour if exceeded https://www.nps.gov/subjects/developer/guides.htm | Yes: sign-up for a key (api.data.gov style). Owner's decision. | Free |
| Openverse API | YES WITH KEY OR ACCOUNT (see note 4) | YES WITH KEY OR ACCOUNT, picture by picture. Skip NC/ND. Openverse itself says "verify the license of a particular work" | "charge fees for commercial uses of Openverse" (Section 5) https://docs.openverse.org/terms_of_service.html | Show the licence and creator credit for each picture. Must state the app is made with Openverse and "not endorsed" by it. | Anonymous is about 1 request/second (from a Openverse team post; official numbers not read). Registered "standard" tier is somewhat higher. | Registration gives a client ID and secret. Owner's decision. | Free now, but terms say commercial use may be charged and access can end "at any time" |
| Mapillary API | YES WITH KEY OR ACCOUNT (client_id) | NO by default (street-level images, CC BY-SA, no unblurring, may not "merely redistribute Content") | "must register any application" and commercial use falls under Section 12 https://www.mapillary.com/terms | Show Mapillary logo and link back. CC BY-SA share-alike on images. | Not read | Yes: register an app. Owner's decision. | Free |
| Unsplash API | NO (not a place-facts source) | YES WITH KEY OR ACCOUNT. Landscape photos, not tied to specific hidden places | "must attribute Unsplash, the Unsplash photographer" and link back https://help.unsplash.com/en/articles/2511245-unsplash-api-guidelines | Credit photographer and Unsplash with link; must hotlink their image URLs; must call their download-tracking endpoint when a user picks a photo. | Starts small (demo tier); more needs an approval review. Exact numbers not read. | Yes: developer account and app. Owner's decision. | Free, but the terms let Unsplash "charge a technology fee to certain businesses" (Section 12) https://unsplash.com/api-terms |
| Pexels API | NO (not a place-facts source) | YES WITH KEY OR ACCOUNT. Generic scenic photos | "All photos and videos on Pexels are free to use." https://www.pexels.com/license/ | API asks for a "prominent link to Pexels" and photographer credit. Do not sell unaltered copies or copy their core service. | 200 requests/hour, 20,000/month https://www.pexels.com/api/documentation/ | Yes: free account and key. Owner's decision. | Free |
| YouTube Data API (titles and locations only) | YES WITH KEY OR ACCOUNT, but stored API data must be deleted or refreshed after 30 days, so a lasting mention count is unclear | NO | "must either delete or refresh the stored data" after 30 days https://developers.google.com/youtube/terms/developer-policies ; the site terms bar "automated means (such as robots, botnets or scrapers)" https://www.youtube.com/t/terms so only the official API, never page scraping | Link to YouTube terms; show users agree to them; privacy policy needed | Quota set by YouTube (number not read); more needs an audit | Yes: Google account and project. Owner's decision. | Free quota; price beyond it not read |
| Flickr API (CC-licensed photos) | YES WITH KEY OR ACCOUNT, but a commercial key is needed | YES WITH KEY OR ACCOUNT, only for photos whose licence allows commercial use (CC BY, BY-SA, CC0, Public Domain Mark). Skip NC and ND. | Commercial use needs a "separate commercial API key" via application https://www.flickr.com/services/api/tos/ | Credit the photographer; Flickr disclaimer text required; no Flickr logo without permission; no more than 30 photos per page | Fair bandwidth only. Cache only "for reasonable periods"; remove within 24 hours when the owner asks. | Yes: apply to SmugMug for a commercial key; approval is not guaranteed ("could delay your application indefinitely"). Owner's decision. | Fees possible ("may require fees"). Amount not read. Photo pages: robots.txt blocks all agents not on its list, so use the API only. |
| Foursquare OS Places | YES WITH KEY OR ACCOUNT. Apache 2.0 per Foursquare docs https://docs.foursquare.com/data-products/docs/fsq-places-open-source ; also reachable keyless through Overture | NO (no photos) | "Licensed under the Apache License, Version 2.0." (same page) | Keep the Apache notice and credit Foursquare | Monthly bulk release | The Hugging Face copy is gated: you must agree to share contact details (from a search result, not read on the page). Overture's copy avoids that. | Free |
| Google Maps / Places API | NO (we may not "pre-fetch, index, store" places; only place IDs may be stored, coordinates for 30 days) | PAID. Only live display, with author credit and the Google logo; no copying or saving | "You must always credit the author when displaying photos or reviews." https://developers.google.com/maps/documentation/places/web-service/policies | Author credit, Google logo, link to the Google Maps photo page, visual separation from our content | Per billing plan (not read) | Yes: Google Cloud billing account. Owner's decision. | Per-request pricing; price list not read |
| AllTrails | NO | NO | "software or automated agents or scripts" are barred; use is "personal non-commercial" https://www.alltrails.com/terms | n/a | n/a | n/a | n/a. robots.txt blocks /api/ and blocks AI crawlers (GPTBot, ClaudeBot, CCBot). |
| Yelp (site and API) | NO | NO | "Use any robot, spider ... or other automated device" is barred https://terms.yelp.com/tos/en_us ; robots.txt is "Disallow: /" for all other bots https://www.yelp.com/robots.txt | n/a | n/a | Fusion/Places API needs a key and free trial; API terms page returned 404 (not read) | Plan prices not read |
| onX / Hiking Project | NO | NO | "spiders, crawlers, robots, scrapers, automated tools" are barred (Section 8(g)); use is "personal, non-commercial" https://www.onxmaps.com/terms-of-use . Hiking Project's footer is onX Maps, Inc., so onX terms apply. | n/a | n/a | n/a | n/a. Hiking Project robots.txt and its own terms were not read. |
| Geocaching | NO | NO | "use any robot, spider, scraper, or other means" is barred without written permission https://www.geocaching.com/about/termsofuse.aspx | n/a | n/a | API is under a separate agreement that I did not read | Not read. robots.txt disallows /api/ and /map/. |
| Instagram | NO (already ruled out by us) | NO | I could not read Instagram's terms through the fetch tool (page came back empty), so this is your earlier ruling, not a fresh finding. | n/a | n/a | n/a | n/a |
| iNaturalist | NOT READ (treat as NO) | NOT READ (treat as NO) | Every official terms and API page I tried returned 403 or an empty shell: https://www.inaturalist.org/pages/terms , /pages/api_terms , https://api.inaturalist.org/v1/docs/ | Search results only say photos carry each observer's own licence (some are NC), and old guidance says about 60 requests/min and under 5 GB media/hour. That is second-hand. | Unconfirmed | Unknown | Unknown |
| Reddit (Data API, robots.txt) | NOT READ (treat as NO) | NOT READ (treat as NO) | The fetch tool refused reddit.com and redditinc.com. A search summary says commercial use needs a separate written agreement; not confirmed from Reddit's own text. | n/a | n/a | Yes, and a contract for commercial use (second-hand) | Not published; by contract (second-hand) |
| Atlas Obscura | NOT READ (treat as NO) | NOT READ (treat as NO) | Terms and robots.txt returned 403. A search summary says the terms limit use to personal non-commercial purposes; unconfirmed. | n/a | n/a | n/a | n/a |
| Tripadvisor | NOT READ (treat as NO) | NOT READ (treat as NO) | Terms returned 403. robots.txt read: blocks AI crawlers (ClaudeBot, CCBot, GPTBot) and many paths for all bots. The old Content API page says it "is no longer being updated" (replaced by "Terra", not read). | n/a | n/a | n/a | n/a |
| SummitPost | NOT READ (treat as NO) | NOT READ (treat as NO) | Terms pages 404. robots.txt read: allowed except /api/, forum internals and edit tools; no crawl-delay. | n/a | n/a | n/a | n/a |
| Peakbagger | NOT READ (treat as NO) | NOT READ (treat as NO) | Terms and robots.txt all returned 403. | n/a | n/a | n/a | n/a |
| US Forest Service open data | NOT READ (treat as NO) | NOT READ (treat as NO) | Hub page loaded as an empty shell with no terms text. | n/a | n/a | n/a | n/a |
| BLM open data | NOT READ (treat as NO) | NOT READ (treat as NO) | Page returned 404. | n/a | n/a | n/a | n/a |
| PAD-US (public access field) | NOT READ on licence (treat as NO until read) | NO | The USGS overview page states no licence. It says users should check "authoritative agency data" for single agencies. https://www.usgs.gov/programs/gap-analysis-project/science/pad-us-data-overview . The Pub_Access values were not defined there. | n/a | n/a | n/a | n/a |
| California state parks data | NOT READ | NOT READ | Both portal and parks pages returned 404. | n/a | n/a | n/a | n/a |
| Texas (data.texas.gov, TPWD) | NOT READ | NOT READ | Portal home shows no licence text and no parks data. | n/a | n/a | n/a | n/a |
| New York (data.ny.gov) | NOT READ | NOT READ | Portal home links to a terms dataset I did not open. It lists a Recreation category. | n/a | n/a | n/a | n/a |
| General blogs and small forums | Default NO. YES only for a given site when its robots.txt allows our client, its terms do not bar automated reading, and we keep only names, coordinates and counts | NO (photos on blogs are the author's, all rights reserved unless stated) | Facts are not copyrightable in the US, but terms and robots.txt still bind us (your own rule). | Store no text, no pictures | Be gentle: one request per second or slower, honour crawl-delay | n/a | Free, but read each site's robots.txt and terms first. |

## Notes

1. Wikipedia and Wikivoyage robots.txt: for all bots, `/w/` and `/api/` are disallowed (so `/w/api.php` is off limits to a robots-obeying crawler), with a few exceptions. The sanctioned routes are the official API with a proper User-Agent (within the rate table above), and the bulk dumps at dumps.wikimedia.org. Do not crawl article HTML in bulk. The robots file also points to an "AI-Agent-Policy" page at https://en.wikipedia.org/wiki/Wikipedia:AI_agent_policy that I did not read; read it before launch.
2. Overpass: fine for a research script. A shipping app should not depend on the public server; use regional extracts or our own Overpass instance. overpass-api.de/robots.txt would not load.
3. Common Crawl: it is a way to find pages, not permission to use them. Common Crawl obeys robots.txt, but its data holds pages from sites like AllTrails and Yelp that bar scraping. Anything we extract from those pages is still bound by their terms. Treat it as an index only.
4. Openverse: its robots.txt asks crawlers to avoid `/v1/images/`, `/v1/audio/`, `/v1/auth/`, and names GPTBot, CCBot, anthropic-ai and others as blocked. That targets crawlers, not the API, but ask Openverse at https://github.com/WordPress/openverse if unsure. Anonymous and registered limit numbers were not read from an official page.
5. Public-domain US government sources (NPS, USGS, RIDB): still check each photo's own credit line, because third-party photos on those sites carry their own rights.
6. Not covered by a clean read: Wikimedia Enterprise (paid bulk route) was not read.

## Top five to add next

Facts:
1. OpenStreetMap extracts: biggest keyless list of named peaks, viewpoints, waterfalls, beaches, with coordinates. Credit and ODbL duties only.
2. Wikidata: free CC0, links places to Wikipedia pages and Commons photos; good for dedupe and naming.
3. Overture Maps places and Foursquare OS Places: millions of named places with coordinates, permissive licences.
4. USGS GNIS: official US names of summits, falls, beaches and valleys.
5. NPS API plus RIDB: park units, trailheads, recreation areas, free. (Wikipedia/Wikivoyage via dumps is the close sixth for "mentions".)

Pictures:
1. Wikimedia Commons: real photos of specific places, licence readable per file.
2. NPS API images: public domain when NPS made them.
3. Flickr CC (commercial-licence filter): the best volume for niche places, but needs a commercial key application.
4. Openverse: one door to Commons, Flickr and others with the licence attached; needs registration.
5. Unsplash or Pexels: scenic filler pictures only, not place-specific; both need a key and credit.

## Needs the owner to make an account or pay (nothing created)

- NPS API key: free.
- RIDB key: free, possibly optional.
- Openverse registration: free now; terms allow charging commercial users later.
- Mapillary app registration: free (not recommended for pictures).
- Unsplash developer app: free; may charge a "technology fee" to heavy commercial users.
- Pexels key: free.
- YouTube Data API: Google Cloud project, free quota.
- Flickr commercial key: application to SmugMug; fee possible, amount not published in what I read; approval not guaranteed.
- Google Places: billing account, per-request price (price list not read); photo display only, no storing.
- Foursquare OS Places on Hugging Face: gated (contact-details agreement); Overture avoids this.
- Reddit: contract for commercial use (second-hand), price not published.

## Could not read

- iNaturalist: terms, API terms and API docs all 403 or empty.
- Reddit: fetch tool refused the site (terms, robots.txt).
- Atlas Obscura: terms and robots.txt 403 (only a search summary).
- Tripadvisor: terms 403; Content API page is a deprecation notice.
- Yelp API terms: 404.
- Peakbagger: all pages 403.
- SummitPost: terms pages 404.
- Instagram: terms page empty.
- US Forest Service, BLM, California, Texas, New York portals: no licence text read.
- PAD-US licence and Pub_Access definitions.
- overpass-api.de robots.txt, Hiking Project robots.txt, Geocaching API agreement, Wikipedia AI agent policy page, Google Maps photo price list, Openverse and RIDB official rate numbers, Common Crawl index key or fee statement.
