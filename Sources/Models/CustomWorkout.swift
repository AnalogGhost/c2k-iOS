import Foundation

/// A run/walk workout the runner builds themselves (issue #54): warm-up on or off, run X, walk Y,
/// repeated N times, cool-down on or off. Matches the Android app's CustomWorkout.kt.
///
/// The whole pattern is encoded in its `id`, which is saved as the session's program id. History,
/// streaks, summaries, GPX and backups then work unchanged, a past workout still shows what was
/// run after the pattern is deleted, and an older app version reading a backup skips these
/// sessions like any program it doesn't know. Each one runs as week 1, day 1 of a one-day plan.
struct CustomWorkout: Hashable {
    let runSeconds: Int
    let walkSeconds: Int
    let repeats: Int
    var warmup = true
    var cooldown = true

    static let prefix = "CUSTOM_"
    static let warmupSeconds = 300

    /// Run lengths the editor steps through, in seconds: 15 seconds to an hour.
    static let runSteps = [
        15, 30, 45, 60, 90, 120, 150, 180, 240, 300, 360, 420, 480, 540, 600,
        720, 900, 1200, 1500, 1800, 2400, 2700, 3000, 3600,
    ]

    /// Walk lengths, in seconds. 0 means no walk: one continuous run, so repeats is 1.
    static let walkSteps = [0, 15, 30, 45, 60, 90, 120, 150, 180, 240, 300, 360, 480, 600]

    static let repeatRange = 1...30

    /// A first pattern for the editor: Beginner to 5K's week 1.
    static let standard = CustomWorkout(runSeconds: 60, walkSeconds: 90, repeats: 8)!

    /// Nil unless every value is one the editor can produce.
    init?(runSeconds: Int, walkSeconds: Int, repeats: Int, warmup: Bool = true, cooldown: Bool = true) {
        guard (Self.runSteps.first!...Self.runSteps.last!).contains(runSeconds),
              (Self.walkSteps.first!...Self.walkSteps.last!).contains(walkSeconds),
              Self.repeatRange.contains(repeats),
              walkSeconds > 0 || repeats == 1 else { return nil }
        self.runSeconds = runSeconds
        self.walkSeconds = walkSeconds
        self.repeats = repeats
        self.warmup = warmup
        self.cooldown = cooldown
    }

    var id: String {
        "\(Self.prefix)\(runSeconds)_\(walkSeconds)_\(repeats)_\(warmup ? 1 : 0)\(cooldown ? 1 : 0)"
    }

    var intervals: [Interval] {
        var result: [Interval] = []
        if warmup { result.append(Interval(type: .warmup, durationSeconds: Self.warmupSeconds)) }
        for _ in 0..<repeats {
            result.append(Interval(type: .run, durationSeconds: runSeconds))
            if walkSeconds > 0 { result.append(Interval(type: .walk, durationSeconds: walkSeconds)) }
        }
        if cooldown { result.append(Interval(type: .cooldown, durationSeconds: Self.warmupSeconds)) }
        return result
    }

    var totalSeconds: Int { intervals.reduce(0) { $0 + $1.durationSeconds } }

    /// English name, for places with no translated strings (CSV, GPX).
    var englishName: String {
        walkSeconds == 0
            ? "Run \(Self.clock(runSeconds))"
            : "Run \(Self.clock(runSeconds)), walk \(Self.clock(walkSeconds)) × \(repeats)"
    }

    var localizedName: String {
        walkSeconds == 0
            ? String(format: String(localized: "custom_workout_name_continuous"), Self.clock(runSeconds))
            : String(format: String(localized: "custom_workout_name"),
                     Self.clock(runSeconds), Self.clock(walkSeconds), repeats)
    }

    var plan: WorkoutPlan {
        WorkoutPlan(programId: id, displayName: englishName, description: "",
                    weeks: [[WorkoutDay(week: 1, day: 1, intervals: intervals)]], prerequisite: nil)
    }

    func with(runSeconds: Int? = nil, walkSeconds: Int? = nil, repeats: Int? = nil,
              warmup: Bool? = nil, cooldown: Bool? = nil) -> CustomWorkout {
        CustomWorkout(runSeconds: runSeconds ?? self.runSeconds, walkSeconds: walkSeconds ?? self.walkSeconds,
                      repeats: repeats ?? self.repeats, warmup: warmup ?? self.warmup,
                      cooldown: cooldown ?? self.cooldown) ?? self
    }

    static func isCustom(_ programId: String) -> Bool { programId.hasPrefix(prefix) }

    /// The pattern a program id encodes, or nil if it isn't a valid custom workout id.
    static func parse(_ programId: String) -> CustomWorkout? {
        guard isCustom(programId) else { return nil }
        let parts = programId.dropFirst(prefix.count).split(separator: "_", omittingEmptySubsequences: false)
        guard parts.count == 4, parts[3].count == 2, parts[3].allSatisfy({ $0 == "0" || $0 == "1" }),
              let run = Int(parts[0]), let walk = Int(parts[1]), let repeats = Int(parts[2]) else { return nil }
        return CustomWorkout(runSeconds: run, walkSeconds: walk, repeats: repeats,
                             warmup: parts[3].first == "1", cooldown: parts[3].last == "1")
    }

    /// "1:30", "10:00", "1:00:00".
    static func clock(_ seconds: Int) -> String {
        let h = seconds / 3600, m = seconds % 3600 / 60, s = seconds % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, s) : String(format: "%d:%02d", m, s)
    }

    /// The step after or before `value` in `steps`, staying at the ends.
    static func step(_ steps: [Int], from value: Int, up: Bool) -> Int {
        let i = steps.firstIndex { $0 >= value } ?? steps.count - 1
        if up { return steps[i] > value ? steps[i] : steps[min(i + 1, steps.count - 1)] }
        return steps[max(i - 1, 0)]
    }
}
