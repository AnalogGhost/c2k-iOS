import Foundation

/// How long the runner can run without stopping today, the first-launch picker's first question.
enum RunningLevel: String, CaseIterable {
    case none, minutes, halfHour, hour
}

/// What a runner who can already manage 5K wants next, the picker's second question.
enum RunningGoal: String, CaseIterable {
    case further, longer, faster
}

/// Turns the first-launch picker's answers into one program. Ported from Android.
enum ProgramRecommender {

    /// Only a runner who can already manage 5K has more than one sensible next step.
    static func needsGoal(_ level: RunningLevel) -> Bool { level == .halfHour }

    static func recommend(_ level: RunningLevel, goal: RunningGoal? = nil) -> String {
        switch level {
        case .none:    return Programs.idPreC25K
        case .minutes: return Programs.idC25K
        case .halfHour:
            switch goal {
            case .longer: return Programs.idOHR
            case .faster: return Programs.idFiveKI
            case .further, nil: return Programs.idB210K
            }
        case .hour:    return Programs.idBHM
        }
    }

    /// Whether to open the picker on launch: only for a new runner, never for someone who has run
    /// or picked a program already, including everyone upgrading from an earlier version.
    static func shouldOffer(answered: Bool, hasSessions: Bool, hasProgram: Bool) -> Bool {
        !answered && !hasSessions && !hasProgram
    }
}
