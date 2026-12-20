import Foundation

/// What a run reminder says: the runner's next program day, or a plain nudge without one.
enum ReminderMessage: Equatable {
    case nextDay(programId: String, week: Int, day: Int, minutes: Int)
    case generic
}

/// When run reminders fire. Pure, so it's tested without the notification centre.
///
/// iOS can't run code when a reminder is due, so the app schedules the next two weeks of
/// reminders ahead of time and schedules them again whenever something they depend on changes:
/// a run, the settings, or the program. A day already run is skipped then.
enum RunReminders {

    static let defaultMinuteOfDay = 18 * 60
    /// Calendar weekdays (1 = Sunday … 7 = Saturday): Monday, Wednesday, Friday.
    static let defaultWeekdays: Set<Int> = [2, 4, 6]
    /// Two weeks of three runs is well inside iOS's 64 pending notifications per app.
    static let horizonDays = 14

    /// Each reminder after `now` within `horizonDays`, on a picked weekday at `minuteOfDay` local
    /// time, leaving out today if the runner has already started a workout today.
    static func upcoming(weekdays: Set<Int>, minuteOfDay: Int, after now: Date, skipToday: Bool,
                         calendar: Calendar = .current) -> [Date] {
        guard !weekdays.isEmpty else { return [] }
        let startOfToday = calendar.startOfDay(for: now)
        return (0..<horizonDays).compactMap { offset -> Date? in
            guard let day = calendar.date(byAdding: .day, value: offset, to: startOfToday),
                  weekdays.contains(calendar.component(.weekday, from: day)) else { return nil }
            if offset == 0 && skipToday { return nil }
            // In a daylight-saving gap, the next valid time (as Calendar does) rather than none.
            guard let at = calendar.date(bySettingHour: minuteOfDay / 60, minute: minuteOfDay % 60, second: 0,
                                         of: day, matchingPolicy: .nextTime) else { return nil }
            return at > now ? at : nil
        }
    }

    /// Whether the runner has started a workout today, finished or not.
    static func ranToday(sessions: [WorkoutSession], now: Date = .now, calendar: Calendar = .current) -> Bool {
        sessions.contains { calendar.isDate($0.startedAt, inSameDayAs: now) }
    }

    static func message(next: NextWorkout?) -> ReminderMessage {
        guard let next else { return .generic }
        return .nextDay(programId: next.programId, week: next.week, day: next.day, minutes: next.minutes)
    }

    /// The text a reminder shows.
    static func body(_ message: ReminderMessage) -> String {
        switch message {
        case let .nextDay(programId, week, day, minutes):
            return String(format: String(localized: "reminder_text_next_day"),
                          Programs.localizedName(for: programId), week, day, minutes)
        case .generic:
            return String(localized: "reminder_text_generic")
        }
    }

    static func decodeWeekdays(_ stored: [Int]?) -> Set<Int> {
        guard let stored else { return defaultWeekdays }
        return Set(stored.filter { (1...7).contains($0) })
    }

    /// The seven weekdays starting on the calendar's first day, as the picker shows them.
    static func orderedWeekdays(calendar: Calendar = .current) -> [Int] {
        (0..<7).map { (calendar.firstWeekday - 1 + $0) % 7 + 1 }
    }
}
