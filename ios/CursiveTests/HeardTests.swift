import XCTest
@testable import Cursive

/// Wishes typed in other languages. The words stand here, so this runs without the language files.
final class HeardTests: XCTestCase {
    private func hears(_ code: String, _ words: Heard.Words, _ said: [(typed: String, english: String)], line: UInt = #line) {
        for s in said { XCTAssertEqual(Heard.inEnglish(s.typed, words, code: code), s.english, "\(code): \(s.typed)", line: line) }
    }

    func testGerman() {
        hears("de", [("sunrise", "sonnenaufgang*"), ("above the clouds", "über den wolken"), ("run", "lauf*, jogg*"), ("hike", "wander*"), ("forest", "wald"), ("tomorrow", "morgen, morgen früh"),
                     ("tonight", "heute abend"), ("60 minutes", "eine stunde"), ("30 minutes", "halbe stunde"), ("minutes", "minuten"), ("hours", "stunde, stunden"), ("km", "km, kilometer")], [
            ("Morgen früh Sonnenaufgang über den Wolken", "tomorrow sunrise above the clouds"),
            ("am Morgen laufen", "morning run"), ("Montag Morgen laufen", "monday morning run"), ("übermorgen laufen", "übermorgen run"),
            ("2,5 km laufen", "2.5 km run"), ("fünfundzwanzig Minuten joggen", "25 minutes run"), ("anderthalb Stunden wandern", "1.5 hours hike"),
            ("Wandern bei Füssen", "hike bei Füssen"),
        ])
    }

    func testSpanish() {
        hears("es", [("run", "correr"), ("hike", "caminata*"), ("beach", "playa"), ("tomorrow", "mañana"), ("weekend", "sábado"), ("60 minutes", "una hora"), ("30 minutes", "media hora"),
                     ("hours", "hora, horas, h"), ("km", "km, kilómetro, kilómetros"), ("near", "cerca de")], [
            ("caminata de una hora y media", "hike de 90 minutes"), ("correr 2 horas y media", "run 2.5 hours"), ("correr media hora", "run 30 minutes"),
            ("correr cinco kilómetros pasado mañana", "run 5 km in 2 days"), ("mañana por la mañana correr", "tomorrow por morning run"),
            ("el lunes por la mañana correr", "el monday por morning run"), ("correr a las 7 h", "run at 7"),
            ("playa cerca de Málaga", "beach near Málaga"), ("correr 10.000 m", "run 10000 m"),
        ])
    }

    func testFrench() {
        hears("fr", [("run", "courir, course"), ("sunset", "coucher de soleil"), ("waterfall", "cascade*"), ("tomorrow", "demain"), ("60 minutes", "une heure"), ("hours", "heure, heures, h"),
                     ("minutes", "minutes"), ("km", "km, kilomètres"), ("near", "près de, près d'")], [
            ("courir une heure et demie", "run 90 minutes"), ("course après-demain", "run in 2 days"), ("courir demain", "run tomorrow"),
            ("courir vingt-cinq minutes", "run 25 minutes"), ("courir 7,5 km", "run 7.5 km"), ("cascade près d’Annecy", "waterfall near Annecy"),
        ])
    }

    func testJapanese() {
        hears("ja", [("run", "走, 走る, ラン, ランニング"), ("walk", "散歩"), ("peak", "山"), ("beach", "海"), ("weekend", "土曜日"), ("60 minutes", "一時間"), ("minutes", "分"), ("hours", "時間"), ("km", "km, キロ")], [
            ("5km走る", "5 km run"), ("三十分散歩", "30 minutes walk"), ("一時間半ランニング", "1.5 hours run"), ("土曜日に十キロ走る", "saturday に 10 km run"),
            ("一緒に散歩", "一緒に walk"), ("岡山の山", "岡山の peak"), ("北海道の海", "北海道の beach"), ("フランスで朝ラン", "フランスで朝 run"),
        ])
    }

    func testChinese() {
        let simple: Heard.Words = [("run", "跑步, 跑"), ("hike", "徒步"), ("ride", "骑行"), ("weekend", "周六, 星期六"), ("60 minutes", "一小时, 一个小时"), ("30 minutes", "半小时"),
                                   ("minutes", "分钟"), ("hours", "小时, 个小时"), ("km", "公里"), ("nearby", "附近"), ("near", "附近")]
        hears("zh-Hans", simple, [
            ("周六跑步", "saturday run"), ("一起跑步一小时", "一起 run 60 minutes"), ("两小时徒步", "2 hours hike"), ("一个半小时徒步", "1.5 hours hike"), ("两个半小时骑行", "2.5 hours ride"),
            ("跑十公里", "run 10 km"), ("徒步四十五分钟", "hike 45 minutes"), ("附近跑步", "nearby run"),
        ])
        hears("zh-Hant", [("run", "跑步, 跑"), ("weekend", "週六"), ("hours", "小時, 個小時")], [("週六跑步兩個小時", "saturday run 2 hours"), ("跑步兩個半小時", "run 2.5 hours")])
    }

    func testArabic() {
        hears("ar", [("run", "جري"), ("walk", "مشي"), ("beach", "شاطئ, بحر"), ("forest", "غابة"), ("cafe", "قهوة"), ("tomorrow", "غدا"), ("60 minutes", "ساعة"), ("minutes", "دقائق"), ("hours", "ساعات"), ("km", "كم")], [
            ("جري ٥ كم غدًا", "run 5 km tomorrow"), ("جري ٢٫٥ كم", "run 2.5 km"), ("مشي ساعتين", "walk 2 hours"), ("مشي ساعة ونصف", "walk 90 minutes"), ("مشي خمس دقائق", "walk 5 minutes"),
            ("مشي بالغابة وقهوة", "walk forest cafe"), ("مشي للبحر", "walk beach"), ("جري بعد غد", "run in 2 days"),
        ])
        hears("he", [("run", "ריצה"), ("forest", "יער"), ("tomorrow", "מחר"), ("60 minutes", "שעה"), ("km", "ק״מ")], [
            ("ריצה מהיער", "run forest"), ("ריצה שעתיים", "run 2 hours"), ("ריצה שעה וחצי", "run 90 minutes"), ("ריצה 5 ק\"מ מחר בשעה 7", "run 5 km tomorrow at 7"),
        ])
    }

    func testHindi() {
        hears("hi", [("run", "दौड़*"), ("peak", "पहाड़*"), ("tomorrow", "कल"), ("minutes", "मिनट"), ("hours", "घंटे, घंटा"), ("km", "किमी, किलोमीटर")], [
            ("५ किमी दौड़", "5 km run"), ("२.५ किमी दौड़ना", "2.5 km run"), ("कल पहाड़ों में दौड़", "tomorrow peak में run"), ("दो घंटे दौड़", "2 hours run"), ("डेढ़ घंटे दौड़", "1.5 hours run"), ("तीस मिनट दौड़", "30 minutes run"),
        ])
    }

    func testTurkish() {
        hears("tr", [("run", "koşu*"), ("sunset", "gün batımı*"), ("tomorrow", "yarın*"), ("60 minutes", "bir saat"), ("hours", "saat*"), ("km", "km, kilometre*"), ("near", "yakınında")], [
            ("YARIN 5 KM KOŞU", "tomorrow 5 km run"), ("yarin kosu", "tomorrow run"), ("Yarın gün batımı", "tomorrow sunset"), ("iki saat koşu", "2 hours run"), ("bir buçuk saat koşu", "1.5 hours run"),
            ("yarından sonra koşu", "in 2 days run"), ("Iğdır yakınında koşu", "Iğdır near run"),
        ])
    }

    /// A line for each letter of a sentence must not end the app: 十 is no number that `Double` reads.
    func testNumbersAreAlwaysDigits() {
        XCTAssertEqual(Heard.inEnglish("跑百公里", [("run", "跑"), ("km", "公里")], code: "zh-Hans"), "run km")
        XCTAssertEqual(Heard.inEnglish("跑一百公里", [("run", "跑"), ("km", "公里")], code: "zh-Hans"), "run 100 km")
    }
}
