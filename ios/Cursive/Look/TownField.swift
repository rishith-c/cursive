import MapKit
import SwiftUI

/// The towns that go with what is typed, as Apple's maps know them: all over the world, the well-known and the near first.
@MainActor @Observable final class Towns: NSObject, MKLocalSearchCompleterDelegate {
    struct Town: Hashable, Identifiable {
        /// "San Jose, CA", "Paris".
        var name: String
        /// "United States", "B.C.S., Mexico". Empty where the name says it all.
        var land: String
        var id: String { whole }
        /// As it is looked up.
        var whole: String { land.isEmpty ? name : "\(name), \(land)" }
        /// As friends read it, the town and one word more: "San Jose, CA", "Paris, France".
        var short: String {
            if land.isEmpty || name.contains(",") { return name }
            let parts = land.components(separatedBy: ", ")
            // "San Juan, PR": the state says more than the country there.
            return "\(name), \(parts.count > 1 && parts.last == Locale.current.localizedString(forRegionCode: "US") ? parts[0] : parts.last ?? land)"
        }
    }
    private(set) var found: [Town] = []
    /// The words `found` goes with: the list for the letters before stays to be read until the new one is here.
    private(set) var heard = ""
    /// No answer came: there is no connection.
    private(set) var failed = false
    /// An answer came, and no town goes with the words.
    private(set) var none = false
    @ObservationIgnored private let maps = MKLocalSearchCompleter()
    @ObservationIgnored private var asked = ""

    /// `streets`: a whole address too, where the way from the very door counts.
    init(streets: Bool = false) {
        super.init()
        maps.resultTypes = .address
        // Towns alone leave out London, Tokyo and Singapore: Apple keeps those as a region or a country.
        maps.addressFilter = streets ? .includingAll : MKAddressFilter(including: [.locality, .subAdministrativeArea, .administrativeArea, .country])
        maps.delegate = self
    }
    func ask(_ words: String) {
        let w = Self.bare(words)
        guard w != asked else { return }
        asked = w; failed = false; none = false
        if w.isEmpty { maps.cancel(); found = []; heard = "" } else { maps.ask(w) }
    }
    /// The best town for exactly these words; nil while their answer is not here.
    func first(for words: String) -> Town? { heard == Self.bare(words) ? found.first : nil }
    private static func bare(_ words: String) -> String { words.trimmingCharacters(in: .whitespacesAndNewlines) }
    private func hear() {
        guard !asked.isEmpty else { return }
        var all: [Town] = []
        for r in maps.results { let t = Town(name: r.title, land: r.subtitle); if !all.contains(t) { all.append(t) } }
        found = all; heard = asked; failed = false; none = all.isEmpty
    }
    nonisolated func completerDidUpdateResults(_ completer: MKLocalSearchCompleter) { MainActor.assumeIsolated { hear() } }
    nonisolated func completer(_ completer: MKLocalSearchCompleter, didFailWithError error: any Error) {
        let none = (error as? MKError)?.code == .placemarkNotFound
        MainActor.assumeIsolated { found = []; failed = !none; self.none = none }
    }
}

/// Where a town is picked, not written: the ones that go with the first letters drop down under the field.
struct TownField: View {
    var prompt: String
    var icon = "mappin.and.ellipse"
    /// A street and its number may be typed too.
    var streets = false
    /// The one taken, as it is read.
    var town = ""
    var typing: FocusState<Bool>.Binding
    /// One was taken from the list, or with nil the one that was there was cleared.
    var take: (Towns.Town?) -> Void
    @State private var text = ""
    @State private var towns = Towns()
    /// Go was pressed for these words before their list was there: the first one that comes is taken. Words and not a
    /// yes or no, since the last letter and Go can come in the same moment, and the letter is then told after Go.
    @State private var sent = ""
    @ScaledMetric(relativeTo: .body) private var row = 52.0
    @Environment(\.dynamicTypeSize) private var type
    @Environment(\.accessibilityReduceMotion) private var still

    private var eager: Bool { !sent.isEmpty && sent == text }
    /// After Go the field is left, and that nothing was found, or that there is no connection, still has to be read.
    private var open: Bool {
        let lost = eager && towns.none
        return (typing.wrappedValue || lost || eager && towns.failed) && !text.isEmpty && text != town && (!towns.found.isEmpty || towns.failed || lost)
    }

    var body: some View {
        VStack(spacing: Spacing.x8) {
            SignField(icon: icon) {
                HStack(spacing: 0) {
                    TextField("", text: $text, prompt: Text(prompt).foregroundStyle(Kit.muted))
                        .textContentType(streets ? .fullStreetAddress : .addressCity).autocorrectionDisabled().submitLabel(.go).focused(typing)
                        .onSubmit {
                            guard !text.allSatisfy(\.isWhitespace), text != town else { return }
                            // The list may still be the one for the letters before: never a town they did not write.
                            if let first = towns.first(for: text) { return pick(first) }
                            sent = text
                            // No answer came before: asked anew, there may be a connection by now.
                            if towns.failed { towns = Towns(streets: streets) }
                            towns.ask(text)
                        }
                        .accessibilityLabel(prompt).accessibilityIdentifier("townField")
                    if !text.isEmpty {
                        Button { text = ""; if !typing.wrappedValue { take(nil) } } label: { Image(systemName: "xmark").font(.system(size: 14, weight: .semibold)).foregroundStyle(Kit.muted).frame(width: 44, height: 44).contentShape([.interaction, .accessibility], .rect) }
                            .buttonStyle(Pressed()).accessibilityLabel(tr("Clear"))
                    }
                }
            }
            .onTapGesture { typing.wrappedValue = true }
            if open { list.transition(.opacity.combined(with: .offset(y: -Spacing.x8))) }
        }
        .animation(still ? nil : .easeOut(duration: 0.2), value: open)
        .onAppear { text = town; if streets { towns = Towns(streets: true) } }
        .onChange(of: town) { text = town }
        .onChange(of: text) {
            if text != sent { sent = "" }
            if typing.wrappedValue { towns.ask(text == town ? "" : text) }
        }
        .onChange(of: [towns.heard, towns.found.first?.whole]) { if eager, let first = towns.first(for: text) { pick(first) } }
        // Left without picking: what was there stays. Left empty, it is gone.
        .onChange(of: typing.wrappedValue) { _, on in if !on, !eager { if text.isEmpty { if !town.isEmpty { take(nil) } } else { text = town } } }
    }

    @ViewBuilder private var list: some View {
        Group {
            if towns.found.isEmpty { Text(towns.failed ? tr("No connection. Try again when you’re online.") : tr("\(text) was not found. Try another town.")).kitType(.text).frame(maxWidth: .infinity, minHeight: row, alignment: .leading).padding(.horizontal, Spacing.x24) }
            else {
                ScrollView {
                    LazyVStack(spacing: 0) {
                        ForEach(towns.found) { t in
                            Button { pick(t) } label: { line(t) }.buttonStyle(Pressed()).accessibilityElement(children: .ignore).accessibilityLabel(t.whole).accessibilityAddTraits(.isButton).accessibilityIdentifier("town")
                            if t != towns.found.last { Rectangle().fill(Kit.line).frame(height: 0.5).padding(.leading, Spacing.x24) }
                        }
                    }
                }
                // Five and a half: the half one says that there are more.
                .frame(height: row * min(Double(towns.found.count), 5.5)).scrollBounceBehavior(.basedOnSize)
            }
        }
        .foregroundStyle(Kit.ink).background(Kit.paper).clipShape(.rect(cornerRadius: Kit.radius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Kit.radius, style: .continuous).strokeBorder(Kit.line) }
        .shadow(color: .black.opacity(0.08), radius: 16, y: 8)
    }
    private func line(_ t: Towns.Town) -> some View {
        (type.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 0)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: Spacing.x12))) {
            Text(t.name).kitType(.text, 600).layoutPriority(1)
            if !type.isAccessibilitySize { Spacer(minLength: 0) }
            Text(t.land).kitType(.secondary).foregroundStyle(Kit.muted)
        }
        .lineLimit(1).minimumScaleFactor(0.8).padding(.horizontal, Spacing.x24).frame(maxWidth: .infinity, minHeight: row, alignment: .leading).contentShape(.rect)
    }
    private func pick(_ t: Towns.Town) {
        sent = ""; Haptics.play(.tick)
        text = t.short; typing.wrappedValue = false
        take(t)
    }
}
