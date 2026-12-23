import XCTest

/// Functional UI tests for the screens the Android-parity features touch. Runs against the same
/// seeded in-memory store as the screenshot walkthrough (`--screenshot-seed`, see ScreenshotSeed),
/// in English unless a test says otherwise, and finds controls by accessibility identifier.
@MainActor
final class FeatureUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUpWithError() throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments += ["--screenshot-seed", "-AppleLanguages", "(en)", "-AppleLocale", "en_US"]
    }

    private func launch(_ extra: [String] = []) {
        app.launchArguments += extra
        app.launch()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 30))
    }

    private func element(_ id: String) -> XCUIElement {
        app.descendants(matching: .any)[id].firstMatch
    }

    private func open(_ navButton: String, screen: String) {
        app.buttons[navButton].tap()
        XCTAssertTrue(element(screen).waitForExistence(timeout: 10), "\(screen) didn't open")
    }

    /// Scrolls until `target` is in the top two-thirds of the screen, clear of the bottom edge,
    /// where a tap on a small button can miss.
    private func scrollToMiddle(_ target: XCUIElement, maxSwipes: Int = 10) {
        var swipes = 0
        while (!target.isHittable || target.frame.maxY > app.frame.height * 0.66) && swipes < maxSwipes {
            app.swipeUp(velocity: .slow)
            swipes += 1
        }
    }

    /// The whole screen, system prompts included, kept with the result: CI's iOS can differ from
    /// the one these tests are written on, and the app's own hierarchy can't show a system prompt.
    private func attachScreen(_ name: String) {
        let shot = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        shot.name = name; shot.lifetime = .keepAlways
        add(shot)
    }

    private func scrollTo(_ target: XCUIElement, maxSwipes: Int = 8) {
        var swipes = 0
        while !target.isHittable && swipes < maxSwipes {
            app.swipeUp()
            swipes += 1
        }
    }

    // MARK: - Settings

    func testExportingABackupOpensTheSaveDialog() {
        launch()
        open("nav-settings", screen: "screen-settings")

        let export = app.buttons["settings-export-backup"]
        scrollTo(export)
        XCTAssertTrue(export.isHittable)
        XCTAssertTrue(app.buttons["settings-import-backup"].exists)
        let settings = XCTAttachment(screenshot: app.screenshot())
        settings.name = "backup-settings"; settings.lifetime = .keepAlways
        add(settings)

        export.tap()
        // The system save dialog, offering the dated file name.
        let fileName = app.descendants(matching: .any)
            .matching(NSPredicate(format: "value BEGINSWITH 'c2k-backup-' OR label BEGINSWITH 'c2k-backup-'")).firstMatch
        let shown = fileName.waitForExistence(timeout: 10)
        let dialog = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        dialog.name = "backup-save-dialog"; dialog.lifetime = .keepAlways
        add(dialog)
        XCTAssertTrue(shown, "the save dialog should offer the backup's file name")
    }

    func testSettingsHasARateRow() {
        launch()
        open("nav-settings", screen: "screen-settings")
        let rate = element("settings-rate")
        scrollTo(rate, maxSwipes: 12)
        XCTAssertTrue(rate.isHittable)
        XCTAssertTrue(rate.label.contains("Rate Starting Line"))
    }

    func testChoosingTonesSwapsTheVoiceControlsForTestTones() {
        launch()
        open("nav-settings", screen: "screen-settings")

        let testVoice = app.buttons["settings-test-voice"]
        scrollTo(testVoice)
        XCTAssertTrue(testVoice.exists)

        let cueStyle = app.buttons["settings-cue-style"]
        app.swipeDown(); app.swipeDown()
        scrollTo(cueStyle)
        cueStyle.tap()
        app.buttons["Tones"].firstMatch.tap()

        let testTones = app.buttons["settings-test-tones"]
        scrollTo(testTones)
        XCTAssertTrue(testTones.waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["settings-test-voice"].exists)
        XCTAssertFalse(app.switches["Mid-run encouragement"].exists)
        XCTAssertTrue(app.staticTexts["Tone volume"].exists)
    }

    func testTurningOffTheSecondWarningHidesItsSlider() {
        launch()
        open("nav-settings", screen: "screen-settings")

        let slider = app.sliders["Second warning"]
        scrollTo(slider)
        XCTAssertTrue(slider.exists)

        let toggle = app.switches["Second warning"]
        toggle.switches.firstMatch.tap()
        XCTAssertFalse(slider.waitForExistence(timeout: 2))
        XCTAssertEqual(toggle.value as? String, "0")
    }

    func testSkipWarmupAndCooldownAreSeparateSwitches() {
        launch()
        open("nav-settings", screen: "screen-settings")

        // The warm-up switch carries its caption in its label too.
        let warmup = app.switches.matching(NSPredicate(format: "label BEGINSWITH 'Skip warm-up'")).firstMatch
        // Mid-screen, so the cool-down switch below it is on screen too.
        scrollToMiddle(warmup, maxSwipes: 15)
        XCTAssertTrue(warmup.exists)
        XCTAssertTrue(app.switches["Skip cool-down"].exists)
        warmup.switches.firstMatch.tap()
        XCTAssertEqual(warmup.value as? String, "1")
        XCTAssertEqual(app.switches["Skip cool-down"].value as? String, "0")
    }

    // MARK: - Run reminders

    func testTurningOnRemindersShowsTheDaysAndTime() {
        launch()
        open("nav-settings", screen: "screen-settings")

        let toggle = app.switches["settings-reminders"]
        XCTAssertTrue(toggle.waitForExistence(timeout: 5))
        toggle.switches.firstMatch.tap()
        // The first time, iOS asks for notification permission.
        let allow = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Allow"]
        if allow.waitForExistence(timeout: 5) { allow.tap() }

        let monday = element("reminder-day-2")
        XCTAssertTrue(monday.waitForExistence(timeout: 5), "the weekday buttons should appear")
        XCTAssertTrue(element("settings-reminder-time").exists)
        XCTAssertEqual(toggle.value as? String, "1")
        // Monday, Wednesday and Friday to start with.
        XCTAssertTrue(monday.isSelected)
        XCTAssertFalse(element("reminder-day-3").isSelected)
        monday.tap()
        XCTAssertFalse(monday.isSelected)

        toggle.switches.firstMatch.tap()
        XCTAssertFalse(monday.waitForExistence(timeout: 2))
    }

    // MARK: - Program picker

    private func launchNewRunner() {
        app.launchArguments += ["--seed-new-runner"]
        app.launch()
    }

    func testANewRunnerIsAskedAndTakenToTheirProgram() {
        launchNewRunner()

        let halfHour = app.buttons["picker-level-half-hour"]
        XCTAssertTrue(halfHour.waitForExistence(timeout: 30), "a new runner should see the picker")
        halfHour.tap()
        app.buttons["picker-goal-longer"].tap()
        XCTAssertTrue(element("picker-result-OHR").waitForExistence(timeout: 5))
        app.buttons["picker-choose"].tap()

        XCTAssertTrue(app.navigationBars["One Hour Runner"].waitForExistence(timeout: 10))
        // Back goes home, not to the picker.
        app.navigationBars.buttons.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["picker-level-none"].exists)
    }

    func testSkippingThePickerShowsEveryProgram() {
        launchNewRunner()

        let skip = app.buttons["picker-skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 30))
        skip.tap()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["picker-level-none"].exists)
    }

    func testHelpMeChooseOpensThePickerAndBackReturnsToTheQuestion() {
        launch()
        // An existing runner isn't shown the picker on launch.
        XCTAssertFalse(app.buttons["picker-level-none"].exists)

        let help = app.buttons["home-help-me-choose"]
        scrollTo(help)
        help.tap()
        let none = app.buttons["picker-level-none"]
        XCTAssertTrue(none.waitForExistence(timeout: 5))
        none.tap()
        XCTAssertTrue(element("picker-result-PRE_C25K").waitForExistence(timeout: 5))
        XCTAssertTrue(element("picker-result-PRE_C25K").label.contains("5K Starter"))
        app.buttons["picker-back"].tap()
        XCTAssertTrue(none.waitForExistence(timeout: 5))
    }

    // MARK: - Finished program

    func testAFinishedProgramSuggestsWhatsNextAndOpensIt() {
        launch(["--seed-finished-program"])

        XCTAssertTrue(element("home-finished-program").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You finished Beginner to 5K!"].exists)
        XCTAssertFalse(element("home-continue-dismiss").exists, "nothing left to continue")
        app.buttons["home-finished-next-B210K"].tap()
        XCTAssertTrue(app.navigationBars["Bridge to 10K"].waitForExistence(timeout: 10))
    }

    func testHidingTheFinishedCardRemovesIt() {
        launch(["--seed-finished-program"])

        let dismiss = app.buttons["home-finished-dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 10))
        dismiss.tap()
        XCTAssertFalse(element("home-finished-program").waitForExistence(timeout: 2))
    }

    // MARK: - Quick start

    /// Opens the widget's link. iOS 18 can ask "Open in Starting Line?" first; that prompt belongs
    /// to SpringBoard, not the app, so answer it when it appears.
    /// Returns whether the run started. `--fast-workout` runs a whole workout in seconds, so it
    /// looks for the workout and the prompt together rather than waiting on either.
    private func openQuickStartLink(viaSystem: Bool = true) -> Bool {
        let link = URL(string: "startingline://start-next-run")!
        // Through the system, as the widget's tap is: on iOS 18 `app.open` relaunches the app
        // without handing it the link.
        if viaSystem { XCUIDevice.shared.system.open(link) } else { app.open(link) }
        let open = XCUIApplication(bundleIdentifier: "com.apple.springboard").buttons["Open"]
        let pause = app.buttons["workout-pause"]
        let deadline = Date().addingTimeInterval(15)
        while Date() < deadline {
            if pause.exists { return true }
            if open.exists { open.tap() }
            Thread.sleep(forTimeInterval: 0.2)
        }
        attachScreen("after-quick-start-link")
        let trace = app.staticTexts["debug-quick-start-trace"]
        let log = XCTAttachment(string: trace.exists ? trace.label : "no trace on screen")
        log.name = "quick-start-trace"; log.lifetime = .keepAlways
        add(log)
        print("quick-start-trace: \(trace.exists ? trace.label : "none")")
        return false
    }

    func testTheWidgetsLinkStartsTheNextRun() {
        launch(["--fast-workout", "--quick-start-trace"])
        // What the Home Screen widget opens.
        XCTAssertTrue(openQuickStartLink(), "the next run should start")
    }

    func testTheWidgetsLinkStartsTheNextRunFromAColdLaunch() throws {
        // A launch by the system drops the test's seed arguments, so this needs `app.open`, which
        // only hands the app the link from iOS 26.
        guard #available(iOS 26, *) else {
            throw XCTSkip("app.open doesn't pass a link to a cold launch before iOS 26")
        }
        launch(["--fast-workout", "--quick-start-trace"])
        app.terminate()
        XCTAssertTrue(openQuickStartLink(viaSystem: false), "the next run should start")
        XCTAssertTrue(app.navigationBars.staticTexts["Week 3, Day 3"].exists || app.staticTexts["Week 3, Day 3"].exists
                      || app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Week 3'")).count > 0)
    }

    // MARK: - Workout screen lock

    func testTheLockIgnoresTapsUntilHeldAgain() {
        launch()
        // Started the way a runner starts one, so this test doesn't depend on the widget's link.
        app.buttons["program-C25K"].tap()
        XCTAssertTrue(app.buttons["day-3-3"].waitForExistence(timeout: 10))
        app.buttons["day-3-3"].tap()
        XCTAssertTrue(app.buttons["start-workout"].waitForExistence(timeout: 10))
        app.buttons["start-workout"].tap()
        let pause = app.buttons["workout-pause"]
        XCTAssertTrue(pause.waitForExistence(timeout: 15))
        let lock = app.buttons["workout-lock"]
        let hint = app.staticTexts["workout-lock-hint"]
        XCTAssertTrue(lock.exists)

        // A tap only says to hold it.
        lock.tap()
        XCTAssertTrue(hint.label.contains("3"), "the hint should say to hold for 3 seconds")
        XCTAssertTrue(pause.isEnabled)

        lock.press(forDuration: 3.5)
        for id in ["workout-pause", "workout-stop", "workout-next"] {
            XCTAssertFalse(app.buttons[id].isEnabled, "\(id) should ignore taps while locked")
        }
        pause.tap()
        XCTAssertFalse(app.buttons["workout-resume"].exists, "a locked Pause mustn't pause")

        lock.press(forDuration: 3.5)
        XCTAssertTrue(pause.isEnabled)

        // Paused, the lock guards Resume and Stop the same way.
        pause.tap()
        let resume = app.buttons["workout-resume"]
        XCTAssertTrue(resume.waitForExistence(timeout: 5))
        lock.press(forDuration: 3.5)
        XCTAssertFalse(resume.isEnabled)
        XCTAssertFalse(app.buttons["workout-stop"].isEnabled)

        // Unlock and stop, so no workout carries into the next test.
        lock.press(forDuration: 3.5)
        app.buttons["workout-stop"].tap()
        app.buttons["workout-stop-confirm"].firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 10))
    }

    // MARK: - Apple Health

    func testTurningOnAppleHealthAsksHealthForPermission() {
        launch()
        open("nav-settings", screen: "screen-settings")

        let toggle = app.switches["settings-health"]
        scrollTo(toggle)
        XCTAssertTrue(toggle.exists)
        XCTAssertEqual(toggle.value as? String, "0")
        toggle.switches.firstMatch.tap()

        // Health's own sheet, drawn by a system process, the first time: allow both kinds of data.
        let health = XCUIApplication(bundleIdentifier: "com.apple.HealthPrivacyService")
        let turnOnAll = health.cells["UIA.Health.AuthSheet.AllCategoryButton"]
        if turnOnAll.waitForExistence(timeout: 10) {
            turnOnAll.tap()
            // A button under the list on iOS 26, the navigation bar's on iOS 18.
            let allow = health.buttons.matching(NSPredicate(
                format: "identifier IN {'UIA.Health.Allow.Button', 'UIA.Health.AuthSheet.DoneButton'}")).firstMatch
            XCTAssertTrue(allow.waitForExistence(timeout: 5))
            allow.tap()
        }
        let on = NSPredicate(format: "value == '1'")
        expectation(for: on, evaluatedWith: toggle)
        waitForExpectations(timeout: 10)
        XCTAssertFalse(element("settings-health-no-permission").exists)
    }

    // MARK: - History

    func testHistoryShowsTheWeeklyStreakAndUnits() {
        launch()
        open("nav-history", screen: "screen-history")
        XCTAssertTrue(element("history-streak").waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label ENDSWITH ' / km'")).firstMatch.exists,
                      "the fastest pace should show its unit")
    }

    // MARK: - Step back

    // MARK: - Removing runs and the Continue card (issue #56)

    func testARunCanBeDeletedFromItsMenuInHistory() {
        launch()
        open("nav-history", screen: "screen-history")
        let menu = app.buttons["session-menu"].firstMatch
        scrollToMiddle(menu)
        // The first run's start time, to check it's gone afterwards. The list is lazy, so
        // counting rows says nothing.
        let started = app.staticTexts["session-date"].firstMatch.label
        menu.tap()
        XCTAssertTrue(app.buttons["session-share"].waitForExistence(timeout: 5))
        app.buttons["session-delete"].tap()
        // The confirmation's own Delete button.
        let confirm = app.buttons.matching(NSPredicate(format: "label == 'Delete'")).firstMatch
        XCTAssertTrue(confirm.waitForExistence(timeout: 5))
        confirm.tap()
        let gone = app.staticTexts.matching(NSPredicate(format: "label == %@", started)).firstMatch
        XCTAssertFalse(gone.waitForExistence(timeout: 3), "\(started) should have been deleted")
    }

    func testARecentRunOnHomeOpensTheSameMenu() {
        launch()
        let recent = app.buttons["home-recent-session"].firstMatch
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 10))
        // Slow swipes until the row is on screen (the list is lazy, so it only exists once
        // scrolled to), then a pause: a tap on a list that's still moving only stops it.
        for _ in 0..<12 where !(recent.exists && recent.isHittable) {
            app.swipeUp(velocity: .slow)
        }
        if !recent.isHittable { attachScreen("recent-run-not-found") }
        Thread.sleep(forTimeInterval: 1)
        let share = app.buttons["session-share"]
        // Tries, in order, until the menu opens, and records which worked: on iOS 18 a plain tap
        // on the row didn't open it, and this tells a tap near the screen's edge from one on the
        // row's text from the row itself not answering.
        let attempts: [(String, () -> Void)] = [
            ("tap", { recent.tap() }),
            ("tap after scrolling to the middle", {
                self.app.swipeUp(velocity: .slow)
                Thread.sleep(forTimeInterval: 1)
                recent.tap()
            }),
            ("tap on the row's text", { recent.staticTexts.firstMatch.tap() }),
            ("short press", { recent.press(forDuration: 0.6) }),
        ]
        var opened = false
        for (name, attempt) in attempts where !opened {
            attempt()
            opened = share.waitForExistence(timeout: 4)
            let note = XCTAttachment(string: "\(name): \(opened ? "opened" : "no menu") at \(recent.frame)")
            note.name = "recent-run-attempt"; note.lifetime = .keepAlways
            add(note)
            print("recent-run-attempt: \(name): \(opened ? "opened" : "no menu") at \(recent.frame)")
            if !opened { attachScreen("recent-run-after-\(name)") }
        }
        attachScreen("recent-run-menu")
        XCTAssertTrue(opened)
        XCTAssertTrue(app.buttons["session-delete"].exists)
    }

    func testTheContinueCardCanBeDismissed() {
        launch()
        let dismiss = app.buttons["home-continue-dismiss"]
        XCTAssertTrue(dismiss.waitForExistence(timeout: 10))
        dismiss.tap()
        XCTAssertFalse(dismiss.waitForExistence(timeout: 3))
        XCTAssertFalse(app.buttons.containing(NSPredicate(format: "label BEGINSWITH 'Continue'")).firstMatch.exists)
    }

    func testNoStepBackSuggestionWithoutEarlyStops() {
        launch()
        XCTAssertFalse(element("progression-suggestion").waitForExistence(timeout: 3))
    }

    func testRepeatingTheSuggestedWeekMovesContinueBack() {
        launch(["--seed-early-stops"])
        XCTAssertTrue(element("progression-suggestion").waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["You've stopped this workout early 2 times. Repeating week 2 can help you build up to it."].exists)

        app.buttons["progression-accept"].tap()
        XCTAssertFalse(element("progression-suggestion").waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Week 2, Day 1'")).firstMatch.exists,
                      "Continue should now point at the first day of the repeated week")
    }

    func testNotNowHidesTheSuggestion() {
        launch(["--seed-early-stops"])
        XCTAssertTrue(element("progression-suggestion").waitForExistence(timeout: 10))
        app.buttons["progression-dismiss"].tap()
        XCTAssertFalse(element("progression-suggestion").waitForExistence(timeout: 3))
        XCTAssertTrue(app.buttons.containing(NSPredicate(format: "label CONTAINS 'Week 3, Day 3'")).firstMatch.exists)
    }

    // MARK: - Workout

    func testIntervalsCanBeSkippedBothWaysFromTheWorkoutScreen() {
        launch()
        app.buttons["program-C25K"].tap()
        XCTAssertTrue(app.buttons["day-3-3"].waitForExistence(timeout: 10))
        app.buttons["day-3-3"].tap()
        XCTAssertTrue(app.buttons["start-workout"].waitForExistence(timeout: 10))
        app.buttons["start-workout"].tap()

        let next = app.buttons["workout-next"]
        let previous = app.buttons["workout-previous"]
        XCTAssertTrue(next.waitForExistence(timeout: 60))
        XCTAssertTrue(next.label.contains("Skip warm-up"))
        XCTAssertFalse(previous.isEnabled, "there's nothing before the warm-up")
        next.tap()
        // Once the warm-up is over the button moves on interval by interval, and Previous goes back.
        let movedOn = NSPredicate(format: "label CONTAINS 'Next'")
        expectation(for: movedOn, evaluatedWith: next)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(previous.isEnabled)

        previous.tap()
        let backAtWarmup = NSPredicate(format: "label CONTAINS 'Skip warm-up'")
        expectation(for: backAtWarmup, evaluatedWith: next)
        waitForExpectations(timeout: 5)
        XCTAssertTrue(app.buttons["workout-pause"].exists)

        app.buttons["workout-pause"].tap()
    }

    /// Runs one C25K workout to its end on the fast clock, without skipping anything.
    private func finishWorkout(week: Int, day: Int) {
        launch(["--fast-workout"])
        app.buttons["program-C25K"].tap()
        // The list is lazy, so a later week's days only exist once scrolled to.
        XCTAssertTrue(app.buttons["day-3-3"].waitForExistence(timeout: 10))
        let dayButton = app.buttons["day-\(week)-\(day)"]
        scrollTo(dayButton, maxSwipes: 15)
        XCTAssertTrue(dayButton.isHittable)
        dayButton.tap()
        XCTAssertTrue(app.buttons["start-workout"].waitForExistence(timeout: 10))
        app.buttons["start-workout"].tap()
        XCTAssertTrue(element("workout-complete-title").waitForExistence(timeout: 60),
                      "the workout didn't finish")
    }

    func testFinishingTheLastWorkoutCelebratesTheProgram() {
        finishWorkout(week: 9, day: 3)
        XCTAssertEqual(element("workout-complete-title").label, "You finished Beginner to 5K!")
        // The seeded eight workouts plus this one.
        XCTAssertTrue(element("celebration-totals").label.contains("9, workouts"), element("celebration-totals").label)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "program-finished"; shot.lifetime = .keepAlways
        add(shot)

        let next = app.buttons["celebration-next-B210K"]
        scrollTo(next)
        XCTAssertTrue(app.buttons["celebration-next-5KI"].exists)
        XCTAssertTrue(app.buttons["workout-share"].exists)
        next.tap()
        XCTAssertTrue(app.buttons["day-1-1"].waitForExistence(timeout: 10), "Bridge to 10K didn't open")
    }

    func testBridgeToHalfMarathonIsListedAndOpens() {
        launch()
        let card = app.buttons["program-BHM"]
        scrollTo(card)
        XCTAssertTrue(card.isHittable)
        XCTAssertTrue(app.buttons["program-custom"].exists)
        let list = XCTAttachment(screenshot: app.screenshot())
        list.name = "bhm-home"; list.lifetime = .keepAlways
        add(list)

        card.tap()
        XCTAssertTrue(app.buttons["day-1-3"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Bridge to Half Marathon"].exists)
        app.buttons["day-1-3"].tap()
        XCTAssertTrue(app.buttons["start-workout"].waitForExistence(timeout: 10))
        let preview = XCTAttachment(screenshot: app.screenshot())
        preview.name = "bhm-long-run"; preview.lifetime = .keepAlways
        add(preview)
    }

    func testACustomWorkoutRunsWithoutACelebration() {
        launch(["--fast-workout"])
        let custom = app.buttons["program-custom"]
        scrollTo(custom)
        custom.tap()
        XCTAssertTrue(element("custom-run-value").waitForExistence(timeout: 10))
        XCTAssertEqual(element("custom-run-value").label, "1:00")
        app.buttons["custom-run-more"].tap()
        app.buttons["custom-repeats-less"].tap()
        XCTAssertEqual(element("custom-run-value").label, "1:30")
        XCTAssertEqual(element("custom-repeats-value").label, "× 7")
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "custom-workout"; shot.lifetime = .keepAlways
        add(shot)

        app.buttons["custom-start"].tap()
        XCTAssertTrue(element("workout-complete-title").waitForExistence(timeout: 60), "the workout didn't finish")
        XCTAssertEqual(element("workout-complete-title").label, "Workout Complete!")
        XCTAssertFalse(element("celebration-totals").exists)
        let done = XCTAttachment(screenshot: app.screenshot())
        done.name = "custom-workout-done"; done.lifetime = .keepAlways
        add(done)

        // Back home: the recent row names the pattern, with no week and day.
        let name = "Run 1:30, walk 1:30 × 7"
        app.buttons["Done"].tap()
        let recent = app.staticTexts[name]
        scrollTo(recent, maxSwipes: 12)
        XCTAssertTrue(recent.waitForExistence(timeout: 10), "no recent row for the custom workout")
        XCTAssertFalse(app.staticTexts["Week 1, Day 1  ·  \(name)"].exists)

        // History lists it the same way.
        open("nav-history", screen: "screen-history")
        let row = app.staticTexts[name]
        scrollTo(row, maxSwipes: 12)
        XCTAssertTrue(row.exists, "no history row for the custom workout")
        let history = XCTAttachment(screenshot: app.screenshot())
        history.name = "custom-workout-history"; history.lifetime = .keepAlways
        add(history)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // The builder saved it: it loads back into the editor and can be swiped away.
        let custom2 = app.buttons["program-custom"]
        scrollTo(custom2)
        custom2.tap()
        let saved = app.staticTexts[name].firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 10), "the workout wasn't saved")
        let savedShot = XCTAttachment(screenshot: app.screenshot())
        savedShot.name = "custom-workout-saved"; savedShot.lifetime = .keepAlways
        add(savedShot)
        saved.swipeLeft()
        app.buttons["Delete workout"].tap()
        let gone = NSPredicate(format: "exists == false")
        expectation(for: gone, evaluatedWith: app.staticTexts["Saved workouts"])
        waitForExpectations(timeout: 5)
    }

    func testAnOrdinaryWorkoutIsNotCelebrated() {
        finishWorkout(week: 4, day: 1)
        XCTAssertEqual(element("workout-complete-title").label, "Workout Complete!")
        XCTAssertFalse(element("celebration-totals").exists)
    }

    func testAnyFinishedWorkoutCanBeSharedAsAnImage() {
        finishWorkout(week: 4, day: 1)
        app.buttons["workout-share"].tap()
        XCTAssertTrue(element("share-card-sheet").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["share-card-share"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["share-bg-photo-1"].isSelected)
        app.buttons["share-bg-gradient-1"].tap()
        XCTAssertTrue(app.buttons["share-bg-gradient-1"].isSelected)
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "share-card"; shot.lifetime = .keepAlways
        add(shot)
        app.buttons["share-bg-sticker"].tap()
        XCTAssertTrue(app.buttons["share-bg-sticker"].isSelected)
        XCTAssertTrue(app.buttons["share-card-share"].waitForExistence(timeout: 5))
    }

    func testAWorkoutInHistoryCanBeShared() {
        launch()
        open("nav-history", screen: "screen-history")
        let menu = app.buttons["session-menu"].firstMatch
        scrollToMiddle(menu)
        menu.tap()
        app.buttons["session-share"].tap()
        XCTAssertTrue(element("share-card-sheet").waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["share-card-share"].waitForExistence(timeout: 5))
        let shot = XCTAttachment(screenshot: app.screenshot())
        shot.name = "share-card-history"; shot.lifetime = .keepAlways
        add(shot)
    }

    // MARK: - Localisation

    func testGuideHeadingsAreTranslated() {
        app.launchArguments = ["--screenshot-seed", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 30))
        open("nav-guide", screen: "screen-guide")
        XCTAssertTrue(app.staticTexts["BEVOR DU STARTEST"].exists || app.staticTexts["Bevor du startest"].exists,
                      "the Guide's first heading should be in German")
        XCTAssertFalse(app.staticTexts["BEFORE YOU START"].exists || app.staticTexts["Before You Start"].exists)
    }

    func testProgramNamesAreTranslated() {
        app.launchArguments = ["--screenshot-seed", "-AppleLanguages", "(de)", "-AppleLocale", "de_DE"]
        app.launch()
        XCTAssertTrue(app.navigationBars["Starting Line"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.staticTexts["Einsteiger bis 5K"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.staticTexts["9-week program to run 5K. Start here — no fitness required."].exists)
    }
}
