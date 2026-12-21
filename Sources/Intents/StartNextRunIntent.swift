import AppIntents

/// "Start my run": opens the app on the runner's next workout, or the one already running.
/// Offered to Siri, Shortcuts, Spotlight and the Action Button through `StartingLineShortcuts`.
struct StartNextRunIntent: AppIntent {
    static let title: LocalizedStringResource = "intent_start_next_run"
    static let description = IntentDescription("intent_start_next_run_description")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        QuickStartRequests.shared.request()
        return .result()
    }
}

struct StartingLineShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: StartNextRunIntent(),
            phrases: [
                "Start my run in \(.applicationName)",
                "Start my next run in \(.applicationName)",
                "Start a run with \(.applicationName)",
            ],
            shortTitle: "shortcut_next_run_short",
            systemImageName: "figure.run"
        )
    }
}
