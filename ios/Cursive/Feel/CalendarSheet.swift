import EventKit
import EventKitUI
import SwiftUI

/// Add to Calendar: Apple's own event editor, filled in with the plan. iOS asks nothing until the person taps Add,
/// and nothing is saved unless they do.
struct CalendarSheet: UIViewControllerRepresentable {
    var plan: Plan
    /// The person tapped Add; not when they went back.
    var saved: () -> Void = {}
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = tr("\(Plan.shown(plan.momentName)) at \(plan.placeName)")
        event.startDate = plan.steps.first?.time ?? plan.moment
        event.endDate = plan.moment.addingTimeInterval(90 * 60)
        event.location = plan.placeName
        if plan.clock != .current { event.timeZone = plan.clock }
        event.notes = plan.message
        let c = EKEventEditViewController()
        c.eventStore = store; c.event = event; c.editViewDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(saved: saved, dismiss: { dismiss() }) }
    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let saved: () -> Void, dismiss: () -> Void
        init(saved: @escaping () -> Void, dismiss: @escaping () -> Void) { self.saved = saved; self.dismiss = dismiss }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) {
            if action == .saved { saved() }
            dismiss()
        }
    }
}
