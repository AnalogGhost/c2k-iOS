import Foundation

/// What the Home Screen widget shows, written by the app into the shared App Group whenever the
/// runner's next workout could change. Its text is localized by the app, so the widget follows
/// the app's own language setting.
struct NextRunSnapshot: Codable, Equatable {
    /// The program's name, or "Pick a program to get started".
    var title: String
    /// "Week 4, Day 2 · 28 min"; nil without a next run.
    var detail: String?
    /// "3-week streak 🔥"; nil without a streak.
    var streak: String?
    /// "Start", or "Open" without a next run.
    var action: String

    static let appGroup = "group.com.hackerapps.c2k"
    static let defaultsKey = "next_run_snapshot"
    static let widgetKind = "NextRunWidget"

    static func load(from defaults: UserDefaults? = UserDefaults(suiteName: appGroup)) -> NextRunSnapshot? {
        guard let data = defaults?.data(forKey: defaultsKey) else { return nil }
        return try? JSONDecoder().decode(NextRunSnapshot.self, from: data)
    }

    func save(to defaults: UserDefaults? = UserDefaults(suiteName: NextRunSnapshot.appGroup)) {
        guard let data = try? JSONEncoder().encode(self) else { return }
        defaults?.set(data, forKey: Self.defaultsKey)
    }
}

/// The link the widget opens: the app starts the next run, or returns to the one running.
enum QuickStartLink {
    static let url = URL(string: "startingline://start-next-run")!

    static func matches(_ url: URL) -> Bool {
        url.scheme == Self.url.scheme && url.host == Self.url.host
    }
}
