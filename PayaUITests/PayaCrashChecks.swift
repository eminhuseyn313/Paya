import XCTest

/// Jan 2 2027 (Emin: "I don't want this experience any crash in my app anymore. Therefore, I'm demanding you
/// to do testing right now deeply."). Each test repeats a path that crashed, or could crash, and fails when
/// Paya is no longer running. Every step keeps a picture.
final class PayaCrashChecks: PayaUITestCase {

    /// Starts today's workout on the Train tab. Returns false if no start button was found.
    @MainActor
    private func startWorkout(_ app: XCUIApplication) -> Bool {
        openTab(app, "Train")
        let start = anyElement(app, containing: ["Start workout", "Start training", "Start session", "Start"])
        guard tap(app, start) else { shot(app, "No start button"); return false }
        dismissSystemAlerts()
        shot(app, "Workout started")
        assertStillRunning(app, after: "Start workout")
        return true
    }

    @MainActor
    private func logOneSet(_ app: XCUIApplication) -> Bool {
        for label in ["Log set", "Log left side", "Log right side", "Done", "Complete"] {
            if tap(app, anyElement(app, containing: [label]), timeout: 2) { return true }
        }
        return false
    }

    // 15. Dec 31 crash (build 1001, no crash log): library, Shoulders + Machine filters, then scroll and open exercises.
    @MainActor
    func test15_LibraryShoulderMachineFilters() {
        let app = launch(env: ["PAYA_UITEST_OPEN": "library"])
        passSignInAndSetup(app)
        XCTAssertTrue(waitFor(app, anyOf: ["Muscle", "Equipment"], timeout: 15), "Exercise library didn't open · \(debug(app))")
        shot(app, "Library")
        if tap(app, anyElement(app, containing: ["Muscle"])) {
            tap(app, anyElement(app, containing: ["Shoulders", "Shoulder"]), timeout: 3)
        }
        if tap(app, anyElement(app, containing: ["Equipment"])) {
            tap(app, anyElement(app, containing: ["Machine"]), timeout: 3)
        }
        shot(app, "Shoulders + Machine")
        assertStillRunning(app, after: "Shoulders + Machine filters")
        for round in 1...6 {
            app.swipeUp()
            assertStillRunning(app, after: "scroll \(round) in the filtered library")
        }
        for round in 1...6 { app.swipeDown(); _ = round }
        // Open the first exercises one by one, like reaching "one of the exercise types".
        let cells = app.buttons.allElementsBoundByIndex.filter { $0.isHittable && $0.label.count > 6 }
        var opened = 0
        for cell in cells.prefix(12) where opened < 4 {
            let name = cell.label
            guard !["Muscle", "Equipment", "Level", "Category", "Clear", "Done", "Close"].contains(where: { name.hasPrefix($0) }) else { continue }
            cell.tap()
            sleep(2)
            shot(app, "Opened \(name.prefix(24))")
            assertStillRunning(app, after: "opening \(name) from the filtered library")
            goBack(app)
            opened += 1
        }
        shot(app, "Library after 4 exercises")
        assertStillRunning(app, after: "library filters")
    }

    // 16. Emin's crash today: Lock Screen "Log set", then back in the app, Add set and an effort like Medium.
    @MainActor
    func test16_LockScreenSetThenAddSetAndEffort() {
        let app = launch(env: ["PAYA_UITEST_LOCKTAPS": "2", "PAYA_UITEST_LOCKTAPS_AFTER": "25"])
        passSignInAndSetup(app)
        guard startWorkout(app) else { return }
        XCUIDevice.shared.press(.home)        // like locking the phone; the lock taps arrive meanwhile
        sleep(28)
        app.activate()
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "Paya didn't come back after the lock screen sets")
        shot(app, "Back after 2 lock screen sets")
        assertStillRunning(app, after: "2 Lock Screen sets")
        for round in 1...3 {
            if tap(app, anyElement(app, containing: ["Add set"]), timeout: 3) { shot(app, "Add set \(round)") }
            assertStillRunning(app, after: "Add set \(round) after lock screen sets")
            _ = logOneSet(app)
            for effort in ["Medium", "Easy", "Hard"] {
                if tap(app, anyElement(app, containing: [effort]), timeout: 2) { shot(app, "Effort \(effort)"); break }
            }
            assertStillRunning(app, after: "effort after set \(round)")
        }
    }

    // 17. Fast taps: log, add set and undo as fast as a person in a hurry.
    @MainActor
    func test17_FastTapsDuringWorkout() {
        let app = launch()
        passSignInAndSetup(app)
        guard startWorkout(app) else { return }
        for round in 1...12 {
            _ = logOneSet(app)
            if round % 3 == 0 { tap(app, anyElement(app, containing: ["Add set"]), timeout: 1) }
            if round % 4 == 0 { tap(app, anyElement(app, containing: ["Undo"]), timeout: 1) }
            if round % 5 == 0 { tap(app, anyElement(app, containing: ["Skip"]), timeout: 1) }
        }
        shot(app, "After 12 fast rounds")
        assertStillRunning(app, after: "fast taps")
        for tab in ["Home", "Train", "Nutrition", "Health", "Progress", "Train"] where app.tabBars.buttons[tab].exists {
            app.tabBars.buttons[tab].tap()
        }
        assertStillRunning(app, after: "fast tab switching during a workout")
    }

    // 18. Background and foreground again and again during a workout and its rest timer.
    @MainActor
    func test18_BackgroundForegroundDuringWorkout() {
        let app = launch()
        passSignInAndSetup(app)
        guard startWorkout(app) else { return }
        for round in 1...5 {
            _ = logOneSet(app)
            XCUIDevice.shared.press(.home)
            sleep(round.isMultiple(of: 2) ? 6 : 2)
            app.activate()
            XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), "Paya didn't come back, round \(round)")
            assertStillRunning(app, after: "background round \(round)")
        }
        shot(app, "After 5 background rounds")
    }

    // 19. Turn the phone on every tab (portrait, landscape, back).
    @MainActor
    func test19_RotateEveryTab() {
        let app = launch()
        passSignInAndSetup(app)
        for tab in ["Home", "Train", "Nutrition", "Health", "Progress"] where app.tabBars.buttons[tab].exists {
            app.tabBars.buttons[tab].tap()
            XCUIDevice.shared.orientation = .landscapeLeft
            sleep(1)
            assertStillRunning(app, after: "\(tab) in landscape")
            XCUIDevice.shared.orientation = .portrait
            sleep(1)
        }
        shot(app, "Back in portrait")
        assertStillRunning(app, after: "rotating every tab")
    }

    // 20. No permissions at all (Health refused): every tab and a workout still work.
    @MainActor
    func test20_NoPermissionsWorkout() {
        let app = launch(health: false)
        passSignInAndSetup(app)
        for tab in ["Home", "Train", "Nutrition", "Health", "Progress"] where app.tabBars.buttons[tab].exists {
            app.tabBars.buttons[tab].tap()
            dismissSystemAlerts()
            assertStillRunning(app, after: "\(tab) with no permissions")
        }
        guard startWorkout(app) else { return }
        _ = logOneSet(app)
        sleep(2)
        shot(app, "Set logged with no permissions")
        assertStillRunning(app, after: "a set with no permissions")
    }

    // 21. Jan 2 expert review: in "All cards" every share card must show its picture, not a grey box.
    // Known to fail today: the screen draws only the current card and its two neighbours (share design waits on Emin).
    @MainActor
    func test21_ShareAllCardsShowPictures() {
        let app = launch()
        passSignInAndSetup(app)
        guard startWorkout(app) else { return }
        for _ in 0..<3 { _ = logOneSet(app) }
        guard tap(app, anyElement(app, containing: ["Finish workout", "Finish"])) else { shot(app, "No finish"); return }
        tap(app, anyElement(app, containing: ["Finish", "Save", "Done"]), timeout: 3)
        guard tap(app, anyElement(app, containing: ["Share workout", "Share"]), timeout: 10) else { shot(app, "No share button"); return }
        sleep(3)
        guard tap(app, app.buttons["All cards"], timeout: 8) else { shot(app, "No All cards button"); return }
        sleep(6)   // give every picture time to draw
        shot(app, "All cards")
        assertStillRunning(app, after: "opening All cards")
        var empty = app.descendants(matching: .any).matching(identifier: "share.thumb.empty").count
        for _ in 0..<4 {
            app.swipeUp(); sleep(2)
            empty += app.descendants(matching: .any).matching(identifier: "share.thumb.empty").count
        }
        let ready = app.descendants(matching: .any).matching(identifier: "share.thumb.ready").count
        shot(app, "All cards after scrolling")
        XCTAssertEqual(empty, 0, "All cards: \(empty) grey previews seen while scrolling (\(ready) drawn on the last screen)")
    }
}
