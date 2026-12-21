import Foundation

/// A finished run as it goes to Apple Health: one running workout, with its distance if tracked.
struct HealthWorkout: Equatable {
    let sessionId: UUID
    /// "Beginner to 5K · Week 4, Day 2".
    let title: String
    let start: Date
    let end: Date
    let distanceMeters: Double?
    /// On a treadmill.
    let indoor: Bool

    /// Stable per session, so saving the same run again replaces it instead of adding a copy.
    var externalId: String { Self.externalId(sessionId) }
    static func externalId(_ sessionId: UUID) -> String { "starting-line-session-\(sessionId.uuidString)" }

    /// Nil for a session that never ended (the app was closed during it) or recorded no time.
    /// The workout spans start to end on the clock, pauses included, as the runner was out for
    /// all of it; an end at or before the start is moved a second on, as Health needs some length.
    static func from(_ session: WorkoutSession, title: String, indoor: Bool) -> HealthWorkout? {
        guard let completedAt = session.completedAt, session.durationSeconds > 0 else { return nil }
        return HealthWorkout(
            sessionId: session.id, title: title, start: session.startedAt,
            end: max(completedAt, session.startedAt.addingTimeInterval(1)),
            distanceMeters: session.distanceMeters > 0 ? session.distanceMeters : nil,
            indoor: indoor)
    }
}

/// Writes finished runs to the phone's health store. Data stays on the device.
protocol HealthSync: AnyObject {
    /// Whether Health is on this device.
    var isAvailable: Bool { get }
    /// Whether the runner has allowed workouts to be saved.
    func canWrite() -> Bool
    /// Asks the runner; returns whether saving is now allowed.
    func requestAuthorization() async -> Bool
    func write(_ workout: HealthWorkout) async throws
    func delete(sessionId: UUID) async throws
}

/// Sends each run that ends to `sync` while the runner has it switched on, and takes a run out
/// again when it's deleted from history. Never throws: a store that refuses (permission
/// withdrawn) leaves the run in Starting Line as it was. Port of Android's HealthExporter.
@MainActor
final class HealthExporter {
    private let sync: HealthSync
    private let enabled: () -> Bool
    private let onError: (Error) -> Void

    init(sync: HealthSync, enabled: @escaping () -> Bool, onError: @escaping (Error) -> Void = { _ in }) {
        self.sync = sync
        self.enabled = enabled
        self.onError = onError
    }

    /// Returns whether the run was written.
    @discardableResult
    func exportFinished(_ workout: HealthWorkout?) async -> Bool {
        guard sync.isAvailable, enabled(), sync.canWrite(), let workout else { return false }
        do {
            try await sync.write(workout)
            return true
        } catch {
            onError(error)
            return false
        }
    }

    /// Returns whether a delete was sent.
    @discardableResult
    func removeDeleted(sessionId: UUID) async -> Bool {
        guard sync.isAvailable, sync.canWrite() else { return false }
        do {
            try await sync.delete(sessionId: sessionId)
            return true
        } catch {
            onError(error)
            return false
        }
    }
}

/// Connects the session store to the exporter: a run that ends is saved to Health, a run deleted
/// from history is taken out. The workout's details are read as the run ends, on the main actor,
/// before the write goes off on its own.
@MainActor
final class HealthSessionListener: SessionRepositoryListener {
    private let exporter: HealthExporter
    private let indoor: () -> Bool

    init(exporter: HealthExporter, indoor: @escaping () -> Bool) {
        self.exporter = exporter
        self.indoor = indoor
    }

    func sessionFinished(_ session: WorkoutSession) {
        let title = WorkoutActivityContent.workoutName(programId: session.programId, week: session.week, day: session.day)
        let workout = HealthWorkout.from(session, title: title, indoor: indoor())
        Task { await exporter.exportFinished(workout) }
    }

    func sessionDeleted(id: UUID) {
        Task { await exporter.removeDeleted(sessionId: id) }
    }
}
