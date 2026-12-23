import XCTest

/// App Store screenshot walkthrough, driven by `fastlane snapshot`
/// (`bundle exec fastlane screenshots`). Launches the app against a seeded
/// in-memory store (`--screenshot-seed`, see `CtoKApp`) and captures one shot
/// per key screen. Navigation is entirely by accessibility identifier so it
/// works in every localisation — it must, since snapshot runs it per language.
@MainActor
final class ScreenshotTests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        setupSnapshot(app)
        // Seeds deterministic history + settings (see CtoKApp / ScreenshotSeed); the store set
        // shows Settings with reminders and Apple Health on.
        app.launchArguments += ["--screenshot-seed", "--store-screenshots"]
    }

    func testScreenshots() {
        app.launch()
        // "Starting Line" is the same in every language (it's the brand, not a localized key).
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 30))
        XCTAssertTrue(marker("home-streak").waitForExistence(timeout: 5),
                      "Seeded history is missing — ScreenshotSeed did not populate the store")
        snapshot("01_home")

        // History and Settings are captured before the workout so History shows
        // only the seeded sessions (no incomplete run from the walkthrough).
        tap(app.buttons["nav-history"])
        waitForScreen("screen-history")
        snapshot("05_history")

        // The share image for the newest workout, which the seed gives a route to draw.
        let menu = app.buttons["session-menu"].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        for _ in 0..<8 where !menu.isHittable { app.swipeUp() }
        menu.tap()
        tap(app.buttons["session-share"])
        waitForScreen("share-card-sheet")
        XCTAssertTrue(app.buttons["share-card-share"].waitForExistence(timeout: 10))
        Thread.sleep(forTimeInterval: 1)       // let the rendered image replace the spinner
        snapshot("09_share")
        app.buttons["share-card-done"].tap()
        XCTAssertTrue(marker("screen-history").waitForExistence(timeout: 10))
        goBack()

        tap(app.buttons["nav-settings"])
        waitForScreen("screen-settings")
        snapshot("07_settings")
        goBack()

        // Program grid → preview sheet → active workout.
        tap(app.buttons["program-C25K"])
        XCTAssertTrue(app.buttons["day-3-3"].waitForExistence(timeout: 10))
        snapshot("02_program")

        tap(app.buttons["day-3-3"])            // week 3, day 3 — the next incomplete day
        XCTAssertTrue(app.buttons["start-workout"].waitForExistence(timeout: 10))
        snapshot("03_preview")

        app.buttons["start-workout"].tap()
        // Generous timeout: start() spins up the audio session + first TTS announce,
        // which can lag on a loaded CI machine before the active screen renders.
        XCTAssertTrue(app.buttons["workout-pause"].waitForExistence(timeout: 60))
        // The simulated GPS run (ScreenshotSeed.simulatesRun) needs a few fixes before the pace shows.
        XCTAssertTrue(app.staticTexts["workout-current-pace"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 8)       // let the distance and the pace settle
        snapshot("04_workout")

        // The same workout on the Lock Screen, as its Live Activity.
        XCUIDevice.shared.perform(NSSelectorFromString("pressLockButton"))
        Thread.sleep(forTimeInterval: 3)
        // iOS asks under the Live Activity whether to allow them, the first time and again later
        // ("Always Allow"); the answer sticks for every language after.
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        let allow = springboard.buttons.matching(NSPredicate(format: "label IN {'Allow', 'Always Allow'}")).firstMatch
        for _ in 0..<3 where allow.waitForExistence(timeout: 3) {
            allow.tap()
            Thread.sleep(forTimeInterval: 2)
        }
        XCTAssertFalse(allow.exists, "the Live Activities prompt is still showing")
        // Only the Live Activity: iOS's own notifications (on a freshly erased simulator, "Ready
        // for Apple Intelligence") are cleared, as a swipe left and Clear would.
        let notification = springboard.descendants(matching: .any)["NotificationShortLookView"].firstMatch
        for _ in 0..<3 where notification.exists {
            notification.swipeLeft()
            let clear = springboard.buttons["Clear"].firstMatch
            if clear.waitForExistence(timeout: 3) { clear.tap() }
            Thread.sleep(forTimeInterval: 1)
        }
        let lock = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        lock.name = "lock_screen"; lock.lifetime = .keepAlways
        add(lock)
        snapshot("10_lock_screen")
        // Unlock (the simulator has no passcode) and stop the workout, which ends its Live
        // Activity: left running, it would sit in the Dynamic Island of the widget shot.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        XCUIDevice.shared.press(.home)
        app.activate()
        let stop = app.buttons["workout-stop"]
        XCTAssertTrue(stop.waitForExistence(timeout: 10))
        stop.tap()
        let confirm = app.buttons["workout-stop-confirm"].firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 10))
    }

    /// The first-launch program picker, from a launch with no history and no program.
    func testProgramPickerScreenshot() {
        app.launchArguments += ["--seed-new-runner"]
        app.launch()
        let level = app.buttons["picker-level-none"]
        // Usually it opens by itself, as on a first launch. Across a long multi-language run the
        // simulator has kept a chosen program from an earlier test now and then; Home's "Help me
        // choose" opens the same picker, so the shot doesn't depend on that.
        if !level.waitForExistence(timeout: 10) {
            let help = app.buttons["home-help-me-choose"]
            XCTAssertTrue(help.waitForExistence(timeout: 10), "neither the picker nor Home appeared")
            help.tap()
        }
        XCTAssertTrue(level.waitForExistence(timeout: 10), "The picker is missing")
        snapshot("11_picker")
    }

    /// The Home Screen widget. The app writes the widget's content as it launches, then the
    /// widget is added to the Home Screen the first time; it stays there for every language
    /// after, showing that language's text.
    func testWidgetScreenshot() {
        app.launch()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 30))
        Thread.sleep(forTimeInterval: 2)       // the widget reloads after the app writes it
        // Twice: the first press leaves the app, the second goes to the first page, where the
        // widget is placed, so one already there is found rather than added again.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        XCUIDevice.shared.press(.home)
        let springboard = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        if !widget(on: springboard).waitForExistence(timeout: 5) {
            addWidget(on: springboard)
        }
        let placed = widget(on: springboard)
        XCTAssertTrue(placed.waitForExistence(timeout: 10), "the widget isn't on the Home Screen")
        // On the first page, with the Home Screen's own widgets and apps.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        XCTAssertTrue(placed.isHittable, "the widget isn't on the page being captured")
        Thread.sleep(forTimeInterval: 2)
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = "widget"; shot.lifetime = .keepAlways
        add(shot)
        snapshot("12_widget")
    }

    /// Home with the step-back suggestion, from a launch seeded with two early stops on the next
    /// workout. A separate launch so the main walkthrough's Home shot stays without the card.
    func testProgressionSuggestionScreenshot() {
        app.launchArguments += ["--seed-early-stops"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 30))
        XCTAssertTrue(marker("progression-suggestion").waitForExistence(timeout: 10),
                      "The step-back card is missing — --seed-early-stops did not seed two early stops")
        snapshot("08_progression")
    }

    // MARK: - Helpers

    private func widget(on springboard: XCUIApplication) -> XCUIElement {
        // The Home Screen lists a widget as an icon with the app's name whose value is "Widget".
        springboard.icons.matching(NSPredicate(format: "identifier == 'Starting Line' AND value == 'Widget'")).firstMatch
    }

    /// Adds the medium widget through the Home Screen's edit mode. The simulator's Home Screen
    /// is in English whatever language the app is shown in, so its controls are found by name.
    private func addWidget(on springboard: XCUIApplication) {
        // The first page (Home again, on the Home Screen): later pages hold the test runner's
        // icon, which mustn't be in the shot.
        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 1)
        springboard.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.55)).press(forDuration: 2)
        Thread.sleep(forTimeInterval: 1)
        let edit = springboard.buttons["Edit"]
        if edit.waitForExistence(timeout: 3) {
            edit.tap()
            Thread.sleep(forTimeInterval: 1)
            let add = springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget'")).firstMatch
            if add.waitForExistence(timeout: 3) { add.tap() }
        } else {
            springboard.buttons.matching(NSPredicate(format: "label == 'Add Widget' OR label == 'Add'")).firstMatch.tap()
        }
        Thread.sleep(forTimeInterval: 2)
        let search = springboard.searchFields.firstMatch
        XCTAssertTrue(search.waitForExistence(timeout: 5), "no widget search")
        search.tap()
        search.typeText("Starting Line")
        Thread.sleep(forTimeInterval: 2)
        springboard.cells.matching(NSPredicate(format: "label CONTAINS[c] 'Starting Line'")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        // The gallery opens on the small size; swipe once for the medium one.
        springboard.swipeLeft()
        Thread.sleep(forTimeInterval: 1)
        springboard.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'Add Widget'")).firstMatch.tap()
        Thread.sleep(forTimeInterval: 2)
        let done = springboard.buttons["Done"]
        if done.waitForExistence(timeout: 3) { done.tap() } else { XCUIDevice.shared.press(.home) }
        Thread.sleep(forTimeInterval: 1)
    }

    /// An element carrying `.accessibilityIdentifier(id)`, of whatever type.
    private func marker(_ id: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: id).firstMatch
    }

    private func waitForScreen(_ id: String, timeout: TimeInterval = 10) {
        XCTAssertTrue(marker(id).waitForExistence(timeout: timeout), "\(id) never appeared")
    }

    private func tap(_ element: XCUIElement, timeout: TimeInterval = 15) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "\(element) never appeared")
        if !element.isHittable { app.swipeUp() }
        element.tap()
    }

    /// Taps the leading (back) button of whatever nav bar is showing and waits for Home.
    private func goBack() {
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 10))
    }
}
