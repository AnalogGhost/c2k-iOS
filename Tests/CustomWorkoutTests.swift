import XCTest
@testable import CtoK

final class CustomWorkoutTests: XCTestCase {

    private let workout = CustomWorkout(runSeconds: 180, walkSeconds: 60, repeats: 8)!

    func testIdRoundTripsEveryField() {
        let variants = [
            workout,
            workout.with(warmup: false),
            workout.with(cooldown: false),
            CustomWorkout(runSeconds: 3600, walkSeconds: 0, repeats: 1, warmup: false, cooldown: false)!,
        ]
        for w in variants { XCTAssertEqual(CustomWorkout.parse(w.id), w) }
        XCTAssertEqual(workout.id, "CUSTOM_180_60_8_11")
    }

    func testInvalidIdsDoNotParse() {
        for id in ["C25K", "CUSTOM_", "CUSTOM_180_60_8", "CUSTOM_180_60_8_12", "CUSTOM_180_60_8_111",
                   "CUSTOM_x_60_8_11", "CUSTOM_5_60_8_11", "CUSTOM_180_60_31_11", "CUSTOM_180_0_3_11"] {
            XCTAssertNil(CustomWorkout.parse(id), id)
        }
    }

    func testIntervalsFollowThePattern() {
        let types = workout.intervals.map(\.type)
        XCTAssertEqual(types.first, .warmup)
        XCTAssertEqual(types.last, .cooldown)
        XCTAssertEqual(types.filter { $0 == .run }.count, 8)
        XCTAssertEqual(types.filter { $0 == .walk }.count, 8)
        XCTAssertEqual(workout.totalSeconds, 300 + 8 * 240 + 300)
    }

    func testNoWalkIsOneContinuousRun() {
        let run = CustomWorkout(runSeconds: 1800, walkSeconds: 0, repeats: 1, warmup: false, cooldown: false)!
        XCTAssertEqual(run.intervals.map(\.type), [.run])
        XCTAssertEqual(run.englishName, "Run 30:00")
    }

    func testByIdBuildsAOneDayPlan() {
        let plan = Programs.byId(workout.id)
        XCTAssertEqual(plan.totalWeeks, 1)
        XCTAssertEqual(plan.weeks[0][0].intervals.map(\.durationSeconds), workout.intervals.map(\.durationSeconds))
        XCTAssertTrue(Programs.isKnown(workout.id))
        XCTAssertFalse(Programs.isKnown("CUSTOM_nope"))
        XCTAssertFalse(Programs.all().contains { CustomWorkout.isCustom($0.programId) })
        XCTAssertNil(Programs.weekDayLabel(programId: workout.id, week: 1, day: 1))
    }

    func testGlobalWarmupSkipDoesNotOverrideTheWorkoutsOwnSwitches() {
        let day = workout.plan.workoutDay(week: 1, day: 1, skipWarmup: true, skipCooldown: true)
        XCTAssertEqual(day.intervals.first?.type, .warmup)
        XCTAssertEqual(day.intervals.last?.type, .cooldown)
    }

    func testFinishingACustomWorkoutIsNotAProgramCelebration() {
        let done = WorkoutState.completed(sessionId: UUID(), elapsedSessionSeconds: 2000, skippedRun: false)
        XCTAssertNil(CelebrationTrigger.celebration(after: done, plan: workout.plan, week: 1, day: 1,
                                                    weekThreeCelebrated: false))
    }

    func testStepsMoveThroughTheListAndStopAtTheEnds() {
        let steps = CustomWorkout.runSteps
        XCTAssertEqual(CustomWorkout.step(steps, from: 60, up: true), 90)
        XCTAssertEqual(CustomWorkout.step(steps, from: 60, up: false), 45)
        XCTAssertEqual(CustomWorkout.step(steps, from: 15, up: false), 15)
        XCTAssertEqual(CustomWorkout.step(steps, from: 3600, up: true), 3600)
        XCTAssertEqual(CustomWorkout.step(steps, from: 70, up: true), 90)
        XCTAssertEqual(CustomWorkout.step(steps, from: 70, up: false), 60)
    }

    func testClock() {
        XCTAssertEqual(CustomWorkout.clock(15), "0:15")
        XCTAssertEqual(CustomWorkout.clock(90), "1:30")
        XCTAssertEqual(CustomWorkout.clock(3600), "1:00:00")
    }

    func testSavedWorkoutsSkipUnreadableEntriesAndDuplicates() {
        XCTAssertEqual(UserPreferences.decodeCustomWorkouts(nil), [])
        XCTAssertEqual(UserPreferences.decodeCustomWorkouts([workout.id, "junk", workout.id]), [workout])
    }

    func testLocalizedNameFormatsThePattern() {
        XCTAssertEqual(workout.localizedName, "Run 3:00, walk 1:00 × 8")
        XCTAssertEqual(workout.plan.localizedName, workout.localizedName)
    }
}
