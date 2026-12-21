import CoreLocation
import Foundation

/// Hero photos picked by looking at them: the peak or the view itself, good light, sharp, a crop that survives the fade.
/// A place matches by name and by being within 3 km. The licence and author come from Commons when the file is fetched.
enum Curated {
    struct Hero: Sendable { var name: String; var lat, lon: Double; var file: String }

    static let heroes: [Hero] = [
        Hero(name: "East Peak", lat: 37.9293, lon: -122.5776, file: "File:View of San Francisco Bay area from Mount Tamalpais East Peak.jpg"),
        Hero(name: "Mount Davidson", lat: 37.7383, lon: -122.4536, file: "File:View from Mount Davidson (4426561600).jpg"),
        Hero(name: "Lands End", lat: 37.7876, lon: -122.5050, file: "File:Lands End SFCA 20150923.jpg"),
        Hero(name: "Rodeo Beach", lat: 37.8320, lon: -122.5390, file: "File:Rodeo Beach, Marin Headlands (October 2026).jpg"),
        Hero(name: "Point Bonita Lighthouse", lat: 37.8156, lon: -122.5297, file: "File:Point Bonita Lighthouse-2523.jpg"),
        Hero(name: "Point Reyes Lighthouse", lat: 37.9958, lon: -123.0234, file: "File:Point Reyes Lighthouse in December 2019.jpg"),
        Hero(name: "Indian Rock", lat: 37.8926, lon: -122.2723, file: "File:Indian Rock at night (2462980435).jpg"),
        Hero(name: "Sutro Baths", lat: 37.7804, lon: -122.5138, file: "File:Sutro Baths, Richmond District, San Francisco.jpg"),
        Hero(name: "China Beach", lat: 37.7884, lon: -122.4910, file: "File:San Francisco - Golden Gate Bridge (7232888844).jpg"),
        Hero(name: "Mount Diablo", lat: 37.8816, lon: -121.9142, file: "File:Looking down a ridge from the summit of Mount Diablo to the Sacramento River Delta. - P6193674 (27886189182).jpg"),
        Hero(name: "Twin Peaks", lat: 37.7544, lon: -122.4477, file: "File:View from Twin Peaks, San Francisco 2023-02-19 09.jpg"),
        Hero(name: "Bernal Heights Park", lat: 37.7432, lon: -122.4148, file: "File:Trail on Bernal Heights Park. (4282190347).jpg"),
        Hero(name: "Muir Beach Overlook", lat: 37.8625, lon: -122.5866, file: "File:Pacific coastline as seen from Muir Beach Overlook in January 2020.jpg"),
        Hero(name: "Battery Spencer", lat: 37.8297, lon: -122.4831, file: "File:Golden Gate Bridge Above the Fog from Battery Spencer.jpg"),
        Hero(name: "Mission Peak", lat: 37.5127, lon: -121.8805, file: "File:Mission Peak.JPG"),
        Hero(name: "Corona Heights", lat: 37.7652, lon: -122.4380, file: "File:Corona Heights - San Francisco, CA.jpg"),
    ]

    /// The curated hero for a place, if there is one.
    static func hero(name: String, lat: Double, lon: Double) -> Hero? {
        let key = Hidden.key(name)
        return heroes.first { h in
            let k = Hidden.key(h.name)
            let near = CLLocation(latitude: lat, longitude: lon).distance(from: CLLocation(latitude: h.lat, longitude: h.lon)) < 3_000
            return near && (k == key || key.contains(k) || k.contains(key))
        }
    }

    /// The Commons query for one file's image and licence.
    static func url(_ file: String) -> URL {
        var c = URLComponents(string: "https://commons.wikimedia.org/w/api.php")!
        c.queryItems = [.init(name: "action", value: "query"), .init(name: "format", value: "json"), .init(name: "formatversion", value: "2"),
                        .init(name: "titles", value: file), .init(name: "prop", value: "imageinfo"), .init(name: "iiprop", value: "url|size|mime|extmetadata"),
                        .init(name: "iiurlwidth", value: "1600"), .init(name: "iiextmetadatafilter", value: "Artist|LicenseShortName")]
        return c.url!
    }
}
