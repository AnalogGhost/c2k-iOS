import Foundation
import UserNotifications

/// The parts of the notification centre reminders use, so tests can stand in for it.
protocol ReminderNotificationCenter: AnyObject {
    func pendingRequestIdentifiers() async -> [String]
    func add(_ request: UNNotificationRequest) async throws
    func removePendingNotificationRequests(withIdentifiers identifiers: [String])
}

extension UNUserNotificationCenter: ReminderNotificationCenter {
    func pendingRequestIdentifiers() async -> [String] {
        await pendingNotificationRequests().map(\.identifier)
    }
}

/// Keeps the next two weeks of run reminders scheduled to match the settings, the program and
/// the runner's history; see `RunReminders`.
@MainActor
final class RunReminderScheduler {
    static let shared = RunReminderScheduler(center: UNUserNotificationCenter.current())

    static let identifierPrefix = "run-reminder-"
    static let categoryIdentifier = "RUN_REMINDER"

    private let center: ReminderNotificationCenter

    init(center: ReminderNotificationCenter) {
        self.center = center
    }

    /// Replaces every scheduled reminder. Returns the times now scheduled.
    @discardableResult
    func reschedule(prefs: UserPreferences, sessions: [WorkoutSession], now: Date = .now,
                    calendar: Calendar = .current) async -> [Date] {
        let existing = await center.pendingRequestIdentifiers().filter { $0.hasPrefix(Self.identifierPrefix) }
        center.removePendingNotificationRequests(withIdentifiers: existing)
        guard prefs.remindersEnabled else { return [] }

        let dates = RunReminders.upcoming(
            weekdays: prefs.reminderWeekdays, minuteOfDay: prefs.reminderMinuteOfDay, after: now,
            skipToday: RunReminders.ranToday(sessions: sessions, now: now, calendar: calendar), calendar: calendar)
        let message = RunReminders.message(next: prefs.nextWorkout(sessions: sessions))
        var scheduled: [Date] = []
        for date in dates {
            let content = Self.content(message)
            let components = calendar.dateComponents([.year, .month, .day, .hour, .minute], from: date)
            let request = UNNotificationRequest(
                identifier: Self.identifierPrefix + String(Int(date.timeIntervalSince1970)),
                content: content,
                trigger: UNCalendarNotificationTrigger(dateMatching: components, repeats: false))
            do {
                try await center.add(request)
                scheduled.append(date)
            } catch {
                // Notifications off or the system refused: nothing more to try until next time.
                break
            }
        }
        return scheduled
    }

    static func content(_ message: ReminderMessage) -> UNMutableNotificationContent {
        let content = UNMutableNotificationContent()
        content.title = String(localized: "reminder_title")
        content.body = RunReminders.body(message)
        content.sound = .default
        content.threadIdentifier = "run-reminders"
        content.categoryIdentifier = categoryIdentifier
        return content
    }

    /// Asks for permission to post reminders; false if the runner declines or turned them off.
    static func requestAuthorization() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound])) ?? false
    }

    static func notificationsAllowed() async -> Bool {
        let status = await UNUserNotificationCenter.current().notificationSettings().authorizationStatus
        return status == .authorized || status == .provisional || status == .ephemeral
    }
}
