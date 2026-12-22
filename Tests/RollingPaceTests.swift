import XCTest
@testable import CtoK

final class RollingPaceTests: XCTestCase {
    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    /// Fixes once a second at a steady `metersPerSecond`, from `startSeconds` for `seconds`.
    @discardableResult
    private func run(_ pace: inout RollingPace, metersPerSecond: Double, seconds: Int,
                     startSeconds: Int = 0, startMeters: Double = 0) -> Double {
        var meters = startMeters
        for s in 0...seconds {
            if s > 0 { meters += metersPerSecond }
            pace.add(at: start.addingTimeInterval(TimeInterval(startSeconds + s)), totalDistanceMeters: meters)
        }
        return meters
    }

    func testASteadyRunGivesItsPace() {
        var pace = RollingPace()
        run(&pace, metersPerSecond: 1000.0 / 360, seconds: 20)   // 6:00 per km
        XCTAssertEqual(pace.secondsPerKm, 360)
    }

    func testNothingUntilFiveSecondsOfFixes() {
        var pace = RollingPace()
        run(&pace, metersPerSecond: 3, seconds: 4)
        XCTAssertNil(pace.secondsPerKm)
        pace.add(at: start.addingTimeInterval(5), totalDistanceMeters: 15)
        XCTAssertEqual(pace.secondsPerKm, 333)
    }

    func testAJumpyFixDoesNotSwingTheNumber() {
        var pace = RollingPace()
        let meters = run(&pace, metersPerSecond: 2.5, seconds: 15)   // 6:40 per km
        // One fix that places the runner 6 m ahead of where they are, then back on track.
        pace.add(at: start.addingTimeInterval(16), totalDistanceMeters: meters + 2.5 + 6)
        pace.add(at: start.addingTimeInterval(17), totalDistanceMeters: meters + 5)
        XCTAssertEqual(pace.secondsPerKm, 400)
    }

    func testOnlyTheLastFifteenSecondsCount() {
        var pace = RollingPace()
        let meters = run(&pace, metersPerSecond: 2, seconds: 60)            // a walk, 8:20 per km
        run(&pace, metersPerSecond: 3, seconds: 15, startSeconds: 60, startMeters: meters)
        XCTAssertEqual(pace.secondsPerKm, 333)                               // the run since, 5:33
    }

    func testStandingStillShowsNothing() {
        var pace = RollingPace()
        run(&pace, metersPerSecond: 0.2, seconds: 20)
        XCTAssertNil(pace.secondsPerKm)
    }

    func testResetForgetsTheTimeBeforeAPause() {
        var pace = RollingPace()
        let meters = run(&pace, metersPerSecond: 3, seconds: 20)
        pace.reset()
        XCTAssertNil(pace.secondsPerKm)
        run(&pace, metersPerSecond: 3, seconds: 5, startSeconds: 200, startMeters: meters)
        XCTAssertEqual(pace.secondsPerKm, 333)
    }

    func testAFixFromBeforeTheLastStartsAgain() {
        var pace = RollingPace()
        run(&pace, metersPerSecond: 3, seconds: 20)
        pace.add(at: start.addingTimeInterval(10), totalDistanceMeters: 100)
        XCTAssertNil(pace.secondsPerKm)
    }

    func testFormatsMinutesAndSeconds() {
        XCTAssertEqual(RollingPace.format(307), "5:07")
        XCTAssertEqual(RollingPace.format(720), "12:00")
        XCTAssertEqual(RollingPace.format(59), "0:59")
    }
}
