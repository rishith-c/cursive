import EventKit
import EventKitUI
import SwiftUI

/// Add to Calendar: Apple's own event editor, filled in with the plan. iOS asks nothing until the person taps Add,
/// and nothing is saved unless they do.
struct CalendarSheet: UIViewControllerRepresentable {
    var plan: Plan
    @Environment(\.dismiss) private var dismiss

    func makeUIViewController(context: Context) -> EKEventEditViewController {
        let store = EKEventStore()
        let event = EKEvent(eventStore: store)
        event.title = "\(plan.momentName) at \(plan.placeName)"
        event.startDate = plan.steps.first?.time ?? plan.moment
        event.endDate = plan.moment.addingTimeInterval(90 * 60)
        event.location = plan.placeName
        event.notes = plan.message
        let c = EKEventEditViewController()
        c.eventStore = store; c.event = event; c.editViewDelegate = context.coordinator
        return c
    }
    func updateUIViewController(_ controller: EKEventEditViewController, context: Context) {}
    func makeCoordinator() -> Coordinator { Coordinator(dismiss: { dismiss() }) }
    final class Coordinator: NSObject, EKEventEditViewDelegate {
        let dismiss: () -> Void
        init(dismiss: @escaping () -> Void) { self.dismiss = dismiss }
        func eventEditViewController(_ controller: EKEventEditViewController, didCompleteWith action: EKEventEditViewAction) { dismiss() }
    }
}
