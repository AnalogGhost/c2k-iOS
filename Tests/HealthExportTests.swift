import XCTest
import HealthKit
import SwiftData
@testable import CtoK

final class FakeHealthSync: HealthSync {
    var isAvailable = true
    var permitted = true
    var failWith: Error?
    private(set) var written: [HealthWorkout] = []
    private(set) var deleted: [UUID] = []
    func canWrite() -> Bool { permitted }
    func requestAuthorization() async -> Bool { permitted }
    func write(_ workout: HealthWorkout) async throws {
        if let failWith { throw failWith }
        written.append(workout)
    }
    func delete(sessionId: UUID) async throws {
        if let failWith { throw failWith }
        deleted.append(sessionId)
    }
}

// Ported from the Android app's HealthExportTest.
@MainActor
final class HealthExportTests: XCTestCase {

    private let start = Date(timeIntervalSince1970: 1_800_000_000)

    private func session(duration: Int = 1800, ended: Bool = true, endOffset: TimeInterval = 1900,
                         distance: Double = 3200) -> WorkoutSession {
        let s = WorkoutSession(programId: Programs.idC25K, week: 4, day: 2)
        s.startedAt = start
        s.durationSeconds = duration
        s.distanceMeters = distance
        s.completed = true
        s.completedAt = ended ? start.addingTimeInterval(endOffset) : nil
        return s
    }

    // MARK: - HealthWorkout

    func testAFinishedRunSpansStartToEndOnTheClock() throws {
        let s = session()
        let workout = try XCTUnwrap(HealthWorkout.from(s, title: "C25K", indoor: false))
        XCTAssertEqual(workout.start, start)
        XCTAssertEqual(workout.end, start.addingTimeInterval(1900), "pauses included")
        XCTAssertEqual(workout.distanceMeters, 3200)
        XCTAssertEqual(workout.externalId, "starting-line-session-\(s.id.uuidString)")
    }

    func testARunTheAppWasClosedDuringIsNotSaved() {
        XCTAssertNil(HealthWorkout.from(session(ended: false), title: "", indoor: false))
    }

    func testARunWithNoTimeIsNotSaved() {
        XCTAssertNil(HealthWorkout.from(session(duration: 0), title: "", indoor: false))
    }

    func testNoDistanceMeansNoneIsSent() {
        XCTAssertNil(HealthWorkout.from(session(distance: 0), title: "", indoor: true)?.distanceMeters)
    }

    func testAnEndAtTheStartIsMovedASecondOn() {
        XCTAssertEqual(HealthWorkout.from(session(endOffset: 0), title: "", indoor: false)?.end, start.addingTimeInterval(1))
    }

    // MARK: - HealthKit samples

    func testTheWorkoutCarriesItsIdTitleAndWhetherIndoor() throws {
        let workout = try XCTUnwrap(HealthWorkout.from(session(), title: "Beginner to 5K · Week 4, Day 2", indoor: true))
        let metadata = HealthKitSync.metadata(workout)
        XCTAssertEqual(metadata[HKMetadataKeyExternalUUID] as? String, workout.externalId)
        XCTAssertEqual(metadata[HKMetadataKeyWorkoutBrandName] as? String, "Beginner to 5K · Week 4, Day 2")
        XCTAssertEqual(metadata[HKMetadataKeyIndoorWorkout] as? Bool, true)
    }

    func testTheDistanceIsOneSampleOverTheRunInMetres() throws {
        let workout = try XCTUnwrap(HealthWorkout.from(session(), title: "", indoor: false))
        let sample = try XCTUnwrap(HealthKitSync.distanceSample(workout))
        XCTAssertEqual(sample.quantityType, HKQuantityType(.distanceWalkingRunning))
        XCTAssertEqual(sample.quantity.doubleValue(for: .meter()), 3200)
        XCTAssertEqual(sample.startDate, workout.start)
        XCTAssertEqual(sample.endDate, workout.end)
        XCTAssertEqual(sample.metadata?[HKMetadataKeyExternalUUID] as? String, workout.externalId)
        XCTAssertNil(HealthKitSync.distanceSample(HealthWorkout.from(session(distance: 0), title: "", indoor: false)!))
    }

    func testOnlyWorkoutsAndDistanceAreAskedFor() {
        XCTAssertEqual(HealthKitSync.shareTypes, [HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning)])
    }

    // MARK: - Exporter

    private func workout() -> HealthWorkout { HealthWorkout.from(session(), title: "t", indoor: false)! }

    func testAFinishedRunIsWrittenWhenSwitchedOnAndAllowed() async {
        let sync = FakeHealthSync()
        let workout = workout()
        let written = await HealthExporter(sync: sync, enabled: { true }).exportFinished(workout)
        XCTAssertTrue(written)
        XCTAssertEqual(sync.written, [workout])
    }

    func testNothingIsWrittenWhenSwitchedOff() async {
        let sync = FakeHealthSync()
        let result = await HealthExporter(sync: sync, enabled: { false }).exportFinished(workout())
        XCTAssertFalse(result)
        XCTAssertTrue(sync.written.isEmpty)
    }

    func testNothingIsWrittenWithoutPermission() async {
        let sync = FakeHealthSync()
        sync.permitted = false
        let result = await HealthExporter(sync: sync, enabled: { true }).exportFinished(workout())
        XCTAssertFalse(result)
        XCTAssertTrue(sync.written.isEmpty)
    }

    func testNothingIsWrittenWithoutHealth() async {
        let sync = FakeHealthSync()
        sync.isAvailable = false
        let result = await HealthExporter(sync: sync, enabled: { true }).exportFinished(workout())
        XCTAssertFalse(result)
    }

    func testARunThatCantBeSavedIsSkipped() async {
        let sync = FakeHealthSync()
        let result = await HealthExporter(sync: sync, enabled: { true }).exportFinished(nil)
        XCTAssertFalse(result)
    }

    func testARefusedWriteIsReportedNotThrown() async {
        let sync = FakeHealthSync()
        sync.failWith = NSError(domain: "health", code: 5)
        var errors = 0
        let written = await HealthExporter(sync: sync, enabled: { true }, onError: { _ in errors += 1 }).exportFinished(workout())
        XCTAssertFalse(written)
        XCTAssertEqual(errors, 1)
    }

    func testADeletedRunIsRemovedEvenWithTheSwitchOff() async {
        // Turning the switch off stops new runs going in; a run already there still leaves with its deletion.
        let sync = FakeHealthSync()
        let id = UUID()
        let result = await HealthExporter(sync: sync, enabled: { false }).removeDeleted(sessionId: id)
        XCTAssertTrue(result)
        XCTAssertEqual(sync.deleted, [id])
    }

    func testADeleteWithoutPermissionIsNotSent() async {
        let sync = FakeHealthSync()
        sync.permitted = false
        let result = await HealthExporter(sync: sync, enabled: { true }).removeDeleted(sessionId: UUID())
        XCTAssertFalse(result)
        XCTAssertTrue(sync.deleted.isEmpty)
    }

    func testARefusedDeleteIsReportedNotThrown() async {
        let sync = FakeHealthSync()
        sync.failWith = NSError(domain: "health", code: 5)
        var errors = 0
        let result = await HealthExporter(sync: sync, enabled: { true }, onError: { _ in errors += 1 }).removeDeleted(sessionId: UUID())
        XCTAssertFalse(result)
        XCTAssertEqual(errors, 1)
    }

    // MARK: - From the session store

    func testFinishingAndDeletingARunReachHealth() async throws {
        let container = try ModelContainer(for: WorkoutSession.self, RoutePoint.self,
                                           configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let repo = SessionRepository(context: ModelContext(container))
        let sync = FakeHealthSync()
        let previous = SessionRepository.listener
        SessionRepository.listener = HealthSessionListener(
            exporter: HealthExporter(sync: sync, enabled: { true }), indoor: { true })
        defer { SessionRepository.listener = previous }

        let id = repo.startSession(programId: Programs.idC25K, week: 4, day: 2)
        repo.finishSession(id: id, durationSeconds: 1500, distanceMeters: 0, completed: true)
        try await waitUntil { !sync.written.isEmpty }
        let written = try XCTUnwrap(sync.written.first)
        XCTAssertEqual(written.sessionId, id)
        XCTAssertEqual(written.title, "\(Programs.localizedName(for: Programs.idC25K)) · Week 4, Day 2")
        XCTAssertTrue(written.indoor)
        XCTAssertNil(written.distanceMeters)

        repo.deleteSession(id: id)
        try await waitUntil { !sync.deleted.isEmpty }
        XCTAssertEqual(sync.deleted, [id])
    }

    private func waitUntil(_ predicate: () -> Bool) async throws {
        let deadline = Date().addingTimeInterval(5)
        while !predicate() && Date() < deadline { try await Task.sleep(for: .milliseconds(20)) }
        XCTAssertTrue(predicate())
    }

    // Against the real Health store: runs only where the app has been allowed to save workouts
    // (the Apple Health UI test grants it on the simulator), and skips elsewhere.
    func testHealthKitAcceptsAWorkoutAndItsRemoval() async throws {
        let sync = HealthKitSync()
        try XCTSkipUnless(sync.canWrite(), "Health access not granted on this simulator")
        let session = session()
        let workout = try XCTUnwrap(HealthWorkout.from(session, title: "Test run", indoor: false))
        try await sync.write(workout)
        // Saving again replaces the first copy rather than failing or adding one.
        try await sync.write(workout)
        try await sync.delete(sessionId: session.id)
    }

    func testTheSettingPersistsAndStartsOff() {
        let saved = UserDefaults.standard.object(forKey: "health_enabled")
        defer {
            if let saved { UserDefaults.standard.set(saved, forKey: "health_enabled") }
            else { UserDefaults.standard.removeObject(forKey: "health_enabled") }
        }
        UserDefaults.standard.removeObject(forKey: "health_enabled")
        XCTAssertFalse(UserPreferences().healthEnabled)
        UserPreferences().healthEnabled = true
        XCTAssertTrue(UserPreferences().healthEnabled)
    }
}
