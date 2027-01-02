import XCTest

// Jan 2 2027, Emin: "if you are thinking about make the application for everybody, we should consider all such
// cases in the whole application ... in the test cases, in regression and everything".
// Paya was first built for Emin (rheumatoid arthritis, kg, a man with an Apple Watch). These tests run the main
// screens as other people and check that nothing made for one person leaks to another.
// Every test signs in as a guest (no account), so guest mode is covered by all of them.
final class PayaPersonaChecks: PayaUITestCase {

    /// Words that belong to condition tracking only (ConditionGate). None may show for a person without a condition.
    private let conditionWords = ["Flare", "flare", "arthritis", "Rheumat", "DMARD", "Morning stiffness",
                                  "Kəskinləşmə", "Condition analysis"]

    @MainActor
    private func conditionLeaks(_ app: XCUIApplication, words: [String]? = nil) -> [String] {
        let conditionWords = words ?? self.conditionWords
        // Run 1019: the hidden test line is not app content, so it never counts.
        conditionWords.filter { word in
            app.descendants(matching: .any)
                .matching(NSPredicate(format: "label CONTAINS %@ AND identifier != %@", word, "uitest.debug"))
                .firstMatch.exists
        }
    }

    @MainActor
    private func walkTabsCollectingLeaks(_ app: XCUIApplication, prefix: String, words: [String]? = nil) -> [String] {
        var leaks: [String] = []
        for tab in ["Home", "Train", "Nutrition", "Health", "Progress"] {
            openTab(app, tab)
            sleep(1)
            for i in 0...3 {
                let found = conditionLeaks(app, words: words)
                if !found.isEmpty {
                    shot(app, "\(prefix) LEAK \(tab) \(i) \(found.joined(separator: " "))")
                    leaks += found.map { "\(tab): \($0)" }
                } else if i == 0 {
                    shot(app, "\(prefix) \(tab)")
                }
                app.swipeUp()
            }
            for _ in 0..<4 { app.swipeDown() }
        }
        return leaks
    }

    // A new person with no condition: no flare, arthritis or stiffness words on any tab, in Settings or in setup.
    @MainActor
    func test10_NewPersonSeesNoConditionContent() {
        let app = launch(seed: true)
        passSignInAndSetup(app)
        var leaks = walkTabsCollectingLeaks(app, prefix: "No condition")
        openTab(app, "Home")
        if tap(app, app.buttons["Settings"]) {
            for i in 0...3 {
                let found = conditionLeaks(app)
                if !found.isEmpty { shot(app, "No condition LEAK Settings \(i)"); leaks += found.map { "Settings: \($0)" } }
                app.swipeUp()
            }
            goBack(app)
        }
        XCTAssertTrue(leaks.isEmpty, "Condition content shown to a person without a condition: \(leaks)")
    }

    // A person who said they have a condition keeps every flare feature (nothing removed, only opt-in).
    @MainActor
    func test11_ConditionPersonSeesFlare() {
        var app = launch(persona: "condition")
        passSignInAndSetup(app)
        app.terminate()
        app = launch(reset: false, persona: "condition")
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 20))
        sleep(3)
        shot(app, "Condition Home")
        let ring = scrollFind(app, anyOf: ["Flare risk"], swipes: 16)
        shot(app, "Condition Home flare ring")
        XCTAssertTrue(ring, "A person with a condition lost the Home flare ring · seen: \(seen(app, ["Weight", "Record", "Stress", "Flare"])) · \(debug(app))")
        openTab(app, "Health")
        shot(app, "Condition Health")
    }

    // Pounds: Home shows the weight in lbs (83 kg = 183 lbs), never "kg".
    @MainActor
    func test12_PoundsPersonSeesLbs() {
        var app = launch(persona: "lbs")
        passSignInAndSetup(app)
        app.terminate()
        app = launch(reset: false, persona: "lbs")
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 20))
        sleep(3)
        shot(app, "Pounds Home")
        let lbs = scrollFind(app, anyOf: ["183"], swipes: 16)
        shot(app, "Pounds Home weight")
        XCTAssertTrue(lbs, "Home weight is not shown in pounds (expected 183 lbs) · seen: \(seen(app, ["Weight", "lb", "kg"])) · \(debug(app))")
        XCTAssertFalse(anyElement(app, containing: ["83 kg", "83.0 kg"]).exists, "Home still shows kg for a pounds user · \(debug(app))")
        openTab(app, "Train"); shot(app, "Pounds Train")
        openTab(app, "Progress"); shot(app, "Pounds Progress")
    }

    // A woman: the main tabs open, nothing blank, no crash, and no condition content.
    @MainActor
    func test13_WomanPersonScreensOpen() {
        var app = launch(persona: "woman")
        passSignInAndSetup(app)
        app.terminate()
        app = launch(reset: false, persona: "woman")
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 20))
        let leaks = walkTabsCollectingLeaks(app, prefix: "Woman")
        XCTAssertTrue(leaks.isEmpty, "Condition content shown to a woman without a condition: \(leaks)")
        for tab in ["Home", "Health"] { openTab(app, tab); assertNotBlank(app, "Woman \(tab)") }
    }

    // No Apple Health and no Watch: every tab still opens and explains itself, no crash, no endless spinner.
    @MainActor
    func test14_NoHealthNoWatch() {
        let app = launch(health: false)
        passSignInAndSetup(app)
        for tab in ["Home", "Train", "Nutrition", "Health", "Progress"] {
            openTab(app, tab)
            sleep(2)
            shot(app, "No Health \(tab)")
            assertNotBlank(app, "No Health \(tab)")
            assertStillRunning(app, after: "No Health \(tab)")
        }
    }

    // 22. Emin's pick 12A (Jan 2): promises that don't work yet stay hidden for every new person:
    // the "friends unlock Pro" reward (paid Pro is off) and app blocking (needs Apple's approval).
    @MainActor
    func test22_NoPromisesThatDontWorkYet() {
        let promiseWords = ["unlock Pro", "Block Distractions", "Not available in this build", "Pro is open for everyone"]
        let app = launch()
        passSignInAndSetup(app)
        var leaks = walkTabsCollectingLeaks(app, prefix: "Promises", words: promiseWords)
        openTab(app, "Home")
        if tap(app, app.buttons["Settings"]) {
            for i in 0...4 {
                let found = conditionLeaks(app, words: promiseWords)
                if !found.isEmpty { shot(app, "Promises LEAK Settings \(i)"); leaks += found.map { "Settings: \($0)" } }
                app.swipeUp()
            }
            if tap(app, anyElement(app, containing: ["Reminders"])) {
                sleep(1)
                let found = conditionLeaks(app, words: promiseWords)
                shot(app, "Settings Reminders")
                leaks += found.map { "Reminders: \($0)" }
                XCTAssertTrue(anyElement(app, containing: ["Workout Focus"]).exists, "Workout Focus row missing in Reminders")
                goBack(app)
            }
            goBack(app)
        }
        openTab(app, "Train")
        if tap(app, anyElement(app, containing: ["Tools"]), timeout: 3) {
            sleep(1)
            let found = conditionLeaks(app, words: promiseWords)
            shot(app, "Train tools")
            leaks += found.map { "Train tools: \($0)" }
        }
        XCTAssertTrue(leaks.isEmpty, "Shown before it works: \(leaks)")
    }
}
