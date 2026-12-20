import XCTest
import UserNotifications
@testable import CtoK

// Ported from the Android app's RunRemindersTest, adapted to iOS scheduling two weeks ahead.
final class RunRemindersTests: XCTestCase {

    private func calendar(_ zone: String) -> Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: zone)!
        return c
    }

    private let london = "Europe/London"

    private func at(_ y: Int, _ m: Int, _ d: Int, _ h: Int, _ min: Int = 0, zone: String = "Europe/London") -> Date {
        calendar(zone).date(from: DateComponents(year: y, month: m, day: d, hour: h, minute: min))!
    }

    private let monday = 2, wednesday = 4, friday = 6, sunday = 1
    private let sixPm = 18 * 60

    // 2026-12-14 is a Monday.

    func testNoDaysMeansNoReminders() {
        XCTAssertEqual(RunReminders.upcoming(weekdays: [], minuteOfDay: sixPm, after: at(2026, 12, 14, 9),
                                             skipToday: false, calendar: calendar(london)), [])
    }

    func testTodayCountsWhileItsTimeIsAhead() {
        let dates = RunReminders.upcoming(weekdays: [monday], minuteOfDay: sixPm, after: at(2026, 12, 14, 9),
                                          skipToday: false, calendar: calendar(london))
        XCTAssertEqual(dates, [at(2026, 12, 14, 18), at(2026, 12, 21, 18)])
    }

    func testOnceTheTimeHasPassedTodayIsLeftOut() {
        let dates = RunReminders.upcoming(weekdays: [monday, wednesday], minuteOfDay: sixPm, after: at(2026, 12, 14, 18),
                                          skipToday: false, calendar: calendar(london))
        XCTAssertEqual(dates.first, at(2026, 12, 16, 18))
    }

    func testARunTodayLeavesTodaysReminderOut() {
        let dates = RunReminders.upcoming(weekdays: [monday, wednesday], minuteOfDay: sixPm, after: at(2026, 12, 14, 9),
                                          skipToday: true, calendar: calendar(london))
        XCTAssertEqual(dates.first, at(2026, 12, 16, 18))
    }

    func testTwoWeeksOfThreeDaysIsSixReminders() {
        let dates = RunReminders.upcoming(weekdays: RunReminders.defaultWeekdays, minuteOfDay: sixPm,
                                          after: at(2026, 12, 14, 9), skipToday: false, calendar: calendar(london))
        XCTAssertEqual(dates.count, 6)
        XCTAssertEqual(dates, dates.sorted())
    }

    func testTheReminderKeepsItsLocalTimeAcrossAClockChange() {
        // UK clocks go back on 25 October 2026.
        let dates = RunReminders.upcoming(weekdays: [wednesday], minuteOfDay: sixPm, after: at(2026, 10, 23, 19),
                                          skipToday: false, calendar: calendar(london))
        XCTAssertEqual(dates.first, at(2026, 10, 28, 18))
        XCTAssertEqual(calendar(london).component(.hour, from: dates[0]), 18)
    }

    func testATimeInTheSpringForwardGapMovesToJustAfterIt() {
        // UK clocks go forward at 01:00 on Sunday 29 March 2026; 01:30 doesn't exist that day.
        let dates = RunReminders.upcoming(weekdays: [sunday], minuteOfDay: 90, after: at(2026, 3, 28, 12),
                                          skipToday: false, calendar: calendar(london))
        let c = calendar(london)
        XCTAssertEqual(c.component(.day, from: dates[0]), 29)
        XCTAssertEqual(c.component(.hour, from: dates[0]), 2)
    }

    private func session(startedAt: Date, completed: Bool = true) -> WorkoutSession {
        let s = WorkoutSession(programId: Programs.idC25K, week: 1, day: 1)
        s.startedAt = startedAt
        s.completed = completed
        s.completedAt = startedAt.addingTimeInterval(1800)
        return s
    }

    func testAWorkoutStartedTodayCountsEvenIfStoppedEarly() {
        let c = calendar(london)
        XCTAssertTrue(RunReminders.ranToday(sessions: [session(startedAt: at(2026, 12, 14, 7), completed: false)],
                                            now: at(2026, 12, 14, 18), calendar: c))
        XCTAssertFalse(RunReminders.ranToday(sessions: [session(startedAt: at(2026, 12, 13, 18))],
                                             now: at(2026, 12, 14, 18), calendar: c))
    }

    func testTodayIsTheLocalDay() {
        // 00:30 on the 14th in Tokyo is still the 13th in UTC.
        let tokyo = calendar("Asia/Tokyo")
        let s = session(startedAt: at(2026, 12, 14, 0, 30, zone: "Asia/Tokyo"))
        XCTAssertTrue(RunReminders.ranToday(sessions: [s], now: at(2026, 12, 14, 18, zone: "Asia/Tokyo"), calendar: tokyo))
    }

    func testTheMessageNamesTheNextDayAndItsLengthInMinutes() {
        let next = NextWorkoutResolver.next(plan: Programs.c25K, completedDays: [])
        XCTAssertEqual(RunReminders.message(next: next), .nextDay(programId: Programs.idC25K, week: 1, day: 1, minutes: 30))
        XCTAssertEqual(RunReminders.message(next: nil), .generic)
    }

    func testTheBodyFormatsInEveryLanguagesPlaceholders() {
        let body = RunReminders.body(.nextDay(programId: Programs.idC25K, week: 4, day: 2, minutes: 28))
        XCTAssertTrue(body.contains("4") && body.contains("2") && body.contains("28"), body)
        XCTAssertFalse(body.contains("%"), body)
        XCTAssertFalse(RunReminders.body(.generic).isEmpty)
    }

    func testStoredWeekdaysFallBackToMondayWednesdayFridayAndDropNonsense() {
        XCTAssertEqual(RunReminders.decodeWeekdays(nil), [2, 4, 6])
        XCTAssertEqual(RunReminders.decodeWeekdays([]), [])
        XCTAssertEqual(RunReminders.decodeWeekdays([1, 9, 0, 7]), [1, 7])
    }

    func testThePickerStartsOnTheCalendarsFirstDay() {
        var us = Calendar(identifier: .gregorian); us.firstWeekday = 1
        var de = Calendar(identifier: .gregorian); de.firstWeekday = 2
        XCTAssertEqual(RunReminders.orderedWeekdays(calendar: us), [1, 2, 3, 4, 5, 6, 7])
        XCTAssertEqual(RunReminders.orderedWeekdays(calendar: de), [2, 3, 4, 5, 6, 7, 1])
    }
}

private final class FakeCenter: ReminderNotificationCenter {
    var requests: [UNNotificationRequest] = []
    var refuse = false
    func pendingRequestIdentifiers() async -> [String] { requests.map(\.identifier) }
    func add(_ request: UNNotificationRequest) async throws {
        if refuse { throw NSError(domain: "test", code: 1) }
        requests.append(request)
    }
    func removePendingNotificationRequests(withIdentifiers identifiers: [String]) {
        requests.removeAll { identifiers.contains($0.identifier) }
    }
}

@MainActor
final class RunReminderSchedulerTests: XCTestCase {
    private let keys = ["reminders_enabled", "reminder_weekdays", "reminder_minute_of_day", "last_program_id", "repeated_week", "skip_warmup", "skip_cooldown"]
    private var saved: [String: Any] = [:]

    override func setUp() {
        super.setUp()
        for key in keys { saved[key] = UserDefaults.standard.object(forKey: key); UserDefaults.standard.removeObject(forKey: key) }
    }

    override func tearDown() {
        for key in keys {
            if let v = saved[key] { UserDefaults.standard.set(v, forKey: key) } else { UserDefaults.standard.removeObject(forKey: key) }
        }
        super.tearDown()
    }

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "Europe/London")!
        return c
    }
    private var monday9am: Date { calendar.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 9))! }

    func testRemindersOffScheduleNothingAndClearOldOnes() async {
        let center = FakeCenter()
        center.requests = [UNNotificationRequest(identifier: "run-reminder-1", content: .init(), trigger: nil),
                           UNNotificationRequest(identifier: "c2k-cue-x", content: .init(), trigger: nil)]
        let dates = await RunReminderScheduler(center: center).reschedule(prefs: UserPreferences(), sessions: [], now: monday9am, calendar: calendar)
        XCTAssertEqual(dates, [])
        // Other notifications, such as the watch cues, are left alone.
        XCTAssertEqual(center.requests.map(\.identifier), ["c2k-cue-x"])
    }

    func testTurnedOnTheNextTwoWeeksAreScheduledNamingTheNextWorkout() async throws {
        let prefs = UserPreferences()
        prefs.remindersEnabled = true
        prefs.lastProgramId = Programs.idC25K
        let center = FakeCenter()

        let dates = await RunReminderScheduler(center: center).reschedule(prefs: prefs, sessions: [], now: monday9am, calendar: calendar)

        XCTAssertEqual(dates.count, 6)
        XCTAssertEqual(center.requests.count, 6)
        let first = try XCTUnwrap(center.requests.first)
        XCTAssertEqual(first.content.body, RunReminders.body(.nextDay(programId: Programs.idC25K, week: 1, day: 1, minutes: 30)))
        XCTAssertEqual(first.content.categoryIdentifier, RunReminderScheduler.categoryIdentifier)
        let trigger = try XCTUnwrap(first.trigger as? UNCalendarNotificationTrigger)
        XCTAssertEqual(trigger.dateComponents.hour, 18)
        XCTAssertFalse(trigger.repeats)
    }

    func testReschedulingReplacesRatherThanAdds() async {
        let prefs = UserPreferences()
        prefs.remindersEnabled = true
        let center = FakeCenter()
        let scheduler = RunReminderScheduler(center: center)
        await scheduler.reschedule(prefs: prefs, sessions: [], now: monday9am, calendar: calendar)
        await scheduler.reschedule(prefs: prefs, sessions: [], now: monday9am, calendar: calendar)
        XCTAssertEqual(center.requests.count, 6)
        XCTAssertEqual(Set(center.requests.map(\.identifier)).count, 6)
    }

    func testARunTodayDropsTodaysReminder() async {
        let prefs = UserPreferences()
        prefs.remindersEnabled = true
        prefs.reminderWeekdays = [2]
        let ran = WorkoutSession(programId: Programs.idC25K, week: 1, day: 1)
        ran.startedAt = monday9am.addingTimeInterval(-3600)
        let center = FakeCenter()

        let dates = await RunReminderScheduler(center: center).reschedule(prefs: prefs, sessions: [ran], now: monday9am, calendar: calendar)

        XCTAssertEqual(dates.count, 1, "only next Monday's")
        XCTAssertFalse(calendar.isDate(dates[0], inSameDayAs: monday9am))
    }

    func testARefusingCentreStopsQuietly() async {
        let prefs = UserPreferences()
        prefs.remindersEnabled = true
        let center = FakeCenter()
        center.refuse = true
        let dates = await RunReminderScheduler(center: center).reschedule(prefs: prefs, sessions: [], now: monday9am, calendar: calendar)
        XCTAssertEqual(dates, [])
    }

    func testReminderSettingsPersistWithDefaults() {
        let prefs = UserPreferences()
        XCTAssertFalse(prefs.remindersEnabled)
        XCTAssertEqual(prefs.reminderWeekdays, [2, 4, 6])
        XCTAssertEqual(prefs.reminderMinuteOfDay, 18 * 60)
        prefs.remindersEnabled = true
        prefs.reminderWeekdays = []
        prefs.reminderMinuteOfDay = 7 * 60 + 30
        let reloaded = UserPreferences()
        XCTAssertTrue(reloaded.remindersEnabled)
        XCTAssertEqual(reloaded.reminderWeekdays, [])
        XCTAssertEqual(reloaded.reminderMinuteOfDay, 450)
    }
}
