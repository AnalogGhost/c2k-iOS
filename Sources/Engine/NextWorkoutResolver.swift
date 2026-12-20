import Foundation

/// The runner's next workout in the program they're following.
struct NextWorkout {
    let programId: String
    let displayName: String
    let week: Int
    let day: Int
    /// As it will be run, with the skip warm-up and cool-down settings applied.
    let workoutDay: WorkoutDay

    /// Rounded to the nearest minute, as reminders and the widget show it.
    var minutes: Int { (workoutDay.totalDurationSeconds + 30) / 60 }
}

/// Shared by the home screen's Continue card, run reminders, the widget and quick start, so they
/// all point at the same day.
enum NextWorkoutResolver {

    static func resolve(lastProgramId: String?, repeated: RepeatedWeek?, sessions: [WorkoutSession],
                        skipWarmup: Bool = false, skipCooldown: Bool = false) -> NextWorkout? {
        guard let programId = lastProgramId,
              let plan = Programs.all().first(where: { $0.programId == programId }) else { return nil }
        return next(plan: plan, completedDays: completedDays(plan: plan, sessions: sessions),
                    repeated: repeated, sessions: sessions, skipWarmup: skipWarmup, skipCooldown: skipCooldown)
    }

    static func completedDays(plan: WorkoutPlan, sessions: [WorkoutSession]) -> Set<WeekDay> {
        Set(sessions.filter { $0.programId == plan.programId && $0.completed }.map { WeekDay(week: $0.week, day: $0.day) })
    }

    static func next(plan: WorkoutPlan, completedDays: Set<WeekDay>, repeated: RepeatedWeek? = nil,
                     sessions: [WorkoutSession] = [], skipWarmup: Bool = false, skipCooldown: Bool = false) -> NextWorkout? {
        // A week the runner chose to repeat comes first; once it's done again, the plan's usual
        // next workout (the day they were stuck on) takes over.
        guard let wd = ProgressionAdvisor.nextInRepeatedWeek(plan: plan, repeated: repeated, sessions: sessions)
            ?? plan.nextWorkout(completedDays: completedDays) else { return nil }
        return NextWorkout(
            programId: plan.programId,
            displayName: plan.localizedName,
            week: wd.week,
            day: wd.day,
            workoutDay: plan.workoutDay(week: wd.week, day: wd.day, skipWarmup: skipWarmup, skipCooldown: skipCooldown)
        )
    }
}

extension UserPreferences {
    /// The next workout with these preferences' program, repeated week and skip settings.
    func nextWorkout(sessions: [WorkoutSession]) -> NextWorkout? {
        NextWorkoutResolver.resolve(lastProgramId: lastProgramId, repeated: repeatedWeek, sessions: sessions,
                                    skipWarmup: skipWarmup, skipCooldown: skipCooldown)
    }
}
