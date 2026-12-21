import ActivityKit
import Foundation

/// Starts, updates and ends the workout's Live Activity; a protocol so WorkoutManager can be
/// tested with a spy.
@MainActor
protocol WorkoutActivityControlling: AnyObject {
    func start(workoutName: String, state: WorkoutActivityAttributes.ContentState)
    func update(_ state: WorkoutActivityAttributes.ContentState)
    /// `final` stays on the Lock Screen for a few minutes; nil removes the activity at once.
    func end(final: WorkoutActivityAttributes.ContentState?)
}

/// The workout on the Lock Screen and in the Dynamic Island. Does nothing when the runner has
/// turned Live Activities off for the app.
@MainActor
final class WorkoutLiveActivity: WorkoutActivityControlling {
    /// How long a finished workout stays on the Lock Screen.
    static let finishedLingerSeconds: TimeInterval = 5 * 60

    private var activity: Activity<WorkoutActivityAttributes>?

    func start(workoutName: String, state: WorkoutActivityAttributes.ContentState) {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // One workout at a time: anything left from a run the app was closed during goes first.
        for stale in Activity<WorkoutActivityAttributes>.activities {
            Task { await stale.end(nil, dismissalPolicy: .immediate) }
        }
        activity = try? Activity.request(
            attributes: WorkoutActivityAttributes(workoutName: workoutName),
            content: ActivityContent(state: state, staleDate: nil))
    }

    func update(_ state: WorkoutActivityAttributes.ContentState) {
        guard let activity else { return }
        Task { await activity.update(ActivityContent(state: state, staleDate: nil)) }
    }

    func end(final: WorkoutActivityAttributes.ContentState?) {
        guard let activity else { return }
        self.activity = nil
        Task {
            if let final {
                await activity.end(ActivityContent(state: final, staleDate: nil),
                                   dismissalPolicy: .after(.now.addingTimeInterval(Self.finishedLingerSeconds)))
            } else {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
    }
}
