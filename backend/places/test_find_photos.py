#!/usr/bin/env python3
"""Tests for the picture finder's rules. No network. Run: python3 -m unittest test_find_photos -v"""
import unittest
from find_photos import (FROM, OK_LICENSE, all_names, category_is_kind, common_name, species, is_name, is_photo, names_place, nearest_owner, pick,
                         radius_km, score, series, settlement, tokens)

class Names(unittest.TestCase):
    def yes(self, text, name, kind=None, how="plain"): self.assertEqual(names_place(text, name, kind), how, (text, name))
    def no(self, text, name, kind=None): self.assertIsNone(names_place(text, name, kind), (text, name))

    def test_plain(self):
        self.yes("Eagle Peak.jpg", "Eagle Peak")
        self.yes("Eagle Peak, Yosemite (2019).jpg", "Eagle Peak")
        self.yes("Summit of Eagle Peak in winter.JPG", "Eagle Peak")
        self.yes("Eagle_Peak_summit_panorama.jpg", "Eagle Peak")
        self.yes("AlamereFalls.JPG", "Alamere Falls")
        self.yes("Top of Alamere Falls.jpg", "Alamere Falls")
        self.yes("Alamere Falls waterfall.jpg", "Alamere Falls", "waterfall")
        self.yes("McWay Falls, Big Sur.jpg", "McWay Falls")
        self.yes("Devils Postpile.jpg", "Devil's Postpile")
        self.yes("Año Nuevo Point.jpg", "Ano Nuevo Point")

    def test_part_of_another_name(self):
        self.no("Eagle Peak Road sign.jpg", "Eagle Peak")
        self.no("Eagle Peak Trail marker.jpg", "Eagle Peak")
        self.no("Eagle Peak Trailhead parking.jpg", "Eagle Peak")
        self.no("Eagle Peak Middle School.jpg", "Eagle Peak")
        self.no("Eagle Peak Fire 2020.jpg", "Eagle Peak")
        self.no("Little Eagle Peak.jpg", "Eagle Peak")
        self.no("North Eagle Peak.jpg", "Eagle Peak")
        self.no("Bear Mountain Bridge.jpg", "Bear Mountain")
        self.no("Bear Mountain State Park.jpg", "Bear Mountain")
        self.no("Big Bear Mountain.jpg", "Bear Mountain")
        self.no("Lookout Mountain.jpg", "Lookout")
        self.no("Half Dome Village.jpg", "Half Dome")
        self.no("Lake Tahoe.jpg", "Tahoe")
        self.no("Muir Beach Overlook.jpg", "Muir Beach")
        self.no("Black Butte Lake.jpg", "Black Butte")
        self.no("Piedras Blancas Light.jpg", "Piedras Blancas")
        self.no("Mount Diablo State Park entrance.jpg", "Mount Diablo")

    def test_the_name_must_stand_alone(self):
        self.no("Mt. Vaca Doppler Radar weather station.jpg", "Mount Vaca")       # three false admits read in the audit
        self.no("Communications Hill Stairs.jpg", "Communications Hill")
        self.no("One Rincon Hill, North Tower, under construction.jpg", "Rincon Hill")
        self.no("Baker Beach path with shrubs and crow.jpg", "Baker Beach")
        self.no("Yosemite Eagle Peak.jpg", "Eagle Peak")                           # the price: some true ones go too
        self.yes("Rincon Hill, San Francisco, CA, USA - panoramio (1).jpg", "Rincon Hill")
        self.yes("Sunrise at Surfside Beach - panoramio.jpg", "Surfside beach")
        self.yes("USA Galveston beach TX.jpg", "Galveston Beach")
        self.yes("Gazos Creek State Beach 2 2020-07-25.jpeg", "Gazos Creek State Beach")
        self.yes("Port Bolivar TX - Point Bolivar Lighthouse.jpg", "Point Bolivar Lighthouse")
        self.yes("Mission Peak (L), Mount Allison (C) and Monument Peak (R) - panoramio.jpg", "Monument Peak")
        self.yes("Loma Prieta from Mount Umunhum April 2022 1.jpg", "Loma Prieta")
        self.yes("Eagle Peak August 2019.jpg", "Eagle Peak")
        self.yes("Birds of Ocean Beach, San Francisco", "Ocean Beach")             # named, then dropped as a picture of birds

    def test_view_from_just_below_the_summit(self):
        self.assertEqual(names_place("2024-08-21 10 09 17 View southwest towards Mount Minsi from just below the summit of Mount Tammany "
                                     "near the border of Knowlton and Hardwick Townships.jpg", "Mount Tammany", "peak"), "from")
        self.assertEqual(names_place("2024-08-12 09 49 37 The summit of Laurel Hill in Secaucus, Hudson County, New Jersey.jpg", "Laurel Hill", "peak"), "plain")

    def test_head_of_the_title(self):
        h = lambda text, name: names_place(text, name, None, True)
        self.assertIsNone(h("Bean Creek - Mount Hermon,CA - 2023.jpg", "Mount Hermon"))
        self.assertIsNone(h("Kite Surfing, Montara (1773174175).jpg", "Montara"))
        self.assertEqual(h("Sunrise at Surfside Beach - panoramio.jpg", "Surfside beach"), "plain")
        self.assertEqual(h("2015 Eagle Peak.jpg", "Eagle Peak"), "plain")
        self.assertEqual(h("Cataract Falls on Mt. Tamalpais. - panoramio.jpg", "Cataract Falls"), "plain")
        self.assertEqual(h("Golden Gate Bridge from Fort Point viewpoint (1).jpg", "Fort Point Viewpoint"), "from")
        self.assertEqual(h("USA Galveston beach TX.jpg", "Galveston Beach"), "plain")

    def test_whole_words_in_order(self):
        self.no("Eagles Peak.jpg", "Eagle Peak")
        self.no("Peak Eagle.jpg", "Eagle Peak")
        self.no("Beagle Peak.jpg", "Eagle Peak")
        self.no("Eagle and Peak.jpg", "Eagle Peak")
        self.no("Signal Hill.jpg", "Sign Hill")
        self.no("Sunset.jpg", "Sunset Beach")

    def test_abbreviations(self):
        self.yes("Mt. Diablo from Walnut Creek.jpg", "Mount Diablo")
        self.yes("Mount Tamalpais, East Peak.jpg", "Mt Tamalpais")
        self.yes("St. Helena summit.jpg", "Saint Helena")
        self.yes("Pt Reyes Lighthouse.jpg", "Point Reyes Lighthouse")

    def test_view_from(self):
        self.yes("View from Eagle Peak.jpg", "Eagle Peak", how="from")
        self.yes("Half Dome from Glacier Point.jpg", "Glacier Point", how="from")
        self.yes("Half Dome from Glacier Point.jpg", "Half Dome")
        self.yes("Sunset from the top of Eagle Peak.jpg", "Eagle Peak", how="from")
        self.yes("Views from Mount Diablo", "Mount Diablo", how="from")
        self.yes("Eagle Peak from the valley.jpg", "Eagle Peak")
        self.yes("View from Eagle Peak - Eagle Peak.jpg", "Eagle Peak")

    def test_lighthouse_forms(self):
        names = all_names("Point Montara Light Station", "lighthouse")
        self.assertIn("Point Montara Lighthouse", names); self.assertIn("Point Montara Light", names)
        self.assertTrue(any(names_place("Point Montara Lighthouse at dusk.jpg", n, "lighthouse") for n in names))
        self.assertEqual(all_names("Eagle Peak", "peak", ["Old Baldy", ""]), ["Eagle Peak", "Old Baldy"])
        self.assertEqual(all_names("The Light", "lighthouse"), ["The Light"])

    def test_is_name(self):
        self.assertTrue(is_name("Eagle Peak (Mariposa County, California)", "Eagle Peak"))
        self.assertTrue(is_name("Alamere Falls", "Alamere Falls"))
        self.assertTrue(is_name("Strawberry Hill, San Francisco", "Strawberry Hill"))
        self.assertFalse(is_name("Views from Eagle Peak", "Eagle Peak"))
        self.assertFalse(is_name("Eagle Peak Trail", "Eagle Peak"))
        self.assertFalse(is_name("(disambiguation)", ""))

    def test_common_names_get_a_short_radius(self):
        for n in ("Lookout", "Overlook", "The Beach", "Scenic View", "Bench", "Sunset Point", "Big Rock", "Mavericks"):
            self.assertTrue(common_name(n), n)
        for n in ("Eagle Peak", "Alamere Falls", "Mount Diablo", "Glacier Point"):
            self.assertFalse(common_name(n), n)
        self.assertEqual(radius_km("view", "Lookout"), 0.5)
        self.assertEqual(radius_km("peak", "Lookout"), 3.0)
        self.assertEqual(radius_km("peak", "Eagle Peak"), 10)
        self.assertEqual(radius_km("waterfall", "Alamere Falls"), 1.5)
        self.assertEqual(radius_km("view", "Glacier Point"), 1.0)

    def test_nearest_place_of_that_name_owns_the_picture(self):
        yosemite, san_diego = {"lat": 37.76, "lon": -119.62}, {"lat": 32.98, "lon": -116.58}
        same = [(37.76, -119.62), (32.98, -116.58)]
        self.assertTrue(nearest_owner(yosemite, (37.75, -119.60), same))
        self.assertFalse(nearest_owner(san_diego, (37.75, -119.60), same))
        twin = {"lat": 37.765, "lon": -119.62}                      # the same place drawn twice, 550 m apart
        self.assertTrue(nearest_owner(twin, (37.75, -119.60), same + [(37.765, -119.62)]))

    def test_tokens(self):
        self.assertEqual(tokens("Mt._St._Helens_(2).JPG"), ["mount", "saint", "helens", "2"])
        self.assertEqual(tokens("Half Dome.jpeg"), ["half", "dome"])

class Photos(unittest.TestCase):
    def test_not_photographs(self):
        J = "image/jpeg"
        self.assertTrue(is_photo("Eagle Peak.jpg", ["Eagle Peak"], J))
        self.assertFalse(is_photo("Eagle Peak.png", [], "image/png"))
        self.assertFalse(is_photo("Eagle Peak.svg", [], "image/svg+xml"))
        self.assertFalse(is_photo("Eagle Peak trail map.jpg", [], J))
        self.assertFalse(is_photo("Eagle Peak topo.jpg", [], J))
        self.assertFalse(is_photo("Eagle Peak summit sign.jpg", [], J))
        self.assertFalse(is_photo("Eagle Peak historical marker.jpg", [], J))
        self.assertFalse(is_photo("Eagle Peak postcard 1910.jpg", [], J))
        self.assertFalse(is_photo("Eagle Peak.jpg", ["Maps of Yosemite National Park"], J))
        self.assertFalse(is_photo("Eagle Peak.jpg", ["Historical markers in California"], J))
        self.assertFalse(is_photo("Light.jpg", ["Historic American Buildings Survey of California"], J))
        self.assertFalse(is_photo("Eagle Peak.jpg", ["Satellite pictures of California"], J))
        self.assertFalse(is_photo("Jamaica Beach TX banner.jpg", ["Jamaica Beach, Texas"], J))
        self.assertFalse(is_photo("Eagle Peak.jpg", ["Wikivoyage banners of Texas"], J))
        self.assertFalse(is_photo("Texas - Bolivar Point - DPLA - ff60.jpg", ["Media contributed by the Digital Public Library of America"], J))

    def test_own_name_is_not_held_against_it(self):
        J = "image/jpeg"
        self.assertTrue(is_photo("Sign Hill, South San Francisco.jpg", ["Sign Hill"], J, ["Sign Hill"]))
        self.assertTrue(is_photo("Map Rock.jpg", [], J, ["Map Rock"]))
        self.assertFalse(is_photo("Map of Map Rock.jpg", ["Maps of Idaho"], J, ["Map Rock"]))
        self.assertTrue(is_photo("Signal Hill.jpg", ["Signal Hill"], J, ["Signal Hill"]))

    def test_not_the_place(self):
        J = "image/jpeg"
        for t in ("SurfsideBeachTownhall.jpg", "SurfsideBeachEMS.jpg", "Jamaica Beach Texas Post Office CPU 77554.jpg",
                  "JamaicaBeachCityHall0.JPG", "Citizens of Jamaica Beach, Texas - panoramio.jpg", "Stinson Beach School.jpg"):
            self.assertFalse(is_photo(t, [], J, ["Surfside beach", "Jamaica Beach", "Stinson Beach"]) and
                             any(names_place(t, n) for n in ("Surfside beach", "Jamaica Beach", "Stinson Beach")), t)
        self.assertTrue(is_photo("Church Rock at dawn.jpg", [], J, ["Church Rock"]))

    def test_subject_is_not_the_place(self):
        J, n = "image/jpeg", ["Ocean Beach", "Sharp Park Beach", "Sugarloaf Mountain", "Seal Rocks"]
        self.assertFalse(is_photo("Calidris alba at Ocean Beach, San Francisco.jpg", ["Birds of Ocean Beach, San Francisco", "Ocean Beach"], J, n))
        self.assertFalse(is_photo("Beach whale, Sharp Park Beach.jpg", ["Sharp Park Beach"], J, n))
        self.assertFalse(is_photo("Sharp Park Beach.jpg", ["Sharp Park Beach", "People with dead whales"], J, n))
        self.assertFalse(is_photo("Laurelwood Park and Sugarloaf Mountain.jpg", [], J, n, "Cub Scouts, Laurelwood Park and Sugarloaf Mountain"))
        self.assertTrue(is_photo("Seal Rocks from Ocean Beach.jpg", ["Seal Rocks", "Ocean Beach"], J, n, "Seal Rocks at sunset"))
        self.assertTrue(is_photo("Ocean Beach at dusk.jpg", ["Ocean Beach", "Sunsets of California"], J, n, "Ocean Beach, looking south"))

    def test_species_categories(self):
        for c in ("Calidris alba", "Aurelia labiata", "Megaptera novaeangliae", "Calidris alba (flocks)", "Limosa fedoa in flight",
                  "Armeria maritima subsp. californica"):
            self.assertTrue(species(c), c)
        for c in ("Ocean Beach", "Retouched pictures", "Extracted images", "Sea stacks", "Low tide", "Rock formations",
                  "Coastal erosion", "Self-published work", "Mountain vista", "Baker Beach"): self.assertFalse(species(c), c)
        self.assertFalse(is_photo("Negative low tide at Ocean Beach 1.jpg", ["Aurelia labiata", "Ocean Beach, San Francisco"], "image/jpeg", ["Ocean Beach"]))

    def test_category_is_this_kind_of_place(self):
        town = ["Cities in Brazoria County, Texas", "Beaches of Texas", "Populated coastal places in Texas"]
        self.assertFalse(category_is_kind(town, "beach"))                         # Surfside Beach the city
        self.assertTrue(category_is_kind(["Beaches of San Mateo County, California", "Pacifica, California"], "beach"))
        self.assertTrue(category_is_kind(["Mountains of Santa Clara County, California", "Santa Cruz Mountains"], "peak"))
        self.assertFalse(category_is_kind(["Beaches of Texas"], "peak"))
        self.assertFalse(category_is_kind([], "peak"))
        self.assertFalse(category_is_kind(["Neighborhoods in San Francisco", "Hills of San Francisco"], "peak"))
        self.assertTrue(category_is_kind(["Waterfalls of Marin County, California"], "waterfall"))
        self.assertTrue(category_is_kind(["Lighthouses in California"], "lighthouse"))

    def test_licence_gate(self):
        for ok in ("Public domain", "PD", "CC0", "CC BY 2.0", "CC BY-SA 4.0", "CC-BY-SA-3.0", "cc by 4.0"):
            self.assertTrue(OK_LICENSE.match(ok), ok)
        for bad in ("CC BY-NC 2.0", "CC BY-NC-SA 4.0", "CC BY-ND 2.0", "Fair use", "", "Copyrighted", "GFDL"):
            self.assertFalse(OK_LICENSE.match(bad), bad)

    def test_settlement(self):
        self.assertTrue(settlement("Unincorporated community in California"))
        self.assertTrue(settlement("City in Texas, United States"))
        self.assertTrue(settlement(None)); self.assertFalse(settlement(""))
        self.assertFalse(settlement("Mountain in Mariposa County, California"))
        self.assertFalse(settlement("Beach in New York City"))
        self.assertFalse(settlement("Tidefall in Point Reyes National Seashore, California, United States"))

class Ranking(unittest.TestCase):
    def m(self, w=4000, h=3000, assess=""): return {"w": w, "h": h, "assess": assess}

    def test_order(self):
        s = lambda rule, kind="peak", title=False, **k: score(self.m(**k), rule, title, kind)
        self.assertGreater(s("wikidata-image"), s("depicts")); self.assertGreater(s("depicts"), s("category"))
        self.assertGreater(s("category"), s("article+title")); self.assertGreater(s("article+title"), s("title+near"))
        self.assertGreater(s("title+near"), s("article+category"))
        self.assertGreater(s("category", title=True), s("category"))
        self.assertGreater(s("category", assess="featured"), s("wikidata-image"))            # a featured picture leads
        self.assertGreater(s("title+near", assess="quality"), s("title+near", assess="valued"))
        self.assertGreater(s("title+near"), s("title+near", w=3000, h=4000))                 # landscape before portrait
        self.assertGreater(s("title+near"), s("title+near", w=12000, h=1500))                # and before a long strip
        self.assertGreater(s("title+near"), s("title+near", w=1600, h=1200))                 # larger before smaller
        self.assertGreater(s("article+category"), s("depicts" + FROM))                       # "view from" last ...
        self.assertGreater(s("title+near" + FROM, kind="view"), s("article+category", kind="view"))  # ... except at a viewpoint

    def test_pick(self):
        pics = [(50 - i, {"file": f"Alamere Falls ({8483493648 + i}).jpg"}) for i in range(4)] + [(10, {"file": "Top of Alamere Falls.jpg"})]
        got = [p["file"] for p in pick(pics)]
        self.assertEqual(got, ["Alamere Falls (8483493648).jpg", "Alamere Falls (8483493649).jpg", "Top of Alamere Falls.jpg"])
        self.assertEqual(len(pick([(i, {"file": f"{chr(65 + i)} view.jpg"}) for i in range(9)])), 5)
        self.assertEqual(series("Half Dome 2.jpg"), series("Half Dome 3.jpg"))
        self.assertEqual(series("Sharp Park Beach 6 2018-06-18.jpg"), series("Sharp Park Beach 7 2018-06-18.jpg"))
        self.assertNotEqual(series("Half Dome.jpg"), series("Half Dome at dusk.jpg"))

if __name__ == "__main__":
    unittest.main()
