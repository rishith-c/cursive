import SwiftUI

/// The light a look gives to the top of a page, until it becomes paper: one source, one long fall, no picture (design,
/// "One light"). The light looks carry near-black words. The dark ones carry white words down to where `words` ends and only
/// then go out into the paper, through their own light and never through grey.
struct ThemeGround: View, Equatable {
    var theme: Theme
    /// Light enough for near-black words all the way down, with every look: for a page whose words stay as they are.
    var pale = false
    /// How far down words stand on it, as a part of its height. A little further it is paper.
    var words = 0.47
    /// The part of its height it takes from the words to the paper: short after a dark light, so that the words on the paper
    /// can begin soon; long after a light one, on which they stand anywhere.
    static func fall(_ theme: Theme) -> Double { theme.dark ? 0.25 : 0.45 }

    var body: some View {
        Group {
            if theme == .sky { Ground() } else {
                ZStack(alignment: .top) {
                    Lights(theme: theme, pale: pale && theme.dark, words: words)
                    if theme == .clouds { Veil() } else if theme == .stars, !pale { Stars(until: words) }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// The colours of a look as a mesh of seven across.
private struct Lights: View {
    var theme: Theme, pale: Bool, words: Double
    var body: some View {
        let light = theme.light
        // Pale, a dark look shows only how it goes out.
        let rows = Array(light.rows.dropFirst(pale ? Theme.Light.held : 0)), held = pale ? 0 : Theme.Light.held
        let last = min(1, words + ThemeGround.fall(theme)), lean = abs(light.lean)
        // Down to the end of the words the rows lie evenly and flat; from there on they lean, only ever downwards.
        let ends = rows.indices.map { i in held == 0 ? last * Double(i) / Double(rows.count) : i < held ? words * Double(i) / Double(held - 1) : words + (last - words) * Double(i - held + 1) / Double(rows.count - held + 1) } + [last]
        var points: [SIMD2<Float>] = [], colours: [Color] = []
        for (i, y) in ends.enumerated() {
            let share = held == 0 ? (i == 0 ? 0 : 1) : i < held - 2 ? 0 : i == held - 2 ? 0.5 : 1
            for c in 0..<Theme.Light.across {
                let x = Double(c) / Double(Theme.Light.across - 1), low = light.lean > 0 ? 1 - x : x
                points.append(SIMD2(Float(x), Float(min(1, y + 2 * lean * low * share))))
                colours.append(i < rows.count ? rows[i][c] : Kit.paper)
            }
        }
        for c in 0..<Theme.Light.across { points.append(SIMD2(Float(c) / Float(Theme.Light.across - 1), 1)); colours.append(Kit.paper) }
        return MeshGradient(width: Theme.Light.across, height: ends.count + 1, points: points, colors: colours, background: Kit.paper, colorSpace: .perceptual)
            // The light falls from the same side in every language: the painting was made for one.
            .environment(\.layoutDirection, .leftToRight)
    }
}

/// One thin cloud in the sun, painted from numbers and not from a photo.
private struct Veil: View {
    var body: some View {
        // Its own size on the narrowest side of a phone, and across the whole width on a wide one.
        GeometryReader { g in Image("Veil").resizable().scaledToFit().frame(width: g.size.width) }.clipped().environment(\.layoutDirection, .leftToRight)
    }
}

/// Points of light over the first part of a night, fewer towards its end. The same ones every time.
private struct Stars: View {
    /// How far down they stand, as a part of the height.
    var until: Double
    /// Across, down (both from 0 to 1), how large, how bright.
    private static let all: [(Double, Double, Double, Double)] = {
        var seed: UInt64 = 893_629
        func next() -> Double { seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407; return Double(seed >> 33) / Double(1 << 31) }
        return (0..<96).map { _ in let x = next(), y = next(), s = next(), b = next(); return (x, y * y * 0.6 + y * 0.4, s > 0.9 ? 1.2 : s > 0.55 ? 0.8 : 0.5, 0.4 + 0.6 * b) }
    }()
    var body: some View {
        Canvas { c, size in
            // In a small picture of it a few, and finer: all of them would be snow.
            let small = size.width < 120
            for (x, y, large, b) in small ? Self.all.prefix(18) : Self.all[...] where y < until {
                let r = small ? large * 0.6 : large
                let fade = min(1, (until - y) / 0.2)
                c.fill(Path(ellipseIn: CGRect(x: x * size.width - r, y: y * size.height - r, width: 2 * r, height: 2 * r)), with: .color(.white.opacity(b * fade)))
            }
        }
    }
}

extension Theme {
    /// The colours of a look from the top of a page down: ten rows of seven, taken from its painting. The first eight stand
    /// under the words, the last two lead out into the paper.
    struct Light {
        var rows: [[Color]]
        /// How much lower the edge to the paper lies at the left than at the right, as half a part of the height.
        var lean: Double
        static let across = 7, held = 8
    }
    /// Made once: a page asks for it with every change.
    @MainActor var light: Light {
        if let l = Self.made[self] { return l }
        let l = Light(rows: painted.0.split(separator: " ").map { row in Self.each(row).map { Color(hex: $0) } }, lean: painted.1)
        Self.made[self] = l
        return l
    }
    @MainActor private static var made: [Theme: Light] = [:]
    static func each(_ row: Substring) -> [String] { stride(from: 0, to: row.count, by: 6).map { String(row.dropFirst($0).prefix(6)) } }

    /// White words stand on it, and the signs over it are white.
    var dark: Bool { [.midnight, .graphite, .alpine, .tailwind, .dusk, .forest, .aurora, .fire, .stars].contains(self) }
    /// Its colour where white words stand on it, for links and for thin marks on paper: at least 4.6 to 1.
    var deep: Color { Color(hex: pair.0) }
    /// The same family, light: a ground for near-black marks, at least 6 to 1.
    var main: Color { Color(hex: pair.1) }
    private var pair: (String, String) {
        switch self {
        case .sky: ("#0063D9", "#7CC2FF")
        case .pearl: ("#565F70", "#E9E8E3")
        case .midnight: ("#132644", "#94A5C4")
        case .graphite: ("#3B4046", "#B5BABD")
        case .rose: ("#A33F50", "#F0B0AF")
        case .mint: ("#0F6B54", "#9BDDC6")
        case .snow: ("#376089", "#D3E9FF")
        case .meadow: ("#396417", "#A9D988")
        case .clay: ("#9F3D25", "#EB9978")
        case .alpine: ("#0048C9", "#76B6FF")
        case .tailwind: ("#0B5A66", "#6FC0C6")
        case .clouds: ("#0063CA", "#83C8FF")
        case .tide: ("#006770", "#8FD9E1")
        case .dawn: ("#9D4519", "#FFBA83")
        case .dusk: ("#92364B", "#F2A59A")
        case .forest: ("#155336", "#91C69C")
        case .lake: ("#3F6687", "#A9CDE6")
        case .four: ("#326662", "#A6D7C9")
        case .gold: ("#835714", "#E8BA66")
        case .aurora: ("#006249", "#62D8AC")
        case .fire: ("#C92F10", "#FF9065")
        case .stars: ("#1B4691", "#80AEFF")
        }
    }

    /// Sampled from the paintings of the family; white words have at least 5.8 to 1 on the first eight rows of the dark ones,
    /// near-black ones 5.6 to 1 on the light ones.
    var painted: (String, Double) {
        switch self {
        case .sky: ("419FFF419FFF419FFF419FFF419FFF419FFF419FFF", 0)
        case .pearl: ("D1DBE8D1DCE8D4DDE9D8E1EBDDE5EEE4EAF1EBEFF3 D7E0EBD8E1EBDBE3EDE0E7EFE6EBF2EDF1F5F3F3F5 E0E7EFE1E8F0E5EBF1EBEFF4F2F5F7F7F7F7F9F5F2 EBEFF4EEF1F5F3F6F8F9FAFBFBFBFAFBF7F3FAF2ED FAFBFBFDFDFDFFFFFEFDFCFBFBF7F4FAF3EDF9EFE8 FEFDFCFEFDFBFDFAF8FCF7F3FBF3EEFAF1EAF9EEE7 FCF8F6FCF8F5FCF6F3FBF5F0FBF3EEFBF1EBFAF0E9 FDF8F5FCF7F4FCF7F3FCF6F2FCF5F1FCF4EFFBF3EE FDFAF8FDFAF7FDF9F7FDF9F6FDF8F6FDF8F5FDF8F5 FEFDFDFEFDFCFEFDFCFEFDFCFEFDFCFEFDFCFEFDFC", 0.03)
        case .rose: ("EBACADECADAEEDB1B1EFB7B6F1BFBDF4C8C5F6CFCB EEB4B4EFB6B5F0BAB9F2C1BEF5C9C6F7D1CDF8D6D2 F2BFBDF2C2BFF4C6C3F6CDC9F8D5D0F9DBD6FADDD8 F5CBC8F6CECAF7D3CFF9D9D4FADFDAFBE3DEFBE2DD F9D9D4FADCD7FBE0DBFCE5E0FDE9E3FDE9E4FCE5E0 FCE7E2FDEAE5FDEDE8FEF0EBFEF0EBFDEEE9FCE8E3 FEF2EEFEF4F0FFF6F2FFF7F2FEF5F1FEF1EDFCEAE7 FFF9F6FFFAF7FFFAF8FFFAF7FEF7F4FEF3F1FDEEEB FFFCFAFFFCFBFFFCFBFFFBFAFFF9F8FEF6F5FDF3F2 FFFEFEFFFEFEFFFEFDFFFDFDFFFDFCFFFCFCFEFBFB", 0.02)
        case .mint: ("C9ECDEC0E9D9B3E3D2A6DECB9CD9C595D6C192D4BF D2F0E4CDEFE1C3EADBB6E5D4ACE0CEA4DCC9A0DBC7 DBF4E9DAF4E8D3F1E5C9EDDFBFE8D9B6E5D4B2E3D1 E0F6EBE3F7EEE1F6ECDAF4E8D1F0E3C9EDDFC4EBDC E1F6ECE9F9F1EBFAF2E8F9F1E3F7EDDCF5EAD6F2E6 E2F6EDECFAF3F2FDF6F3FDF7F1FCF5EDFBF3E8F9F1 E3F6EEEDFAF4F4FDF8F8FEFAF9FFFAF7FEF9F4FDF8 E7F7F0EFFAF5F5FDF8F9FEFBFBFFFCFBFFFCFAFFFB EEF9F5F3FBF7F7FDFAFAFEFCFCFFFDFDFFFDFCFFFD F9FDFBFAFDFCFCFEFDFDFEFEFDFFFEFEFFFEFEFFFE", -0.02)
        case .snow: ("E7F3FEEDF6FEF3F9FFF8FCFFFCFEFFFEFFFFFEFFFF EDF6FEF3F9FFF8FCFFFCFEFFFEFFFFFFFFFFFEFFFF F1F8FFF7FBFFFBFDFFFEFFFFFFFFFFFEFFFFFBFDFF F2F9FFF8FCFFFCFEFFFEFEFFFEFFFFFBFDFFF5FAFF F1F8FFF7FBFFFAFDFFFBFDFFFAFDFFF5FAFFEAF4FE EFF7FFF4F9FFF7FBFFF7FBFFF3F9FFEBF4FEDDEDFE EDF5FEF1F8FFF2F8FFF0F7FFEBF4FEE2EFFED6E8FD EDF6FEEFF7FEEFF7FEEDF5FEE8F2FEE0EEFED8E9FD F1F8FEF2F8FFF2F8FEEFF6FEECF4FEE8F2FEE3EFFE FAFCFFFAFCFFFAFCFFF9FCFFF8FBFFF7FAFFF6FAFF", 0.02)
        case .meadow: ("83C0788FC77F97CC8499CD8694CA838BC47D7EBD76 97CC84A5D38EAED895AFD996A8D5929CCE898CC57F B0D997BFE1A4C7E5ABC7E5ABBFE1A4B0D9989DCE8A CAE6ADD9EEBCE0F1C3DEF0C1D4EBB8C3E3A9AED898 E1F1C5EEF7D2F2F9D7EFF7D4E5F3C9D4EBB9BFE0A7 F4FADCFBFDE4FCFDE6F9FCE1F0F8D8E3F2CBD2EABB FDFDEAFFFEEDFDFEEBFAFCE8F5FAE2EDF7DAE1F1CF FDFEF1FCFDEFF9FCEDF7FBEAF5FAE8F1F9E4EBF6DF FCFDF4FAFDF2F8FCF0F6FBEFF6FBEEF5FBEDF3F9EC FDFEFBFCFEFAFBFDF9FBFDF9FBFDF9FBFDF9FBFDF9", 0.02)
        case .clay: ("FCBB89FECC97FFD49DFECF99FCC08DF8AD7DF29C6F FEC994FFD59EFFD49DFDC793FAB584F5A375EF9369 FECF99FFD19AFEC792FBB684F7A576F1956AEC8961 FEC893FDC18EFAB382F7A274F29469ED8961E9815A FBB988F9AD7FF69F73F29369EE8962EA825DE67D59 F9B089F7A680F49C78F19573EE906FEB8C6CE98869 F9B497F7AE92F5A98EF4A68BF2A389F0A188EE9F86 FBC5B2FAC3B0F9C0AEF8BFADF6BEACF5BCABF4BBAA FDDBD0FCDACFFCD9CEFBD9CEFBD8CDFAD7CDF9D7CC FEF4F1FEF4F1FEF4F1FEF4F1FEF4F1FEF4F0FEF3F0", 0.03)
        case .clouds: ("499DEB479BEA4498E94196E83F94E83D92E73D92E7 51A4EE50A3ED4EA1ED4B9FEC499DEB489CEB479BEB 5AACF159ACF158ABF057A9F055A8EF54A7EF54A7EF 62B4F463B4F463B4F462B4F461B3F361B3F361B3F3 6DBCF76FBEF770BFF770BFF871C0F871C0F871C0F8 85C9FA87CBFA89CDFB8ACEFB8BCFFC8CD0FC8CD0FC A3D8FCA5DAFDA7DCFEA8DDFEA9DEFEAADFFFAADFFF C1E5FEC3E7FEC4E8FFC5E9FFC6EAFFC7EBFFC7EBFF DBF0FFDCF1FFDDF2FFDEF3FFDEF3FFDFF4FFDFF4FF F5FBFFF5FBFFF5FBFFF6FCFFF6FCFFF6FCFFF6FCFF", 0.01)
        case .tide: ("7DD1E17CD0E079CCDF73C7DD6BC0DA61BAD755B5D5 8CDDE68BDCE685D8E47ED2E176CADE6DC2DB61BBD7 ACEBECACECEDA1E8EB90DFE781D5E377CBDF6CC2DB D1F8F2D5FCF5CDF9F3B6F0EE98E3E882D6E375CBDE E0F9F1E3FEF6E3FFF8D9FCF5BDF0EE9BE2E883D5E3 E8F3E7E8F6EBE7F9F0E6FBF4DCF8F2C1EDEDA3E1E8 EFEEE0EEF0E2EEF2E5EDF5EBEAF7EFE0F4F0C8ECEE F4F0E3F4F0E4F4F1E5F4F3E9F3F5EDF0F7F0E5F4F1 F9F5ECF9F5ECF9F5EDF9F6EFF8F7F1F8F9F3F5F9F5 FDFCF9FDFCF9FDFCF9FDFCFAFDFCFAFDFDFBFDFDFB", -0.03)
        case .dawn: ("7EBAF67EBAF680BBF684BDF68AC0F591C4F598C7F4 8EC2F58EC2F590C3F594C6F49AC9F4A0CCF3A6CFF2 A1CCF3A2CDF3A4CEF2A8D1F2AED4F1B5D7F0BAD9EE B8D9EFBADAEFBEDCEFC3DEEECAE0EDCFE2EBD2E2E9 DBE8EBDFEAEAE3ECEAE7EEE9EAEEE8EAECE6E9E8E2 F8F6E9FBF8EAFDF9EAFCF8E9FAF4E7F8EFE1F7E8DA FDF7EBFEF8EBFDF6EAFDF3E6FDEFE1FDE9DAFDE4D4 FEF0E4FEEFE3FFEEE1FFECDFFFEADCFFE8D9FFE6D7 FFF1E8FFF1E8FFF0E7FFEFE6FFEFE5FFEEE4FFEEE3 FFFAF7FFFAF7FFFAF7FFFAF6FFFAF6FFF9F6FFF9F6", 0.02)
        case .lake: ("B6D0E4B6D0E4B5CFE3B4CFE3B5CFE3B6D0E4B7D0E4 BFD4E5BFD4E5BFD4E5BFD4E5BFD4E5C0D5E5C1D5E5 CBDAE7CBDAE7CCDAE7CCDAE7CDDAE7CDDBE7CDDBE7 D8E0E9DBE1E9DDE2EADEE3EADFE3EADEE3EADDE2EA E7E7EBEDEAECF2ECEDF5EDEEF5EEEEF3EDEDEFEAED F0ECEEF6EFEFFCF2F1FFF3F1FEF3F1FBF2F0F6EFEF EEEEF0F2EFF1F4F1F2F5F1F2F5F1F2F3F0F1F0EEF1 ECEFF3EDEFF3EDEFF3EDEFF3ECEFF3ECEFF3EBEFF3 F0F4F7F0F3F7F0F3F7EFF3F7EFF3F7EFF3F7EFF3F7 FAFBFCFAFBFCFAFBFCF9FBFCF9FBFCF9FBFCF9FBFC", 0.01)
        case .four: ("E7AF92EABDA5EDCEBEEDE3DAD8E7E0BDDED6A8D6CC E9B499ECC2AEEED6C9EEEBE5D6E6E2B7DBD5A2D3CA EBBCA3EDCAB8F0E0D7F0F0ECD1E4E1B1D7D39BCDC8 EEC7B0EFD4C5F2EAE4F0F1EEC8DFDFA9D0D193C6C7 F1D5C3F1DFD4F4F1EDECEFEEC0D7DEA2C7D18CBCC8 F5E4D7F4EBE3F6F5F2E5EBEEBED4E0A4C5D691B9CE F8F0E7F7F2EEF6F6F4E2EAEFC5D7E5B2CBDDA2C1D8 FBF6F1F9F7F4F6F7F6E5ECF2D3E0ECC6D8E7BCD1E4 FDFBF7FCFBF9F7F8F9EDF2F7E4ECF4DDE7F1D7E3EF FEFEFDFEFEFDFCFDFDF9FBFCF7F9FCF5F8FBF3F7FA", 0.02)
        case .gold: ("F6E0B6F6DDB1F0CC98EABE83E7B474E4AD68E2A861 F4DDB2FAEAC3F8E3BAF1D19FECC38AE9BA7DE7B474 EFD1A3F7E4BCFDF3D0FBEDC7F5DAACF0CC97ECC38A EAC490F1D4A7F9E9C3FEF7D7FEF5D3F9E6BDF4D8A9 E5B983EAC593F1D6AAF9E9C3FDF5D4FEF5D4FAEBC6 E4B885E8C190ECCB9FF2D8B0F7E5C2FAEDCCFAEDCC E7C095EAC69DECCCA5EFD3AFF3DBBAF5E2C3F7E6C8 EDCFB0EED2B4F0D6B9F2DABEF3DEC4F5E2C9F6E5CE F4E1CEF5E2D0F5E4D2F6E6D5F7E8D8F8EBDBF8ECDD FCF6F0FCF6F1FCF7F1FCF7F2FCF8F3FDF8F4FDF9F4", -0.03)
        case .midnight: ("040E1E040D1D040D1C040B19040A16030914030812 051125051125051022040E1E040C1A040A16030914 06152E06152D05132B051126040F20040C1B040A16 091C3A081B3907183406152D051226040E1F040C1A 22395E1F365B14294B091C3906152D051125040E1E 39527B3D557F364E771F355A0B1D3B06142B051022 182D501B3156253C622C436A1D3255091A35051226 071935071A370A1D3C1226471C315414274507162D 7F96C27B92BF778FBC728BB96E87B76A84B46680B1 CDD9EECBD7EDC8D5ECC6D3EBC4D2E9C1D0E8BFCEE7", 0.03)
        case .graphite: ("12151A13161B15181D1A1D2223262B31353944474B 15181D181B201D202526292E33363B474A4F5A5C61 1C1F242124292A2D32373A3F4D4F5460636753565A 272A2F2F32373C3F4352555A62656853565A44464A 34373C40434854575B5E6165515457424548393B3E 43464B51545856595D4C4F5240434637393C2F3135 4B4E524D5054474A4D3E404435383B2E3033282A2E 46484C4244483B3D413336392C2E3227292C242629 A9AEB2A4A9AEA0A5A99BA0A5979CA192979C8E9398 E0E3E6DEE1E5DDE0E3DBDEE2DADDE1D8DBDFD7DADE", 0.04)
        case .alpine: ("02339801339801339901349901349A00359B00369D 00359B00369C00369D00379E00389F0039A1003AA2 0038A00039A1003AA2003BA4003CA5003DA7003FA9 003BA4003DA6003EA80040AA0041AC0042AE0044B0 003FA90041AC0043AE0044B10046B30047B50049B7 0042AE0045B10047B50049B8004BBA004DBC004EBE 0046B30049B7004CBB004FBE0051C10054C30056C4 004BB8004EBC0052C10056C4005AC6005EC80362C8 7DBBFA7CBBFA7BBAFA7ABAFB78B9FB77B9FB76B8FB D3ECFED3ECFED3EDFED3EDFED3EDFFD3EEFFD3EEFF", 0.04)
        case .tailwind: ("00404C00414C00424E004551004A5601515C015963 00444F004651004954014E5901545F015C6600646E 004B56014E5901535D01596300616B006A73006D76 01545E015862005E68006770006F77006E77006973 005D6700636D006B74006F78006D7600687100636D 00666F006B74006C75006A7300656F00616B005E68 00687200687200667000636D005F69005C66005964 00656E00636D00606A005D67005964005762005560 82C9CE7FC7CC7CC4CA79C2C875C0C672BDC46FBBC2 D3EEEFD2EDEFD0EDEECFECEECEEBEDCCEBEDCBEAEC", 0.04)
        case .dusk: ("1C36611C36611C36611B36601B36601A35601A3560 1F38621F38611E38611E38611D37611C37611B3660 233A63223A62223A62213A622139621F38621E3861 283D64273D64273D63263C63253C63233B63223A62 3041652F41652E40652D40652C3F642A3E64293E64 4047673D46673B4567394567384467374466364366 5C5069584E69544D69514D694F4C694D4C694C4B68 8657678256677C55687855687354696F53696A5369 FF9C7CFD997BFA957AF8927AF58F79F38B78F08877 FFDCA6FED8A4FED5A1FDD19FFCCD9DFCCA9AFBC698", 0.03)
        case .forest: ("0A482A185532286339356C3F3A7041366D402C663B 074429145230256038336B3E3B7042396F4130683D 033F260D4A2C1A573328623930693D31693D2A643A 0139230542270E4C2C1755311F5B35215D361D5934 00332001392304402608472A0D4C2C0F4E2D0E4C2D 002D1D00321F003621013A23023E25033F26033F26 00291B002B1C002E1E00311F003320003521003521 00251900261A00281B002A1C002B1C002C1D002D1D 7FB89082BA9284BC9487BE958AC0978CC2998FC49B D2E8D8D3E9D9D5EADAD6EBDBD7ECDDD9EDDEDAEEDF", -0.03)
        case .aurora: ("011526011E2B002B35003F41014C4901474500363C 011D2B002D36004A48046455036053014846003239 002D36014F4A07725C056D5A014E4A00343A002631 014B4907715C056A58004846002F3800232F011C2A 046556036054003F42002A34001F2C011928011626 01524C00383D002531011B2A011626011324011223 00323900222F011928011424011123011022011022 00202D011727011223011022011021010F21010F21 5CC5A05BC39F59C19E58BF9D57BE9C55BC9B54BA9A C6EFDFC5EFDFC5EEDFC4EEDFC4EEDEC3EDDEC3EDDE", 0.04)
        case .fire: ("81000E84000E87000C8A000B8C000A8E0009900008 82000E86000D89000C8C000A8F0009910007930006 84000D88000C8C000A8F0008920007950005960004 86000D8A000B8E00099200079600049900029B0001 88000C8D000A9100079600049A00019E0000A10000 8A000B8F00089500059A0001A00000A60000AA0000 8D000A920006990002A10000A90000B00000B60000 8F00089700049F0000A90000B40000BD0800C32400 FF9450FF9952FF9D54FFA256FFA658FFAB5AFFAF5C FFE3B8FFE5BCFFE7C0FFEAC4FFECC8FFEECCFFF0D0", 0.04)
        case .stars: ("05102A06112C06122F07143308163809193F0C1E47 07143207153608183B0A1A410C1F49102556162F66 0A1A3F0C1D460E224F13295C19336E2341852B4D98 1228581730671E3B7A2848913156A7375EB3345AAD 213F7F2A4B953358AA3961B73860B52F54A3244286 2B4D973055A43156A62C4E9A22408418326C112657 224081213E7E1C3673152D641025550C1E48091A3F 1328591024540D204C0B1C4409193D081636071331 8BACE889AAE786A8E584A6E482A4E37FA2E17DA0E0 D3E0F8D2DFF8D0DEF7CFDDF7CEDCF7CCDBF6CBDAF6", 0.04)
        }
    }
}

extension Theme {
    /// Words and signs on its ground; on the paper below they are the kit's.
    var ink: Color { dark ? .white : Kit.ink }
    /// Second words there.
    var quiet: Color { dark ? .white.opacity(0.86) : Kit.ink.opacity(0.86) }
}

extension Wardrobe {
    /// The ground of the look somebody wears, for a page whose first words change with it (`ink`). `words`: how far down they
    /// stand on it, as a part of its height.
    func ground(words: Double = 0.47) -> ThemeGround { ThemeGround(theme: background, words: words) }
    var ground: ThemeGround { ground() }
    var ink: Color { background.ink }
    var quiet: Color { background.quiet }
    /// Its own colour on paper: a link, a thin mark, a ground for white words.
    var accent: Color { background.deep }
}

/// A page that opens on a look. Its `head` stands on the light in the ink of the look, however long it grows; what follows is
/// on paper in the kit's. On a dark look the round signs and the clock are white until the page has moved past it.
struct LookPage<Signs: View, Head: View, Content: View>: View {
    var theme: Theme
    /// How far its light reaches at least, in points.
    var tall: CGFloat = 504
    /// So many points before the end of the head it begins to go: a picture stands across it there, and no words.
    var early: CGFloat = 0
    @ViewBuilder var signs: Signs
    @ViewBuilder var head: Head
    @ViewBuilder var content: Content
    /// The light has gone from behind the signs.
    @State private var past = false
    @State private var end: CGFloat = 300
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        let dark = theme.dark && !past
        GeometryReader { g in
            let bar = g.safeAreaInsets.top + 60
            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    head.foregroundStyle(theme.ink).frame(maxWidth: .infinity, alignment: .leading)
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { end = $0 }
                        .padding(.top, bar + Spacing.x8)
                        .background(alignment: .top) { LookLight(theme: theme, tall: tall, early: early).animation(still ? nil : .easeInOut(duration: 0.35), value: theme) }
                        .padding(.top, -bar)
                    content.foregroundStyle(Kit.ink)
                }
                .frame(maxWidth: .infinity, alignment: .leading).buttonStyle(Pressed())
            }
            // As on every page with a picture (`ScenePage`): the signs float, and what scrolls past goes soft under them.
            .safeAreaBar(edge: .top, spacing: 0) { HStack(spacing: Spacing.x8) { signs }.environment(\.overDark, dark).padding(.horizontal, Kit.margin).padding(.vertical, Spacing.x8).frame(minHeight: 60).dynamicTypeSize(...DynamicTypeSize.accessibility2) }
            .scrollEdgeEffectStyle(.soft, for: .top)
            .onScrollGeometryChange(for: Bool.self) { [end, early] in $0.contentOffset.y + $0.contentInsets.top > end - early } action: { past = $1 }
        }
        .background(Kit.paper)
        .toolbarVisibility(.hidden, for: .navigationBar)
        // The clock is white on a dark look; everything else stays as it is by day.
        .environment(\.colorScheme, .light).preferredColorScheme(dark ? .dark : .light)
    }
}

/// Behind the head of such a page, from the top of the glass: dark for as long as the words go on, however large they are.
private struct LookLight: View {
    var theme: Theme, tall: CGFloat, early: CGFloat
    var body: some View {
        GeometryReader { g in
            let end = g.size.height + Spacing.x8 - early, high = max(tall, theme.dark ? end / 0.66 : end)
            ZStack { ThemeGround(theme: theme, words: theme.dark ? end / high : 0.47).id(theme).transition(.opacity) }
                .frame(width: g.size.width, height: high)
                // Pulled down it grows from its foot, so the words stay on paper.
                .visualEffect { v, p in v.scaleEffect(1 + max(0, p.frame(in: .scrollView(axis: .vertical)).minY) / max(1, p.size.height), anchor: .bottom) }
        }
    }
}
