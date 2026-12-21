import ActivityKit
import Foundation

/// The running workout as the Lock Screen and Dynamic Island show it. Shared by the app, which
/// starts and updates it, and the widget extension, which draws it. Every string is localized by
/// the app first, so the extension follows the app's own language setting.
struct WorkoutActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        enum Kind: String, Codable { case warmup, run, walk, cooldown, complete }

        var kind: Kind
        /// "RUN", "WALK", or "Workout Complete!".
        var title: String
        /// "Interval 3 of 9  •  2 runs left".
        var subtitle: String
        /// The current interval's span; the views count down to `intervalEnd` on their own, so
        /// the app updates the activity only when the interval or the pause state changes.
        var intervalStart: Date
        var intervalEnd: Date
        /// Seconds left in the interval while paused, when the countdown stands still; nil while running.
        var pausedRemainingSeconds: Int?
        /// "Paused", shown in place of the countdown.
        var pausedLabel: String
        /// How far through the whole workout, 0…1, as of the update.
        var workoutProgress: Double

        var isPaused: Bool { pausedRemainingSeconds != nil }
    }

    /// The program and day, "Beginner to 5K · Week 4, Day 2".
    var workoutName: String
}
