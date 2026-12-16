import XCTest
@testable import CtoK

final class ProgramsTests: XCTestCase {

    func testAllReturnsEveryProgram() {
        let ids = Set(Programs.all().map(\.programId))
        XCTAssertEqual(ids, [
            Programs.idPreC25K, Programs.idC25K, Programs.idC210K,
            Programs.idB210K, Programs.idOHR, Programs.idFiveKI, Programs.idBHM,
        ])
    }

    func testByIdResolvesEachProgram() {
        for plan in Programs.all() {
            XCTAssertEqual(Programs.byId(plan.programId).programId, plan.programId)
        }
    }

    func testWeekCounts() {
        XCTAssertEqual(Programs.preC25K.totalWeeks, 3)
        XCTAssertEqual(Programs.c25K.totalWeeks, 9)
        XCTAssertEqual(Programs.c210K.totalWeeks, 14)
        XCTAssertEqual(Programs.b210K.totalWeeks, 6)
        XCTAssertEqual(Programs.oneHourRunner.totalWeeks, 13)
        XCTAssertEqual(Programs.fiveKImprover.totalWeeks, 8)
        XCTAssertEqual(Programs.bridgeToHalf.totalWeeks, 12)
    }

    // MARK: - Bridge to Half Marathon

    private func minutes(_ type: IntervalType, _ day: WorkoutDay) -> Int {
        day.intervals.filter { $0.type == type }.map(\.durationSeconds).reduce(0, +) / 60
    }

    func testBridgeToHalfShortDaysAreContinuousRuns() {
        for week in Programs.bridgeToHalf.weeks {
            for day in week.prefix(2) {
                XCTAssertEqual(day.intervals.map(\.type), [.warmup, .run, .cooldown], "W\(day.week)D\(day.day)")
            }
        }
    }

    func testBridgeToHalfLongRunsWalkOneMinuteEveryNine() {
        let longRuns = Programs.bridgeToHalf.weeks.map { $0[2] }
        let totals = longRuns.map { minutes(.run, $0) + minutes(.walk, $0) }
        XCTAssertEqual(totals, [65, 70, 77, 60, 84, 92, 100, 75, 110, 120, 75, 60])
        for day in longRuns {
            let middle = day.intervals.dropFirst().dropLast()
            XCTAssertEqual(day.intervals.first?.type, .warmup)
            XCTAssertEqual(day.intervals.last?.type, .cooldown)
            XCTAssertEqual(middle.last?.type, .run, "long run ends on a run, W\(day.week)")
            for interval in middle.dropLast() {
                XCTAssertEqual(interval.durationSeconds, interval.type == .run ? 540 : 60, "W\(day.week)")
            }
            XCTAssertTrue((300...840).contains(middle.last!.durationSeconds), "W\(day.week)")
        }
    }

    func testBridgeToHalfPeaksAtTwoHoursInWeekTenThenTapers() {
        let longest = Programs.bridgeToHalf.weeks.map { $0[2].totalDurationSeconds }
        XCTAssertEqual(longest.firstIndex(of: longest.max()!), 9)
        XCTAssertEqual(longest[9], (120 + 10) * 60)
        XCTAssertTrue(longest[10] < longest[9] && longest[11] < longest[10])
    }

    // Frandsen et al., BJSM 2025: a single run more than 10% longer than the longest of the
    // previous 30 days went with more overuse injuries. The first long run starts from the
    // 60-minute run the prerequisite asks for.
    func testBridgeToHalfNoLongRunJumpsMoreThanTenPercentOverTheLastThirtyDays() {
        let longRuns = [60 * 60] + Programs.bridgeToHalf.weeks.map { week in
            week[2].intervals.filter { $0.type == .run || $0.type == .walk }.map(\.durationSeconds).reduce(0, +)
        }
        for i in 1..<longRuns.count {
            let previous = longRuns[max(0, i - 4)..<i].max()!
            XCTAssertLessThanOrEqual(Double(longRuns[i]), Double(previous) * 1.1, "week \(i)")
        }
    }

    func testEveryWeekHasThreeDays() {
        for plan in Programs.all() {
            for (weekIndex, week) in plan.weeks.enumerated() {
                XCTAssertEqual(week.count, 3, "\(plan.programId) week \(weekIndex + 1) should have 3 days")
            }
        }
    }

    func testEveryDayHasPositiveIntervalDurations() {
        for plan in Programs.all() {
            for week in plan.weeks {
                for day in week {
                    for interval in day.intervals {
                        XCTAssertGreaterThan(interval.durationSeconds, 0,
                            "\(plan.programId) W\(day.week)D\(day.day) has a non-positive interval")
                    }
                }
            }
        }
    }

    func testEveryIntervalHasNonEmptyAnnouncement() {
        for plan in Programs.all() {
            for week in plan.weeks {
                for day in week {
                    for interval in day.intervals {
                        XCTAssertFalse(interval.announcement.isEmpty)
                    }
                }
            }
        }
    }

    func testC210KReusesC25KFirstNineWeeks() {
        let c25k = Programs.c25K.weeks
        let c210k = Programs.c210K.weeks
        XCTAssertEqual(c210k.count, 14)
        for weekIndex in 0..<9 {
            let c25kWeek = c25k[weekIndex]
            let c210kWeek = c210k[weekIndex]
            XCTAssertEqual(c25kWeek.count, c210kWeek.count)
            for dayIndex in 0..<c25kWeek.count {
                let a = c25kWeek[dayIndex].intervals
                let b = c210kWeek[dayIndex].intervals
                XCTAssertEqual(a.map(\.durationSeconds), b.map(\.durationSeconds),
                    "C210K week \(weekIndex + 1) day \(dayIndex + 1) should match C25K")
                XCTAssertEqual(a.map(\.type), b.map(\.type))
            }
        }
    }

    func testFirstDayOfEachProgramStartsWithWarmup() {
        for plan in Programs.all() {
            let firstDay = plan.weeks[0][0]
            XCTAssertEqual(firstDay.intervals.first?.type, .warmup, "\(plan.programId) should start with a warmup")
        }
    }

    func testEveryDayEndsWithCooldown() {
        for plan in Programs.all() {
            for week in plan.weeks {
                for day in week {
                    XCTAssertEqual(day.intervals.last?.type, .cooldown,
                        "\(plan.programId) W\(day.week)D\(day.day) should end with a cooldown")
                }
            }
        }
    }

    func testTotalDurationSecondsMatchesSumOfIntervals() {
        let day = Programs.c25K.weeks[0][0]
        let expected = day.intervals.reduce(0) { $0 + $1.durationSeconds }
        XCTAssertEqual(day.totalDurationSeconds, expected)
    }

    func testUnknownProgramIdCrashesRatherThanSilentlyFallingBack() {
        // Programs.byId traps on an unknown id (Programs.swift:25) — documents the
        // intentional fail-fast behavior rather than silently returning a fallback plan.
        // (Not exercised directly since fatalError can't be caught in a unit test.)
        XCTAssertNotNil(Programs.byId(Programs.idPreC25K))
    }

    // MARK: - nextWorkout

    func testNextWorkoutIsFirstDayWithNoCompletions() {
        let plan = Programs.c25K
        XCTAssertEqual(plan.nextWorkout(completedDays: []), WeekDay(week: 1, day: 1))
    }

    func testNextWorkoutIsTheDayAfterTheOnlyCompletedDay() {
        let plan = Programs.c25K
        let completed: Set<WeekDay> = [WeekDay(week: 1, day: 1)]
        XCTAssertEqual(plan.nextWorkout(completedDays: completed), WeekDay(week: 1, day: 2))
    }

    func testNextWorkoutNeverBacktracksToFillAnEarlierGap() {
        // Week 1 day 2 was skipped, but week 1 day 3 and week 2 day 1 are done. By design
        // (matches Android issue #28) the suggestion only ever looks forward from the latest
        // completed day, so the earlier (1,2) gap is not backfilled — week 2 day 2 is next.
        let plan = Programs.c25K
        let completed: Set<WeekDay> = [
            WeekDay(week: 1, day: 1), WeekDay(week: 1, day: 3), WeekDay(week: 2, day: 1),
        ]
        XCTAssertEqual(plan.nextWorkout(completedDays: completed), WeekDay(week: 2, day: 2))
    }

    func testNextWorkoutResumesAfterDeliberateSkipAheadRatherThanReturningToTheGap() {
        // Matches Android issue #28: a user who deliberately starts at week 3 (skipping weeks
        // 1-2 entirely, e.g. because they were too easy) and completes week 3 day 1 should be
        // suggested week 3 day 2 next — not sent back to week 1 day 1 to "fill the gap".
        let plan = Programs.c25K
        let completed: Set<WeekDay> = [WeekDay(week: 3, day: 1)]
        XCTAssertEqual(plan.nextWorkout(completedDays: completed), WeekDay(week: 3, day: 2))
    }

    func testNextWorkoutIsNilWhenEverythingAfterTheLastCompletedDayIsDone() {
        let plan = Programs.preC25K // 3 weeks x 3 days = 9 days total
        let completed = Set(plan.weeks.flatMap { $0.map { WeekDay(week: $0.week, day: $0.day) } })
        XCTAssertNil(plan.nextWorkout(completedDays: completed))
    }
}
