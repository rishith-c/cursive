import Foundation
import StoreKit
import UserNotifications

/// The paywall's promise: a reminder two days before the free trial ends, whatever length the App Store gives it. Scheduled when a trial
/// starts; removed once it is paid for, cancelled or over.
enum TrialReminder {
    static let id = "trial-day5"
    static let daysBefore = 2

    /// When the reminder goes off for a trial that ends at `end`.
    static func date(end: Date, calendar: Calendar = .current) -> Date { calendar.date(byAdding: .day, value: -daysBefore, to: end)! }

    /// Whether a reminder belongs: in a free trial that will renew, and the day has not passed.
    static func wanted(inTrial: Bool, willRenew: Bool, end: Date, now: Date = .now) -> Bool { inTrial && willRenew && date(end: end) > now }

    static func update(inTrial: Bool, willRenew: Bool, end: Date) {
        let center = UNUserNotificationCenter.current()
        guard wanted(inTrial: inTrial, willRenew: willRenew, end: end) else { center.removePendingNotificationRequests(withIdentifiers: [id]); return }
        // Never asks here, since this runs at every launch: the Pro page asks when a trial starts. Without permission
        // nothing is shown; with it, given now or later, the next refresh schedules this.
        Task.detached {
            let content = UNMutableNotificationContent()
            content.title = "Your free trial ends in \(daysBefore) days"
            content.body = "Keep Cursive Pro and it renews then. Cancel any time in Settings > Apple Account > Subscriptions."
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date(end: end))
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// Reads the current subscription and schedules or removes the reminder.
    static func refresh(_ t: Transaction?) async {
        guard let t else { update(inTrial: false, willRenew: false, end: .now); return }
        let inTrial = t.offer?.paymentMode == .freeTrial
        var renews = false
        if let status = await t.subscriptionStatus, case .verified(let info) = status.renewalInfo { renews = info.willAutoRenew }
        update(inTrial: inTrial, willRenew: renews, end: t.expirationDate ?? t.purchaseDate)
    }
}
