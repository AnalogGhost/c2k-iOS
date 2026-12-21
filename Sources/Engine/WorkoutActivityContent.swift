import Foundation

/// Builds the Live Activity's content from the engine's state. Pure, so it's tested directly.
enum WorkoutActivityContent {

    static func state(_ snapshot: WorkoutState.ActiveSnapshot, paused: Bool, totalSeconds: Int,
                      now: Date = .now) -> WorkoutActivityAttributes.ContentState {
        let interval = snapshot.currentInterval
        let remaining = max(0, snapshot.secondsRemainingInInterval)
        let end = now.addingTimeInterval(TimeInterval(remaining))
        return WorkoutActivityAttributes.ContentState(
            kind: kind(interval.type),
            title: intervalLabel(interval.type),
            subtitle: WorkoutManager.nowPlayingSubtitle(snapshot),
            intervalStart: end.addingTimeInterval(-TimeInterval(max(interval.durationSeconds, remaining))),
            intervalEnd: end,
            pausedRemainingSeconds: paused ? remaining : nil,
            pausedLabel: String(localized: "notification_chip_paused"),
            workoutProgress: totalSeconds > 0 ? min(1, max(0, Double(snapshot.elapsedSessionSeconds) / Double(totalSeconds))) : 0
        )
    }

    static func complete(now: Date = .now) -> WorkoutActivityAttributes.ContentState {
        WorkoutActivityAttributes.ContentState(
            kind: .complete,
            title: String(localized: "Workout Complete!"),
            subtitle: String(localized: "Great job! Keep up the good work."),
            intervalStart: now, intervalEnd: now,
            pausedRemainingSeconds: nil,
            pausedLabel: String(localized: "notification_chip_paused"),
            workoutProgress: 1
        )
    }

    /// "Beginner to 5K · Week 4, Day 2", or just the name for a custom workout.
    static func workoutName(programId: String, week: Int, day: Int) -> String {
        let name = Programs.localizedName(for: programId)
        guard let weekDay = Programs.weekDayLabel(programId: programId, week: week, day: day) else { return name }
        return "\(name) · \(weekDay)"
    }

    /// What the activity last showed, to tell when it needs updating.
    struct Shown: Equatable {
        let intervalIndex: Int
        let paused: Bool
        let intervalEnd: Date
    }

    /// Whether the activity needs updating: a new interval, paused or resumed, or the interval's
    /// end moved (skipping back restarts the same interval). The countdown itself runs in the
    /// activity's views, so a running interval needs nothing more. While paused the end moves
    /// with the clock and is ignored.
    static func needsUpdate(previous: Shown?, current: Shown) -> Bool {
        guard let previous else { return true }
        if previous.intervalIndex != current.intervalIndex || previous.paused != current.paused { return true }
        return !current.paused && abs(previous.intervalEnd.timeIntervalSince(current.intervalEnd)) > 2
    }

    private static func kind(_ type: IntervalType) -> WorkoutActivityAttributes.ContentState.Kind {
        switch type {
        case .warmup: return .warmup
        case .run: return .run
        case .walk: return .walk
        case .cooldown: return .cooldown
        }
    }
}
