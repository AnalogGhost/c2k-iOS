#if DEBUG
import Foundation
import SwiftData

/// Deterministic data for `fastlane snapshot`. Only ever runs when the app is
/// launched with `--screenshot-seed` against an in-memory store (see `CtoKApp`),
/// so it can never touch a real user's data.
enum ScreenshotSeed {

    /// Settings that make the walkthrough deterministic. Must be applied *before*
    /// `UserPreferences()` is constructed — that type snapshots `UserDefaults` once
    /// at init, and NSArgumentDomain string values don't coerce to `Bool`.
    static func applyDefaults() {
        let d = UserDefaults.standard
        d.set(true, forKey: "treadmill_mode")    // no GPS prompt, no "Acquiring GPS…"
        d.set(false, forKey: "gps_enabled")
        d.set(true, forKey: "countdown_warnings")
        d.set(70.0, forKey: "weight_kg")         // History shows a calorie total
        d.set("C25K", forKey: "last_program_id") // Home shows the "continue" shortcut
        // Simulator defaults outlive a launch, so put back every setting a walkthrough or UI test
        // may have changed: each launch starts from the same state.
        for key in ["cue_style", "countdown_warning_2_enabled", "skip_warmup", "skip_cooldown",
                    "skip_warmup_cooldown", "smartwatch_cues", "vibration_enabled",
                    "repeated_week", "progression_dismissed_at", "tts_enabled", "week3_celebrated",
                    "reminders_enabled", "reminder_weekdays", "reminder_minute_of_day", "program_picker_done", "health_enabled"] {
            d.removeObject(forKey: key)
        }
        if CommandLine.arguments.contains("--seed-new-runner") { d.removeObject(forKey: "last_program_id") }
        // `--store-screenshots`: the store walkthrough shows Settings with reminders and
        // Apple Health switched on (see `showsHealthAsAllowed`).
        if storeScreenshots {
            d.set(true, forKey: "reminders_enabled")
            d.set(true, forKey: "health_enabled")
            // GPS on, fed by the simulated run below, so the workout shot shows distance and pace.
            d.set(false, forKey: "treadmill_mode")
            d.set(true, forKey: "gps_enabled")
            // Open on a run interval, as Android's store shots do: a jogging pace on a warm-up
            // walk would look wrong.
            d.set(true, forKey: "skip_warmup")
        }
    }

    static var storeScreenshots: Bool { CommandLine.arguments.contains("--store-screenshots") }

    /// The store workout shot is a GPS run: `LocationTracker` feeds itself a steady jog instead of
    /// asking Core Location, so no permission prompt appears and the pace is the same every time.
    static var simulatesRun: Bool { storeScreenshots }

    /// The store screenshots show Apple Health switched on without a simulator that has been
    /// through Health's permission sheet, so Settings doesn't warn that access is off.
    static var showsHealthAsAllowed: Bool { storeScreenshots }

    /// A loop round a park for the newest workout, so the share image has a route to draw.
    private static func seedRoute(sessionId: UUID, started: Date, context: ModelContext) {
        let centre = (lat: 51.5045, lon: -0.1520)   // an approximate park centre, nothing real recorded
        for i in 0...360 {
            let t = Double(i) / 360 * 2 * .pi
            // An uneven loop, more like a real route than a circle.
            let r = 0.0042 + 0.0009 * sin(3 * t) + 0.0005 * cos(5 * t)
            let lat = centre.lat + r * sin(t)
            let lon = centre.lon + 1.6 * r * cos(t)
            let update = LocationUpdate(latitude: lat, longitude: lon, altitudeMeters: nil, speedMps: 2.2,
                                        timestamp: started.addingTimeInterval(Double(i) * 5))
            context.insert(RoutePoint(sessionId: sessionId, update: update))
        }
    }

    /// Three weeks of Couch to 5K history so the home streak, recent list, program
    /// grid, and history stats all fill in.
    static func seedHistory(context: ModelContext) {
        try? context.delete(model: RoutePoint.self)
        try? context.delete(model: WorkoutSession.self)
        // `--seed-new-runner`: no history and no program, as on first launch (UI tests).
        if CommandLine.arguments.contains("--seed-new-runner") { return }

        let programId = Programs.idC25K
        let calendar = Calendar.current
        let now = Date()

        // (programWeek, day, minutes, kilometres)
        let sessions: [(week: Int, day: Int, minutes: Int, km: Double)] = [
            (1, 1, 21, 2.6), (1, 2, 22, 2.7), (1, 3, 20, 2.5),
            (2, 1, 24, 3.0), (2, 2, 25, 3.1), (2, 3, 26, 3.2),
            (3, 1, 28, 3.6), (3, 2, 30, 3.9),
        ]

        for (index, entry) in sessions.enumerated() {
            // Newest ~2 days ago, then one every 3 days going back.
            let daysAgo = 2 + (sessions.count - 1 - index) * 3
            let started = calendar.date(byAdding: .day, value: -daysAgo, to: now) ?? now

            let session = WorkoutSession(programId: programId, week: entry.week, day: entry.day)
            session.startedAt = started
            session.completedAt = started.addingTimeInterval(Double(entry.minutes) * 60)
            session.durationSeconds = entry.minutes * 60
            session.distanceMeters = entry.km * 1000
            session.completed = true
            context.insert(session)
            if index == sessions.count - 1 { seedRoute(sessionId: session.id, started: started, context: context) }
        }

        // `--seed-early-stops`: two early stops on the next workout (week 3 day 3), so Home shows
        // the step-back suggestion (UI tests).
        if CommandLine.arguments.contains("--seed-early-stops") {
            for hoursAgo in [30.0, 6.0] {
                let stopped = WorkoutSession(programId: programId, week: 3, day: 3)
                stopped.startedAt = now.addingTimeInterval(-hoursAgo * 3600)
                stopped.durationSeconds = 10 * 60
                stopped.completed = false
                // Stopped by the runner, as the app records it; a nil completedAt would be a run
                // the app was closed during, which the advisor doesn't count.
                stopped.completedAt = stopped.startedAt.addingTimeInterval(10 * 60)
                context.insert(stopped)
            }
        }

        // `--seed-finished-program`: the rest of Couch to 5K done this morning, so Home shows the
        // finished-program card (UI tests).
        if CommandLine.arguments.contains("--seed-finished-program") {
            let done = Set(sessions.map { "\($0.week)-\($0.day)" })
            for day in Programs.c25K.weeks.joined() where !done.contains("\(day.week)-\(day.day)") {
                let session = WorkoutSession(programId: programId, week: day.week, day: day.day)
                session.startedAt = now.addingTimeInterval(-3 * 3600)
                session.durationSeconds = day.totalDurationSeconds
                session.completed = true
                session.completedAt = session.startedAt.addingTimeInterval(Double(day.totalDurationSeconds))
                context.insert(session)
            }
        }

        do {
            try context.save()
        } catch {
            NSLog("ScreenshotSeed: save failed: \(error)")
        }
    }
}
#endif
