import XCTest
@testable import CtoK

// Ported from the Android app's LiveProgressTest, for the Live Activity's content.
final class WorkoutActivityContentTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_000_000)

    private func snapshot(_ type: IntervalType = .run, duration: Int = 90, remaining: Int = 60, index: Int = 2,
                          total: Int = 9, runsLeft: Int = 3, elapsed: Int = 300) -> WorkoutState.ActiveSnapshot {
        WorkoutState.ActiveSnapshot(
            currentInterval: Interval(type: type, durationSeconds: duration), nextInterval: nil,
            intervalIndex: index, totalIntervals: total, remainingRunIntervals: runsLeft,
            secondsRemainingInInterval: remaining, elapsedSessionSeconds: elapsed, sessionId: UUID())
    }

    func testARunningIntervalCountsDownToItsEnd() {
        let state = WorkoutActivityContent.state(snapshot(), paused: false, totalSeconds: 1200, now: now)
        XCTAssertEqual(state.kind, .run)
        XCTAssertEqual(state.title, intervalLabel(.run))
        XCTAssertEqual(state.intervalEnd, now.addingTimeInterval(60))
        XCTAssertEqual(state.intervalStart, now.addingTimeInterval(-30), "began 30 s ago of 90")
        XCTAssertNil(state.pausedRemainingSeconds)
        XCTAssertFalse(state.isPaused)
        XCTAssertEqual(state.workoutProgress, 0.25, accuracy: 0.0001)
    }

    func testTheSubtitleMatchesNowPlaying() {
        let s = snapshot()
        XCTAssertEqual(WorkoutActivityContent.state(s, paused: false, totalSeconds: 1200).subtitle,
                       WorkoutManager.nowPlayingSubtitle(s))
    }

    func testPausedHoldsTheSecondsLeftAndSaysPaused() {
        let state = WorkoutActivityContent.state(snapshot(remaining: 42), paused: true, totalSeconds: 1200, now: now)
        XCTAssertEqual(state.pausedRemainingSeconds, 42)
        XCTAssertTrue(state.isPaused)
        XCTAssertFalse(state.pausedLabel.isEmpty)
        XCTAssertNotEqual(state.pausedLabel, "notification_chip_paused")
    }

    func testProgressStaysBetweenZeroAndOne() {
        XCTAssertEqual(WorkoutActivityContent.state(snapshot(elapsed: 5000), paused: false, totalSeconds: 1200).workoutProgress, 1)
        XCTAssertEqual(WorkoutActivityContent.state(snapshot(elapsed: 10), paused: false, totalSeconds: 0).workoutProgress, 0)
    }

    func testANegativeRemainderIsTreatedAsTheEnd() {
        let state = WorkoutActivityContent.state(snapshot(remaining: -3), paused: false, totalSeconds: 1200, now: now)
        XCTAssertEqual(state.intervalEnd, now)
        XCTAssertLessThanOrEqual(state.intervalStart, state.intervalEnd)
    }

    func testEachIntervalTypeHasItsKind() {
        let kinds = [IntervalType.warmup, .run, .walk, .cooldown].map {
            WorkoutActivityContent.state(snapshot($0), paused: false, totalSeconds: 1).kind
        }
        XCTAssertEqual(kinds, [.warmup, .run, .walk, .cooldown])
    }

    func testTheFinishedStateIsComplete() {
        let state = WorkoutActivityContent.complete(now: now)
        XCTAssertEqual(state.kind, .complete)
        XCTAssertEqual(state.workoutProgress, 1)
        XCTAssertFalse(state.title.isEmpty)
    }

    func testTheNameIncludesTheDayExceptForACustomWorkout() {
        XCTAssertEqual(WorkoutActivityContent.workoutName(programId: Programs.idC25K, week: 4, day: 2),
                       "\(Programs.localizedName(for: Programs.idC25K)) · Week 4, Day 2")
        let custom = CustomWorkout.standard.id
        XCTAssertEqual(WorkoutActivityContent.workoutName(programId: custom, week: 1, day: 1), Programs.localizedName(for: custom))
    }

    // MARK: - When to update

    private func shown(_ index: Int, paused: Bool = false, end: TimeInterval = 0) -> WorkoutActivityContent.Shown {
        .init(intervalIndex: index, paused: paused, intervalEnd: now.addingTimeInterval(end))
    }

    func testTheFirstStateAlwaysShows() {
        XCTAssertTrue(WorkoutActivityContent.needsUpdate(previous: nil, current: shown(0)))
    }

    func testTheSameIntervalCountingDownNeedsNothing() {
        XCTAssertFalse(WorkoutActivityContent.needsUpdate(previous: shown(1), current: shown(1, end: 0.8)))
    }

    func testANewIntervalOrPausingOrResumingUpdates() {
        XCTAssertTrue(WorkoutActivityContent.needsUpdate(previous: shown(1), current: shown(2)))
        XCTAssertTrue(WorkoutActivityContent.needsUpdate(previous: shown(1), current: shown(1, paused: true)))
        XCTAssertTrue(WorkoutActivityContent.needsUpdate(previous: shown(1, paused: true), current: shown(1)))
    }

    func testRestartingTheSameIntervalUpdates() {
        XCTAssertTrue(WorkoutActivityContent.needsUpdate(previous: shown(1), current: shown(1, end: 45)))
    }

    func testWhilePausedTheMovingEndIsIgnored() {
        XCTAssertFalse(WorkoutActivityContent.needsUpdate(previous: shown(1, paused: true), current: shown(1, paused: true, end: 30)))
    }
}
