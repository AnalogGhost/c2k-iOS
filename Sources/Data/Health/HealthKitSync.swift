import Foundation
import HealthKit

/// Apple Health. Asks only to save workouts and running distance; reads nothing.
final class HealthKitSync: HealthSync {
    private let store = HKHealthStore()

    static let shareTypes: Set<HKSampleType> = [HKObjectType.workoutType(), HKQuantityType(.distanceWalkingRunning)]

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    func canWrite() -> Bool {
        isAvailable && store.authorizationStatus(for: HKObjectType.workoutType()) == .sharingAuthorized
    }

    func requestAuthorization() async -> Bool {
        guard isAvailable else { return false }
        try? await store.requestAuthorization(toShare: Self.shareTypes, read: [])
        return canWrite()
    }

    func write(_ workout: HealthWorkout) async throws {
        // A run saved before (and saved again, say after a restore) replaces its old copy.
        try await delete(sessionId: workout.sessionId)

        let configuration = HKWorkoutConfiguration()
        configuration.activityType = .running
        configuration.locationType = workout.indoor ? .indoor : .outdoor
        let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: .local())
        try await builder.beginCollection(at: workout.start)
        if let distance = Self.distanceSample(workout) {
            try await builder.addSamples([distance])
        }
        try await builder.addMetadata(Self.metadata(workout))
        try await builder.endCollection(at: workout.end)
        _ = try await builder.finishWorkout()
    }

    func delete(sessionId: UUID) async throws {
        let predicate = HKQuery.predicateForObjects(withMetadataKey: HKMetadataKeyExternalUUID,
                                                    allowedValues: [HealthWorkout.externalId(sessionId)])
        for type in Self.shareTypes {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
                store.deleteObjects(of: type, predicate: predicate) { _, _, error in
                    if let error { continuation.resume(throwing: error) } else { continuation.resume() }
                }
            }
        }
    }

    /// The workout's own details. The external id lets the run be found again to replace or
    /// remove it; Health shows the brand name as where the workout came from.
    static func metadata(_ workout: HealthWorkout) -> [String: Any] {
        [
            HKMetadataKeyExternalUUID: workout.externalId,
            HKMetadataKeyIndoorWorkout: workout.indoor,
            HKMetadataKeyWorkoutBrandName: workout.title,
        ]
    }

    /// The distance as one sample over the whole run, carrying the same external id; nil when
    /// none was measured.
    static func distanceSample(_ workout: HealthWorkout) -> HKQuantitySample? {
        guard let meters = workout.distanceMeters else { return nil }
        return HKQuantitySample(
            type: HKQuantityType(.distanceWalkingRunning),
            quantity: HKQuantity(unit: .meter(), doubleValue: meters),
            start: workout.start, end: workout.end,
            metadata: [HKMetadataKeyExternalUUID: workout.externalId])
    }
}

/// The app's one Apple Health connection, shared by Settings and the exporter.
enum HealthService {
    static let shared: HealthSync = HealthKitSync()
}
