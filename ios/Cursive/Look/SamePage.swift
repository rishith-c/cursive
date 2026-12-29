import SwiftUI

/// A page over another one that says itself when it is still the same page.
///
/// Each time the page below is drawn, SwiftUI compares the page on top with the one it has, part by part. A closure, or a
/// `@Query` with a filter, never equals the same one made anew. Two such pages on top of each other could go round for
/// ever: the one below was drawn, the one on top was taken for a new page, the stack was updated, and that drew the one
/// below again. The app stood still, about once in twenty openings of a day's light (2026-12-29). So a page with either
/// is a `SamePage` and compares what it is about, never the closure: `PageTests` looks after that.
protocol SamePage: View, Equatable {}
