enum Programs {

    static let idPreC25K = "PRE_C25K"
    static let idC25K  = "C25K"
    static let idC210K = "C210K"
    static let idB210K = "B210K"
    static let idOHR   = "OHR"
    static let idFiveKI = "5KI"
    static let idBHM   = "BHM"

    static let preC25K       = buildPreC25K()
    static let c25K          = buildC25K()
    static let c210K         = buildC210K()
    static let b210K         = buildB210K()
    static let oneHourRunner = buildOneHourRunner()
    static let fiveKImprover = buildFiveKImprover()
    static let bridgeToHalf  = buildBridgeToHalf()

    static func byId(_ id: String) -> WorkoutPlan {
        switch id {
        case idPreC25K: return preC25K
        case idC25K:   return c25K
        case idC210K:  return c210K
        case idB210K:  return b210K
        case idOHR:    return oneHourRunner
        case idFiveKI: return fiveKImprover
        case idBHM:    return bridgeToHalf
        default:
            guard let custom = CustomWorkout.parse(id) else { fatalError("Unknown program: \(id)") }
            return custom.plan
        }
    }

    /// Whether this version can run `id`: a built-in program or a valid custom workout.
    static func isKnown(_ id: String) -> Bool {
        all().contains { $0.programId == id } || CustomWorkout.parse(id) != nil
    }

    /// The name a runner sees for any program id: a built-in program's translated name, a custom
    /// workout's pattern, or the raw id for a program this version doesn't have.
    static func localizedName(for id: String) -> String {
        isKnown(id) ? byId(id).localizedName : id
    }

    /// "Week 2, Day 3", or nil for a custom workout, which has no weeks.
    static func weekDayLabel(programId: String, week: Int, day: Int) -> String? {
        CustomWorkout.isCustom(programId) ? nil
            : String(format: String(localized: "history_week_day"), week, day)
    }

    /// The programs to suggest once `programId` is finished, the closest fit first.
    static func nextPrograms(after programId: String) -> [String] {
        switch programId {
        case idPreC25K:        return [idC25K]
        case idC25K:           return [idB210K, idFiveKI]
        case idB210K, idC210K: return [idOHR, idBHM, idFiveKI]
        case idOHR:            return [idBHM]
        case idFiveKI:         return [idB210K]
        default:               return []
        }
    }

    static func all() -> [WorkoutPlan] {
        [preC25K, c25K, c210K, b210K, oneHourRunner, fiveKImprover, bridgeToHalf]
    }

    // MARK: - Helpers

    private static func warmup()   -> Interval { Interval(type: .warmup,   durationSeconds: 300) }
    private static func cooldown() -> Interval { Interval(type: .cooldown, durationSeconds: 300) }
    private static func run(_ s: Int)  -> Interval { Interval(type: .run,  durationSeconds: s) }
    private static func walk(_ s: Int) -> Interval { Interval(type: .walk, durationSeconds: s) }

    private static func repeatRunWalk(_ times: Int, run runSec: Int, walk walkSec: Int) -> [Interval] {
        var result = [warmup()]
        for _ in 0..<times { result += [run(runSec), walk(walkSec)] }
        result.append(cooldown())
        return result
    }

    private static func day(_ week: Int, _ day: Int, _ intervals: [Interval]) -> WorkoutDay {
        WorkoutDay(week: week, day: day, intervals: intervals)
    }

    private static func uniformWeek(_ week: Int, _ intervals: [Interval]) -> [WorkoutDay] {
        [day(week, 1, intervals), day(week, 2, intervals), day(week, 3, intervals)]
    }

    private static func continuousRun(_ week: Int, _ runSec: Int) -> [WorkoutDay] {
        uniformWeek(week, [warmup(), run(runSec), cooldown()])
    }

    // MARK: - Pre-C25K
    // Gentler lead-in for absolute beginners who find C25K Week 1 too hard.
    // Graduates to C25K Week 1 by the final week.

    private static func buildPreC25K() -> WorkoutPlan {
        let weeks: [[WorkoutDay]] = [
            uniformWeek(1, repeatRunWalk(8, run: 30, walk: 90)),
            uniformWeek(2, repeatRunWalk(8, run: 45, walk: 90)),
            uniformWeek(3, repeatRunWalk(8, run: 60, walk: 90)),
        ]
        return WorkoutPlan(
            programId: idPreC25K,
            displayName: "5K Starter",
            description: "3-week starter for beginners who find Week 1 of Beginner to 5K too hard. Graduates into Beginner to 5K.",
            weeks: weeks,
            prerequisite: nil
        )
    }

    // MARK: - C25K

    private static func buildC25K() -> WorkoutPlan {
        let weeks: [[WorkoutDay]] = [
            uniformWeek(1, repeatRunWalk(8, run: 60, walk: 90)),
            uniformWeek(2, repeatRunWalk(6, run: 90, walk: 120)),
            uniformWeek(3, [warmup(), run(90), walk(90), run(180), walk(180),
                                     run(90), walk(90), run(180), walk(180), cooldown()]),
            uniformWeek(4, [warmup(), run(180), walk(90), run(300), walk(150),
                                     run(180), walk(90), run(300), cooldown()]),
            [
                day(5, 1, repeatRunWalk(3, run: 300, walk: 180)),
                day(5, 2, [warmup(), run(480), walk(300), run(480), walk(300), cooldown()]),
                day(5, 3, [warmup(), run(1200), cooldown()]),
            ],
            [
                day(6, 1, [warmup(), run(300), walk(180), run(480), walk(180), run(300), cooldown()]),
                day(6, 2, [warmup(), run(600), walk(180), run(600), walk(180), cooldown()]),
                day(6, 3, [warmup(), run(1320), cooldown()]),
            ],
            continuousRun(7, 1500),
            continuousRun(8, 1680),
            continuousRun(9, 1800),
        ]
        return WorkoutPlan(
            programId: idC25K,
            displayName: "Beginner to 5K",
            description: "9-week program to run 5K. Start here — no fitness required.",
            weeks: weeks,
            prerequisite: nil
        )
    }

    // MARK: - C210K

    private static func buildC210K() -> WorkoutPlan {
        var weeks = c25K.weeks
        weeks += [
            uniformWeek(10, repeatRunWalk(3, run: 600, walk: 120)),
            uniformWeek(11, [warmup(), run(900), walk(180), run(900), walk(180), cooldown()]),
            uniformWeek(12, [warmup(), run(2400), walk(300), run(600), cooldown()]),
            continuousRun(13, 3000),
            continuousRun(14, 3600),
        ]
        return WorkoutPlan(
            programId: idC210K,
            displayName: "Beginner to 10K",
            description: "14-week program to run 10K. Continues where Beginner to 5K ends.",
            weeks: weeks,
            prerequisite: "After completing Beginner to 5K"
        )
    }

    // MARK: - B210K

    private static func buildB210K() -> WorkoutPlan {
        let weeks: [[WorkoutDay]] = [
            uniformWeek(1, repeatRunWalk(3, run: 600, walk: 90)),
            uniformWeek(2, [warmup(), run(900), walk(120), run(900), cooldown()]),
            uniformWeek(3, [warmup(), run(1200), walk(120), run(900), cooldown()]),
            uniformWeek(4, [warmup(), run(1500), walk(120), run(1200), cooldown()]),
            uniformWeek(5, [warmup(), run(1800), walk(120), run(1200), cooldown()]),
            continuousRun(6, 3600),
        ]
        return WorkoutPlan(
            programId: idB210K,
            displayName: "Bridge to 10K",
            description: "6-week bridge for Beginner to 5K graduates not ready to jump straight to Beginner to 10K.",
            weeks: weeks,
            prerequisite: "After completing Beginner to 5K"
        )
    }

    // MARK: - One Hour Runner

    private static func buildOneHourRunner() -> WorkoutPlan {
        let runDurations = [1980, 2100, 2220, 2400, 2580, 2700, 2820, 3000, 3120, 3300, 3420, 3480, 3600]
        let weeks = runDurations.enumerated().map { i, secs in continuousRun(i + 1, secs) }
        return WorkoutPlan(
            programId: idOHR,
            displayName: "One Hour Runner",
            description: "13-week progression from 30 to 60 minutes of continuous running.",
            weeks: weeks,
            prerequisite: "After completing Bridge to 10K or Beginner to 5K"
        )
    }

    // MARK: - 5K Improver

    private static func buildFiveKImprover() -> WorkoutPlan {
        let weeks: [[WorkoutDay]] = [
            uniformWeek(1, repeatRunWalk(5, run: 180, walk: 90)),
            uniformWeek(2, repeatRunWalk(4, run: 300, walk: 120)),
            uniformWeek(3, repeatRunWalk(3, run: 420, walk: 120)),
            uniformWeek(4, [warmup(), run(600), walk(180), run(600), walk(180), run(300), cooldown()]),
            uniformWeek(5, [warmup(), run(900), walk(180), run(720), cooldown()]),
            uniformWeek(6, repeatRunWalk(2, run: 900, walk: 180)),
            uniformWeek(7, [warmup(), run(1200), walk(180), run(720), cooldown()]),
            continuousRun(8, 1800),
        ]
        return WorkoutPlan(
            programId: idFiveKI,
            displayName: "5K Improver",
            description: "8-week speed and stamina program for runners who can already complete 5K.",
            weeks: weeks,
            prerequisite: "For runners who can already complete 5K"
        )
    }

    // MARK: - Bridge to Half Marathon
    // 12 weeks for runners who can already run for 60 minutes (issue #55). Two shorter
    // continuous runs and one long run a week. The long run has a 1-minute walk after every
    // 9 minutes of running and builds to 2 hours in week 10, then tapers over weeks 11-12 so
    // a runner could race at the end. Weeks 4 and 8 are lighter. No long run is more than 10%
    // longer than the longest of the previous 30 days: single-run spikes beyond that went with
    // more overuse injuries in Frandsen et al., BJSM 2025.

    /// A long run of `minutes` in total: run 9 / walk 1 blocks, ending on a 5–14 minute run.
    private static func longRun(_ minutes: Int) -> [Interval] {
        let blocks = (minutes - 5) / 10
        var result = [warmup()]
        for _ in 0..<blocks { result += [run(540), walk(60)] }
        result += [run((minutes - blocks * 10) * 60), cooldown()]
        return result
    }

    private static func shortRun(_ minutes: Int) -> [Interval] {
        [warmup(), run(minutes * 60), cooldown()]
    }

    private static func buildBridgeToHalf() -> WorkoutPlan {
        // (day 1, day 2, long run) in minutes, excluding warm-up and cool-down.
        let schedule: [(Int, Int, Int)] = [
            (30, 30, 65), (30, 35, 70), (35, 35, 77),
            (30, 30, 60),   // lighter
            (35, 40, 84), (40, 40, 92), (40, 40, 100),
            (30, 30, 75),   // lighter
            (40, 45, 110),
            (40, 40, 120),  // longest
            (30, 35, 75),   // taper
            (30, 30, 60),   // taper
        ]
        let weeks = schedule.enumerated().map { i, minutes in
            [day(i + 1, 1, shortRun(minutes.0)), day(i + 1, 2, shortRun(minutes.1)), day(i + 1, 3, longRun(minutes.2))]
        }
        return WorkoutPlan(
            programId: idBHM,
            displayName: "Bridge to Half Marathon",
            description: "12-week bridge from a 60-minute run to a 2-hour long run, the base for a first half marathon.",
            weeks: weeks,
            prerequisite: "For runners who can run for 60 minutes"
        )
    }
}
