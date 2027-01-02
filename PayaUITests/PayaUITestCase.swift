import XCTest

// Paya UI tests (Jan 2 2027). They drive the app the way a person does: tap, scroll, type, and take a
// screenshot of every screen they pass. Screenshots are kept in the test result, and the cloud run
// copies them out (ci_scripts/ci_post_xcodebuild.sh) so they can be read back without a Mac.
// The app runs in test mode (see Paya/UITestMode.swift): its own database, English, fake Apple Health.
class PayaUITestCase: XCTestCase {

    override func setUpWithError() throws {
        continueAfterFailure = true   // one missing label should not hide the rest of the screens
    }

    // MARK: Launch

    @MainActor
    func launch(reset: Bool = true, health: Bool = true, seed: Bool = false, fitbitSyncAfter: Int? = nil,
                persona: String? = nil, env: [String: String] = [:]) -> XCUIApplication {
        let app = XCUIApplication()
        var args = ["-PayaUITest", "-AppleLanguages", "(en)", "-AppleLocale", "en_US", "-paya_language", "en"]
        if reset { args.append("-PayaUITestReset") }
        if health { args.append("-PayaUITestHealth") }
        if seed { args.append("-PayaUITestSeed") }
        if let persona { args += ["-PayaUITestPersona", persona] }
        app.launchArguments = args
        if let s = fitbitSyncAfter { app.launchEnvironment["PAYA_UITEST_FITBIT_SYNC_AFTER"] = String(s) }
        for (k, v) in env { app.launchEnvironment[k] = v }
        addUIInterruptionMonitor(withDescription: "System alerts") { alert in
            for label in ["Allow", "Allow While Using App", "Allow Once", "OK", "Don’t Allow", "Don't Allow", "Not Now"] {
                let b = alert.buttons[label]
                if b.exists { b.tap(); return true }
            }
            return false
        }
        app.launch()
        return app
    }

    // MARK: Screenshots

    private var shotCount = 0

    /// Keeps a screenshot in the result, named "<test> 07 <what>", so the files sort in walking order.
    @MainActor
    func shot(_ app: XCUIApplication, _ what: String) {
        shotCount += 1
        let a = XCTAttachment(screenshot: app.screenshot())
        let test = name.components(separatedBy: " ").last?.trimmingCharacters(in: CharacterSet(charactersIn: "]")) ?? "test"
        a.name = "\(test) \(String(format: "%02d", shotCount)) \(what)"
        a.lifetime = .keepAlways
        add(a)
    }

    // MARK: Finding things

    /// The app's hidden test line (UITestMode.debugLine): workouts, plan days, flare switch, pounds.
    @MainActor
    func debug(_ app: XCUIApplication) -> String {
        let e = app.descendants(matching: .any).matching(identifier: "uitest.debug").firstMatch
        return e.exists ? e.label : "no debug line"
    }

    /// Labels on screen that contain any of the words, for a failure message (what the test did see).
    @MainActor
    func seen(_ app: XCUIApplication, _ words: [String]) -> String {
        let pred = NSPredicate(format: words.map { _ in "label CONTAINS[c] %@" }.joined(separator: " OR "), argumentArray: words)
        let labels = app.descendants(matching: .any).matching(pred).allElementsBoundByIndex.prefix(6).map { $0.label }
        return labels.isEmpty ? "none of \(words)" : labels.joined(separator: " | ")
    }

    /// Scrolls down the current screen looking for any of the texts; scrolls back up afterwards.
    @MainActor
    func scrollFind(_ app: XCUIApplication, anyOf texts: [String], swipes: Int = 6) -> Bool {
        var found = anyElement(app, containing: texts).waitForExistence(timeout: 3)
        var n = 0
        while !found && n < swipes { app.swipeUp(); n += 1; found = anyElement(app, containing: texts).waitForExistence(timeout: 1) }
        return found
    }

    @MainActor
    func anyElement(_ app: XCUIApplication, containing texts: [String]) -> XCUIElement {
        let preds = texts.map { NSPredicate(format: "label CONTAINS[c] %@", $0) }
        return app.descendants(matching: .any).matching(NSCompoundPredicate(orPredicateWithSubpredicates: preds)).firstMatch
    }

    @MainActor
    func waitFor(_ app: XCUIApplication, anyOf texts: [String], timeout: TimeInterval) -> Bool {
        anyElement(app, containing: texts).waitForExistence(timeout: timeout)
    }

    /// Scrolls until the element can be tapped, then taps it. Returns false when it never showed.
    @MainActor
    @discardableResult
    func tap(_ app: XCUIApplication, _ e: XCUIElement, timeout: TimeInterval = 4) -> Bool {
        guard e.waitForExistence(timeout: timeout) else { return false }
        var tries = 0
        while !e.isHittable && tries < 5 { app.swipeUp(); tries += 1 }
        guard e.isHittable else { return false }
        e.tap()
        return true
    }

    @MainActor
    func dismissSystemAlerts() {
        let sb = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        for _ in 0..<3 {
            let alert = sb.alerts.firstMatch
            guard alert.waitForExistence(timeout: 1) else { return }
            var tapped = false
            for label in ["Allow", "Allow While Using App", "OK", "Don’t Allow", "Don't Allow", "Not Now"] where alert.buttons[label].exists {
                alert.buttons[label].tap(); tapped = true; break
            }
            if !tapped { return }
        }
    }

    /// Closes whatever sheet or pushed screen is on top: Back, Done, Close, Cancel, then a swipe down.
    @MainActor
    func goBack(_ app: XCUIApplication) {
        let back = app.navigationBars.buttons.matching(identifier: "BackButton").firstMatch
        if back.exists && back.isHittable { back.tap(); return }
        for label in ["Done", "Close", "Cancel", "Not now", "Later"] {
            let b = app.buttons[label].firstMatch
            if b.exists && b.isHittable { b.tap(); return }
        }
        app.swipeDown(velocity: .fast)
    }

    // MARK: First launch

    /// Sign-in screen -> "Try it without an account" -> setup, tapping Continue only -> "Use this plan".
    @MainActor
    func passSignInAndSetup(_ app: XCUIApplication, shots: Bool = false) {
        dismissSystemAlerts()
        let guest = app.buttons["Try it without an account"]
        if guest.waitForExistence(timeout: 20) {
            if shots { shot(app, "Sign in") }
            tap(app, guest)
        }
        var step = 1
        while app.buttons["Continue"].firstMatch.waitForExistence(timeout: 5) && step < 9 {
            if shots { shot(app, "Setup step \(step)") }
            tap(app, app.buttons["Continue"].firstMatch)
            step += 1
        }
        if app.buttons["Use this plan"].waitForExistence(timeout: 6) {
            if shots { shot(app, "Plan picked for me") }
            tap(app, app.buttons["Use this plan"])
        } else {
            tap(app, app.buttons["Skip — I'll build my own program"])
        }
        dismissSystemAlerts()
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 25), "Home did not open after setup")
        dismissSystemAlerts()
    }

    @MainActor
    func openTab(_ app: XCUIApplication, _ label: String) {
        let t = app.tabBars.buttons[label]
        XCTAssertTrue(t.waitForExistence(timeout: 10), "No \(label) tab")
        if t.exists { t.tap() }
    }

    /// A screen counts as blank when it shows almost no text.
    @MainActor
    func assertNotBlank(_ app: XCUIApplication, _ what: String) {
        let texts = app.staticTexts.count
        XCTAssertGreaterThan(texts, 2, "\(what) looks blank (\(texts) texts)")
    }

    @MainActor
    func assertStillRunning(_ app: XCUIApplication, after what: String) {
        XCTAssertEqual(app.state, .runningForeground, "Paya closed or crashed after: \(what)")
    }
}
