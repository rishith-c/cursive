import CoreTransferable
import SwiftData
import SwiftUI

extension Award {
    /// "Dec 28", with the year when it is not this one: when it was earned.
    @MainActor var day: String? { earned.map { Say.day($0.date, weekday: false, zone: $0.zone ?? .current) } }
    /// The sky of the minute it was earned, where somebody knows it.
    var sky: SkyLook { earned.map { e in e.at.map { .light(e.date, lat: $0.lat, lon: $0.lon) } ?? .fog } ?? .cloud }
}

/// Every badge on the sky, what is earned first, the latest leading, and what is still to earn in grey.
struct BadgesPage: View {
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Tallied { t in
            let earned = t.awards.latest, large = type.isAccessibilitySize
            YouPage(title: tr("Badges"), more: tr("\(earned.count) of \(t.awards.count)")) {
                // What they bring: each comes with a look for the app.
                LooksRow()
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0, alignment: .top), count: large ? 1 : 3), spacing: Spacing.x24) {
                    ForEach(earned + t.awards.filter { $0.earned == nil }) { a in open(a) { small(a, large) } }
                }
                .padding(.horizontal, large ? 0 : -Spacing.x8).padding(.top, Spacing.x24)
            }
        }
    }
    private func small(_ a: Award, _ large: Bool) -> some View {
        (large ? AnyLayout(HStackLayout(spacing: Spacing.x16)) : AnyLayout(VStackLayout(spacing: Spacing.x8))) {
            BadgeArt(award: a).frame(width: 88, height: 88)
            VStack(alignment: large ? .leading : .center, spacing: 0) {
                Text(a.badge.name).kitType(.fine, 600)
                if let far = a.progress { Text(far).kitType(.fine).foregroundStyle(Kit.muted).monospacedDigit() }
            }
            .multilineTextAlignment(large ? .leading : .center).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: large ? .leading : .center).contentShape(.rect)
    }
    private func open(_ a: Award, @ViewBuilder _ label: () -> some View) -> some View {
        NavigationLink { BadgePage(badge: a.badge) } label: { label() }.accessibilityElement(children: .combine).accessibilityIdentifier(a.earned == nil ? "toEarn" : "badge")
    }
}

/// One badge, large on the sky of its hour, with its day, what it took and the outing that earned it. One still to earn is
/// grey and says what it takes and how far it is.
struct BadgePage: View {
    var badge: Badge
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        Tallied { t in
            let award = t.awards.first { $0.badge == badge } ?? Award(badge: badge)
            if award.earned == nil { page(award, nil) } else { page(award, t.outing(award.earned?.outing)).actionBar {} main: { share(award) } }
        }
    }

    private func page(_ a: Award, _ outing: Outing?) -> some View {
        let side: CGFloat = type.isAccessibilitySize ? 180 : 266
        return ScenePage(tall: 520) { SkyGround() } signs: { BackSign(); Spacer(minLength: 0) } content: {
            VStack(spacing: 0) {
                BadgeArt(award: a).frame(width: side, height: side).padding(.bottom, Spacing.x24)
                Text(badge.name).kitType(type.isAccessibilitySize ? .title : .hero).lineHeight(.hero).accessibilityAddTraits(.isHeader)
                if let day = a.day { Text(day).kitType(.text, 500).foregroundStyle(Kit.soft).padding(.top, Spacing.x8).accessibilityIdentifier("badgeDay") }
                Text(a.earned == nil ? badge.rule.todo : badge.rule.done).font(Kit.font("Manrope", 19, 600, .title3)).tracking(-0.5).padding(.top, Spacing.x16).accessibilityIdentifier("badgeRule")
                if let far = a.progress { reach(a.amount / badge.target, far).padding(.top, Spacing.x24) }
                LookOfBadge(badge: badge).overlay(alignment: .top) { Hairline() }.overlay(alignment: .bottom) { if outing == nil { Hairline() } }.padding(.top, Spacing.x32)
                if let outing {
                    NavigationLink { OutingView(outing: outing) } label: { OutingRow(outing: outing, dated: false) }.overlay(alignment: .top) { Hairline() }.overlay(alignment: .bottom) { Hairline() }.padding(.top, Theme.of(badge) == nil ? Spacing.x32 : 0)
                }
            }
            .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
            .foregroundStyle(Kit.ink).buttonStyle(Pressed()).frame(maxWidth: .infinity).padding(.horizontal, Kit.margin).padding(.bottom, Spacing.x24)
        }
    }
    /// How far it is: a line that fills, and the numbers.
    private func reach(_ part: Double, _ words: String) -> some View {
        VStack(spacing: Spacing.x12) {
            FarLine(part: part).frame(width: 176)
            Text(words).kitType(.text).foregroundStyle(Kit.muted).monospacedDigit().accessibilityIdentifier("badgeFar")
        }
    }
    private func share(_ a: Award) -> some View {
        let picture = BadgePicture(award: a)
        return ShareLink(item: picture, preview: SharePreview(badge.name, image: picture)) {
            HStack(spacing: Spacing.x8) { Image(systemName: "square.and.arrow.up").accessibilityHidden(true); Text(tr("Share")) }.modifier(PillLook())
        }
        .buttonStyle(Pressed()).accessibilityLabel(tr("Share badge"))
    }
}

/// What the outing just finished has earned, said once: the badge rises into its place with one stitch, and stays. A tap
/// opens it, or all badges when there is more than one. Nothing at all when there is none.
struct NewBadges: View {
    /// The outing just finished. Ask only then: what was earned before is never announced.
    var outing: UUID
    @State private var new: [Award] = []
    @State private var here = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        Tallied { t in
            VStack(spacing: 0) {
                if let first = new.first {
                    NavigationLink { if new.count > 1 { BadgesPage() } else { BadgePage(badge: first.badge) } } label: { row(first) }
                        .buttonStyle(Pressed()).accessibilityElement(children: .combine).accessibilityIdentifier("newBadge")
                        .overlay(alignment: .top) { Hairline() }.overlay(alignment: .bottom) { Hairline() }
                }
            }
            .task(id: t.all.count) {
                guard new.isEmpty else { return }
                new = Badge.fresh(t.awards, from: outing)
                guard !new.isEmpty else { return }
                // Its sky first, and the page has come to rest.
                _ = try? await Task.sleep(for: .seconds(0.45))
                withAnimation(still ? .easeOut(duration: 0.12) : .timingCurve(0.22, 0.65, 0.3, 1, duration: 0.22)) { here = true }
                Badge.seen(new)
                _ = try? await Task.sleep(for: .seconds(still ? 0.12 : 0.22))
                Haptics.play(.stitch)
            }
        }
    }
    /// The badge, its name and that it is new.
    private func row(_ first: Award) -> some View {
        HStack(spacing: Spacing.x16) {
            BadgeArt(award: first).frame(width: 88, height: 88)
                .scaleEffect(here || still ? 1 : 0.96).offset(y: here || still ? 0 : Spacing.x4)
            VStack(alignment: .leading, spacing: Spacing.x4) {
                Text(first.badge.name).kitType(.heading, 750)
                Text(new.count > 1 ? tr("\(new.count) new badges") : tr("New badge")).kitType(.secondary).foregroundStyle(Kit.muted)
            }
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Image(systemName: "chevron.forward").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.icon).accessibilityHidden(true)
        }
        .foregroundStyle(Kit.ink).opacity(here ? 1 : 0).padding(.vertical, Spacing.x24).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
    }
}

/// A badge as a picture to send, 1080 by 1920, made when it is asked for: the shape, its name and its day. A way or a climb
/// is drawn as nobody's: where someone went stays on the phone.
struct BadgePicture: Transferable {
    var award: Award
    static var transferRepresentation: some TransferRepresentation {
        DataRepresentation(exportedContentType: .png) { try await $0.png() }.suggestedFileName { "\($0.award.badge.name).png" }
    }
    @MainActor func png() throws -> Data {
        let r = ImageRenderer(content: Card(picture: self)); r.scale = 3
        guard let data = r.uiImage?.pngData() else { throw CocoaError(.fileWriteUnknown) }
        return data
    }

    /// A third of its size; its type is part of the picture and does not follow the phone's text size.
    struct Card: View {
        var picture: BadgePicture
        var body: some View {
            let a = picture.award
            ZStack(alignment: .top) {
                Kit.paper
                SkyGround().frame(height: 420)
                BadgeArt(a.badge).frame(width: 232, height: 232).position(x: 180, y: 250)
                line(a.badge.name, "Manrope", 88, 700, y: 1200)
                if let day = a.earned.map({ $0.date.formatted(Date.FormatStyle(date: .abbreviated, time: .omitted).at($0.zone ?? .current)) }) { line(day, "Inter", 40, 400, y: 1300) }
                line("Cursive", "Manrope", 44, 700, y: 1660)
            }
            .foregroundStyle(Kit.ink).frame(width: 360, height: 640)
        }
        private func line(_ words: String, _ family: String, _ size: CGFloat, _ weight: CGFloat, y: CGFloat) -> some View {
            Text(words).font(Font(Kit.uiFont(family, size / 3, weight))).tracking(size / 3 * (family == "Inter" ? TextStyle.secondary : .title).tracking).lineLimit(1).position(x: 180, y: y / 3)
        }
    }
}
