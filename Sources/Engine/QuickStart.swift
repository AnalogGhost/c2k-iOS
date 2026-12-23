import Foundation
import Observation
import WidgetKit

/// One tap to the run: from the Home Screen widget, Siri, Shortcuts, Spotlight or the Action
/// Button. Port of Android's QuickStart.
enum QuickStart {

    /// Where a quick start goes: back to a workout already running, else the next workout (which
    /// starts as the screen opens), else nowhere, leaving the runner on Home to pick a program.
    static func route(running: (programId: String, week: Int, day: Int)?, next: NextWorkout?) -> AppRoute? {
        if let running { return .workout(programId: running.programId, week: running.week, day: running.day) }
        if let next { return .workout(programId: next.programId, week: next.week, day: next.day) }
        return nil
    }

    static func snapshot(next: NextWorkout?, streakWeeks: Int) -> NextRunSnapshot {
        NextRunSnapshot(
            title: next?.displayName ?? String(localized: "widget_no_program"),
            detail: next.map { String(format: String(localized: "widget_detail"), $0.week, $0.day, $0.minutes) },
            streak: streakWeeks > 0
                ? String.localizedStringWithFormat(NSLocalizedString("home_streak", comment: ""), streakWeeks) : nil,
            action: String(localized: next == nil ? "widget_open" : "widget_start")
        )
    }

    /// Writes the widget's snapshot and reloads it, if anything changed. Returns whether it did.
    @discardableResult
    static func publish(_ snapshot: NextRunSnapshot, defaults: UserDefaults? = UserDefaults(suiteName: NextRunSnapshot.appGroup),
                        reload: () -> Void = { WidgetCenter.shared.reloadTimelines(ofKind: NextRunSnapshot.widgetKind) }) -> Bool {
        guard NextRunSnapshot.load(from: defaults) != snapshot else { return false }
        snapshot.save(to: defaults)
        reload()
        return true
    }
}

/// A quick start asked for by an App Intent or the widget's link, for Home to act on once it's
/// on screen; the intent can run before Home appears when it launches the app.
@Observable
@MainActor
final class QuickStartRequests {
    static let shared = QuickStartRequests()
    private(set) var pending = false

    func request() {
        pending = true
        note("request")
    }

    #if DEBUG
    /// What happened to quick starts in this process, for UI tests that can't otherwise see why
    /// a link didn't start a run (`--quick-start-trace`).
    private(set) var trace: [String] = []
    func note(_ event: String) { trace.append(event) }
    #else
    func note(_ event: String) {}
    #endif

    /// True once per request.
    func take() -> Bool {
        defer { pending = false }
        return pending
    }
}
