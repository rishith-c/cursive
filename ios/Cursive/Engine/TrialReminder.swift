import Foundation
import StoreKit
import UserNotifications

/// The paywall's promise: on day 5 of the free week, a reminder that the trial ends in two days. Scheduled when a trial
/// starts; removed once it is paid for, cancelled or over.
enum TrialReminder {
    static let id = "trial-day5"
    static let afterDays = 5

    /// When the reminder goes off for a trial that started at `start`.
    static func date(start: Date, calendar: Calendar = .current) -> Date { calendar.date(byAdding: .day, value: afterDays, to: start)! }

    /// Whether a reminder belongs: in a free trial that will renew, and the day has not passed.
    static func wanted(inTrial: Bool, willRenew: Bool, start: Date, now: Date = .now) -> Bool { inTrial && willRenew && date(start: start) > now }

    static func update(inTrial: Bool, willRenew: Bool, start: Date) {
        let center = UNUserNotificationCenter.current()
        guard wanted(inTrial: inTrial, willRenew: willRenew, start: start) else { center.removePendingNotificationRequests(withIdentifiers: [id]); return }
        // Not awaited by the purchase: the permission question must never hold up the App Store sheet.
        Task.detached {
            guard (try? await center.requestAuthorization(options: [.alert, .sound])) == true else { return }
            let content = UNMutableNotificationContent()
            content.title = "Your free week ends in 2 days"
            content.body = "Keep Cursive Pro and it renews then. Cancel any time in Settings > Apple Account > Subscriptions."
            let parts = Calendar.current.dateComponents([.year, .month, .day, .hour, .minute], from: date(start: start))
            try? await center.add(UNNotificationRequest(identifier: id, content: content, trigger: UNCalendarNotificationTrigger(dateMatching: parts, repeats: false)))
        }
    }

    /// Reads the current subscription and schedules or removes the reminder.
    static func refresh(_ t: Transaction?) async {
        guard let t else { update(inTrial: false, willRenew: false, start: .now); return }
        let inTrial = t.offer?.paymentMode == .freeTrial
        var renews = false
        if let status = await t.subscriptionStatus, case .verified(let info) = status.renewalInfo { renews = info.willAutoRenew }
        update(inTrial: inTrial, willRenew: renews, start: t.purchaseDate)
    }
}
