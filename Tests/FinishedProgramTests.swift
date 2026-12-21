import XCTest
@testable import CtoK

// Ported from the Android app's HomeViewModelTest finished-program cases.
final class FinishedProgramTests: XCTestCase {

    private func done(_ plan: WorkoutPlan, except skipped: Set<String> = []) -> [WorkoutSession] {
        plan.weeks.joined().compactMap { day in
            guard !skipped.contains("\(day.week)-\(day.day)") else { return nil }
            let s = WorkoutSession(programId: plan.programId, week: day.week, day: day.day)
            s.completed = true
            s.completedAt = s.startedAt
            return s
        }
    }

    func testAProgramWithEveryDayDoneIsFinishedWithItsFollowOns() {
        let finished = NextWorkoutResolver.finished(lastProgramId: Programs.idC25K, repeated: nil, sessions: done(Programs.c25K))
        XCTAssertEqual(finished, FinishedProgram(programId: Programs.idC25K, nextPrograms: [Programs.idB210K, Programs.idFiveKI]))
    }

    func testFinishingTheLastDayCountsEvenWithAnEarlierDaySkipped() {
        // The runner skipped ahead past week 1 day 2; the last day being done is what finishes it.
        let finished = NextWorkoutResolver.finished(lastProgramId: Programs.idC25K, repeated: nil,
                                                    sessions: done(Programs.c25K, except: ["1-2"]))
        XCTAssertNotNil(finished)
    }

    func testAProgramWithTheLastDayLeftIsNotFinished() {
        let last = Programs.c25K.weeks.last!.last!
        XCTAssertNil(NextWorkoutResolver.finished(lastProgramId: Programs.idC25K, repeated: nil,
                                                  sessions: done(Programs.c25K, except: ["\(last.week)-\(last.day)"])))
    }

    func testANewProgramIsNotFinished() {
        XCTAssertNil(NextWorkoutResolver.finished(lastProgramId: Programs.idC25K, repeated: nil, sessions: []))
    }

    func testAStoppedLastDayDoesNotFinishIt() {
        let sessions = done(Programs.c25K)
        sessions.last!.completed = false
        XCTAssertNil(NextWorkoutResolver.finished(lastProgramId: Programs.idC25K, repeated: nil, sessions: sessions))
    }

    func testNoProgramOrAnUnknownOneIsNeverFinished() {
        XCTAssertNil(NextWorkoutResolver.finished(lastProgramId: nil, repeated: nil, sessions: done(Programs.c25K)))
        XCTAssertNil(NextWorkoutResolver.finished(lastProgramId: "GONE", repeated: nil, sessions: []))
    }

    func testTheHalfMarathonBridgeHasNothingAfterIt() {
        let finished = NextWorkoutResolver.finished(lastProgramId: Programs.idBHM, repeated: nil, sessions: done(Programs.bridgeToHalf))
        XCTAssertEqual(finished?.nextPrograms, [])
    }

    func testARepeatedWeekStillToRedoMeansNotFinished() {
        let sessions = done(Programs.c25K)
        let repeated = RepeatedWeek(programId: Programs.idC25K, week: Programs.c25K.weeks.count, since: .now.addingTimeInterval(60))
        XCTAssertNil(NextWorkoutResolver.finished(lastProgramId: Programs.idC25K, repeated: repeated, sessions: sessions))
    }

    func testEveryFollowOnIsARealProgram() {
        for plan in Programs.all() {
            for id in Programs.nextPrograms(after: plan.programId) { XCTAssertTrue(Programs.isKnown(id)) }
        }
    }
}
