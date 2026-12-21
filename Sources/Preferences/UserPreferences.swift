import Foundation
import Observation

@Observable
final class UserPreferences {
    private let defaults = UserDefaults.standard

    var ttsEnabled: Bool = (UserDefaults.standard.object(forKey: "tts_enabled") as? Bool) ?? true {
        didSet { defaults.set(ttsEnabled, forKey: "tts_enabled") }
    }

    var gpsEnabled: Bool = (UserDefaults.standard.object(forKey: "gps_enabled") as? Bool) ?? true {
        didSet { defaults.set(gpsEnabled, forKey: "gps_enabled") }
    }

    var countdownWarnings: Bool = (UserDefaults.standard.object(forKey: "countdown_warnings") as? Bool) ?? true {
        didSet { defaults.set(countdownWarnings, forKey: "countdown_warnings") }
    }

    var keepScreenOn: Bool = (UserDefaults.standard.object(forKey: "keep_screen_on") as? Bool) ?? true {
        didSet { defaults.set(keepScreenOn, forKey: "keep_screen_on") }
    }

    var vibrationEnabled: Bool = (UserDefaults.standard.object(forKey: "vibration_enabled") as? Bool) ?? false {
        didSet { defaults.set(vibrationEnabled, forKey: "vibration_enabled") }
    }

    // Also post a notification at each interval change so a paired Apple Watch taps the wrist.
    var smartwatchCues: Bool = (UserDefaults.standard.object(forKey: "smartwatch_cues") as? Bool) ?? false {
        didSet { defaults.set(smartwatchCues, forKey: "smartwatch_cues") }
    }

    var vibrationStrength: VibrationStrength = {
        let raw = UserDefaults.standard.string(forKey: "vibration_strength") ?? VibrationStrength.medium.rawValue
        return VibrationStrength(rawValue: raw) ?? .medium
    }() {
        didSet { defaults.set(vibrationStrength.rawValue, forKey: "vibration_strength") }
    }

    var ttsSpeechRate: Float = {
        let v = UserDefaults.standard.float(forKey: "tts_speech_rate")
        return v == 0 ? 1.0 : v
    }() {
        didSet { defaults.set(ttsSpeechRate, forKey: "tts_speech_rate") }
    }

    var lastProgramId: String? = UserDefaults.standard.string(forKey: "last_program_id") {
        didSet { defaults.set(lastProgramId, forKey: "last_program_id") }
    }

    /// The runner's saved custom workouts, newest first.
    var customWorkouts: [CustomWorkout] = UserPreferences.decodeCustomWorkouts(
        UserDefaults.standard.stringArray(forKey: "custom_workouts")
    ) {
        didSet { defaults.set(customWorkouts.map(\.id), forKey: "custom_workouts") }
    }

    static let maxCustomWorkouts = 20

    /// Saves `workout` to the top of the list, moving it up if it's already there.
    func saveCustomWorkout(_ workout: CustomWorkout) {
        customWorkouts = Array(([workout] + customWorkouts.filter { $0 != workout }).prefix(Self.maxCustomWorkouts))
    }

    func deleteCustomWorkout(_ workout: CustomWorkout) {
        customWorkouts.removeAll { $0 == workout }
    }

    static func decodeCustomWorkouts(_ stored: [String]?) -> [CustomWorkout] {
        var seen = Set<CustomWorkout>()
        return (stored ?? []).compactMap(CustomWorkout.parse).filter { seen.insert($0).inserted }
    }

    var ttsVolume: Float = {
        (UserDefaults.standard.object(forKey: "tts_volume") as? Float) ?? 1.0
    }() {
        didSet { defaults.set(ttsVolume, forKey: "tts_volume") }
    }

    var countdownWarning1: Int = {
        let v = UserDefaults.standard.object(forKey: "countdown_warning_1") as? Int
        return v ?? 10
    }() {
        didSet { defaults.set(countdownWarning1, forKey: "countdown_warning_1") }
    }

    var countdownWarning2: Int = {
        let v = UserDefaults.standard.object(forKey: "countdown_warning_2") as? Int
        return v ?? 5
    }() {
        didSet { defaults.set(countdownWarning2, forKey: "countdown_warning_2") }
    }

    var cueStyle: CueStyle = CueStyle.fromStored(UserDefaults.standard.string(forKey: "cue_style")) {
        didSet { defaults.set(cueStyle.rawValue, forKey: "cue_style") }
    }

    var countdownWarning2Enabled: Bool = (UserDefaults.standard.object(forKey: "countdown_warning_2_enabled") as? Bool) ?? true {
        didSet { defaults.set(countdownWarning2Enabled, forKey: "countdown_warning_2_enabled") }
    }

    var midIntervalCues: Bool = (UserDefaults.standard.object(forKey: "mid_interval_cues") as? Bool) ?? true {
        didSet { defaults.set(midIntervalCues, forKey: "mid_interval_cues") }
    }

    var periodicTimeCues: Bool = (UserDefaults.standard.object(forKey: "periodic_time_cues") as? Bool) ?? false {
        didSet { defaults.set(periodicTimeCues, forKey: "periodic_time_cues") }
    }

    var periodicTimeCueInterval: Int = {
        let v = UserDefaults.standard.object(forKey: "periodic_time_cue_interval") as? Int
        return v ?? 30
    }() {
        didSet { defaults.set(periodicTimeCueInterval, forKey: "periodic_time_cue_interval") }
    }

    var distanceCues: Bool = (UserDefaults.standard.object(forKey: "distance_cues") as? Bool) ?? false {
        didSet { defaults.set(distanceCues, forKey: "distance_cues") }
    }

    /// Distance between spoken distance-and-pace updates, in metres: one of `distanceCueSplits`.
    var distanceCueSplitMeters: Int = {
        let v = UserDefaults.standard.object(forKey: "distance_cue_split_meters") as? Int
        return v.flatMap { distanceCueSplits.contains($0) ? $0 : nil } ?? 1000
    }() {
        didSet { defaults.set(distanceCueSplitMeters, forKey: "distance_cue_split_meters") }
    }

    var treadmillMode: Bool = (UserDefaults.standard.object(forKey: "treadmill_mode") as? Bool) ?? false {
        didSet { defaults.set(treadmillMode, forKey: "treadmill_mode") }
    }

    // 1.2.20 had a single "skip_warmup_cooldown" switch; it seeds both of these until the user
    // changes one, so anyone who had it on keeps skipping both.
    var skipWarmup: Bool = (UserDefaults.standard.object(forKey: "skip_warmup") as? Bool)
        ?? (UserDefaults.standard.object(forKey: "skip_warmup_cooldown") as? Bool) ?? false {
        didSet { defaults.set(skipWarmup, forKey: "skip_warmup") }
    }

    var skipCooldown: Bool = (UserDefaults.standard.object(forKey: "skip_cooldown") as? Bool)
        ?? (UserDefaults.standard.object(forKey: "skip_warmup_cooldown") as? Bool) ?? false {
        didSet { defaults.set(skipCooldown, forKey: "skip_cooldown") }
    }

    // "programId|week|sinceMillis", set when the runner accepts a suggestion to repeat a week —
    // the same format Android stores.
    var repeatedWeek: RepeatedWeek? = UserPreferences.parseRepeatedWeek(UserDefaults.standard.string(forKey: "repeated_week")) {
        didSet {
            if let r = repeatedWeek {
                defaults.set("\(r.programId)|\(r.week)|\(Int64(r.since.timeIntervalSince1970 * 1000))", forKey: "repeated_week")
            } else {
                defaults.removeObject(forKey: "repeated_week")
            }
        }
    }

    // When the runner last tapped "Not now" on a step-back suggestion, in epoch millis like Android.
    var progressionDismissedAt: Date? = (UserDefaults.standard.object(forKey: "progression_dismissed_at") as? Int64)
        .map { Date(timeIntervalSince1970: Double($0) / 1000) } {
        didSet {
            if let d = progressionDismissedAt {
                defaults.set(Int64(d.timeIntervalSince1970 * 1000), forKey: "progression_dismissed_at")
            } else {
                defaults.removeObject(forKey: "progression_dismissed_at")
            }
        }
    }

    // Run when a program's progress is reset, so a repeated week doesn't outlive the history it
    // was based on.
    func clearProgression() {
        repeatedWeek = nil
        progressionDismissedAt = nil
    }

    static func parseRepeatedWeek(_ stored: String?) -> RepeatedWeek? {
        guard let parts = stored?.split(separator: "|", omittingEmptySubsequences: false), parts.count == 3,
              let week = Int(parts[1]), let millis = Int64(parts[2]) else { return nil }
        return RepeatedWeek(programId: String(parts[0]), week: week,
                            since: Date(timeIntervalSince1970: Double(millis) / 1000))
    }

    var weightKg: Double? = UserDefaults.standard.object(forKey: "weight_kg") as? Double {
        didSet { defaults.set(weightKg, forKey: "weight_kg") }
    }

    var weightUnit: WeightUnit = {
        let raw = UserDefaults.standard.string(forKey: "weight_unit") ?? WeightUnit.kg.rawValue
        return WeightUnit(rawValue: raw) ?? .kg
    }() {
        didSet { defaults.set(weightUnit.rawValue, forKey: "weight_unit") }
    }

    // Set once SessionRepository.recomputeSessionDistances() has repaired distances inflated
    // by faulty GPS data recorded before the implied-speed filter existed (issue #30), so the
    // one-time repair pass runs at most once per install.
    var gpsDistancesRecomputed: Bool = (UserDefaults.standard.object(forKey: "gps_distances_recomputed") as? Bool) ?? false {
        didSet { defaults.set(gpsDistancesRecomputed, forKey: "gps_distances_recomputed") }
    }

    var remindersEnabled: Bool = (UserDefaults.standard.object(forKey: "reminders_enabled") as? Bool) ?? false {
        didSet { defaults.set(remindersEnabled, forKey: "reminders_enabled") }
    }

    /// Calendar weekdays to remind on, 1 = Sunday … 7 = Saturday. Empty when the runner unpicks every day.
    var reminderWeekdays: Set<Int> = RunReminders.decodeWeekdays(UserDefaults.standard.array(forKey: "reminder_weekdays") as? [Int]) {
        didSet { defaults.set(reminderWeekdays.sorted(), forKey: "reminder_weekdays") }
    }

    /// Minutes after local midnight.
    var reminderMinuteOfDay: Int = {
        let v = UserDefaults.standard.object(forKey: "reminder_minute_of_day") as? Int
        return v.flatMap { (0..<(24 * 60)).contains($0) ? $0 : nil } ?? RunReminders.defaultMinuteOfDay
    }() {
        didSet { defaults.set(reminderMinuteOfDay, forKey: "reminder_minute_of_day") }
    }

    /// Set once the first-launch program picker has been answered or skipped.
    var programPickerDone: Bool = (UserDefaults.standard.object(forKey: "program_picker_done") as? Bool) ?? false {
        didSet { defaults.set(programPickerDone, forKey: "program_picker_done") }
    }

    /// Save each finished run to Apple Health.
    var healthEnabled: Bool = (UserDefaults.standard.object(forKey: "health_enabled") as? Bool) ?? false {
        didSet { defaults.set(healthEnabled, forKey: "health_enabled") }
    }

    // Round-trips through the AppleLanguages override, which iOS reads at launch — so a
    // change only takes effect after the app restarts.
    var appLanguage: AppLanguage = LanguageController.current() {
        didSet { LanguageController.apply(appLanguage) }
    }
}
