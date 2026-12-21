import XCTest
@testable import CtoK

// Ported from the Android app's QuickStartTest and NextRunWidgetTest.
@MainActor
final class QuickStartTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suite: String!

    override func setUp() {
        super.setUp()
        suite = "quick-start-test-\(UUID().uuidString)"
        defaults = UserDefaults(suiteName: suite)
        _ = QuickStartRequests.shared.take()
    }

    override func tearDown() {
        defaults.removePersistentDomain(forName: suite)
        _ = QuickStartRequests.shared.take()
        super.tearDown()
    }

    private var next: NextWorkout? { NextWorkoutResolver.next(plan: Programs.c25K, completedDays: [WeekDay(week: 1, day: 1)]) }

    // MARK: - Where it goes

    func testARunningWorkoutComesFirst() {
        let route = QuickStart.route(running: (programId: Programs.idB210K, week: 2, day: 1), next: next)
        XCTAssertEqual(route, .workout(programId: Programs.idB210K, week: 2, day: 1))
    }

    func testOtherwiseTheNextWorkout() {
        XCTAssertEqual(QuickStart.route(running: nil, next: next), .workout(programId: Programs.idC25K, week: 1, day: 2))
    }

    func testWithoutAProgramItStaysHome() {
        XCTAssertNil(QuickStart.route(running: nil, next: nil))
    }

    // MARK: - What the widget shows

    func testTheSnapshotNamesTheDayAndItsLength() {
        let snapshot = QuickStart.snapshot(next: next, streakWeeks: 3)
        XCTAssertEqual(snapshot.title, Programs.c25K.localizedName)
        XCTAssertEqual(snapshot.detail, "Week 1, Day 2 · \(next!.minutes) min")
        XCTAssertEqual(snapshot.streak, "3-week streak 🔥")
        XCTAssertEqual(snapshot.action, "Start")
    }

    func testWithoutAProgramTheSnapshotAsksForOne() {
        let snapshot = QuickStart.snapshot(next: nil, streakWeeks: 0)
        XCTAssertEqual(snapshot.title, "Pick a program to get started")
        XCTAssertNil(snapshot.detail)
        XCTAssertNil(snapshot.streak)
        XCTAssertEqual(snapshot.action, "Open")
    }

    func testTheSnapshotRoundTripsThroughTheSharedDefaults() {
        let snapshot = QuickStart.snapshot(next: next, streakWeeks: 1)
        XCTAssertNil(NextRunSnapshot.load(from: defaults))
        snapshot.save(to: defaults)
        XCTAssertEqual(NextRunSnapshot.load(from: defaults), snapshot)
    }

    func testTheWidgetReloadsOnlyWhenItsSnapshotChanges() {
        var reloads = 0
        let first = QuickStart.snapshot(next: next, streakWeeks: 1)
        XCTAssertTrue(QuickStart.publish(first, defaults: defaults) { reloads += 1 })
        XCTAssertFalse(QuickStart.publish(first, defaults: defaults) { reloads += 1 })
        XCTAssertTrue(QuickStart.publish(QuickStart.snapshot(next: next, streakWeeks: 2), defaults: defaults) { reloads += 1 })
        XCTAssertEqual(reloads, 2)
    }

    func testTheAppCanReachTheAppGroup() {
        XCTAssertNotNil(UserDefaults(suiteName: NextRunSnapshot.appGroup))
    }

    // MARK: - Asking for it

    func testTheWidgetLinkIsRecognised() {
        XCTAssertTrue(QuickStartLink.matches(URL(string: "startingline://start-next-run")!))
        XCTAssertFalse(QuickStartLink.matches(URL(string: "startingline://something-else")!))
        XCTAssertFalse(QuickStartLink.matches(URL(string: "https://start-next-run")!))
    }

    func testARequestIsTakenOnce() {
        XCTAssertFalse(QuickStartRequests.shared.take())
        QuickStartRequests.shared.request()
        XCTAssertTrue(QuickStartRequests.shared.pending)
        XCTAssertTrue(QuickStartRequests.shared.take())
        XCTAssertFalse(QuickStartRequests.shared.take())
    }

    func testTheIntentAsksForAQuickStartAndOpensTheApp() async throws {
        _ = try await StartNextRunIntent().perform()
        XCTAssertTrue(QuickStartRequests.shared.take())
        XCTAssertTrue(StartNextRunIntent.openAppWhenRun)
    }

    func testSiriIsOfferedTheShortcut() {
        XCTAssertEqual(StartingLineShortcuts.appShortcuts.count, 1)
    }
}
