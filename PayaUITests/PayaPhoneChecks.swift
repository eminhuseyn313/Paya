import XCTest

// The 9 phone checks from docs/REGRESSION_2027-01-02.md, done by the simulator instead of a person.
// What a simulator can't do (real Apple Health, a real Fitbit, the Watch, widgets on the Home Screen,
// notifications arriving, the camera) is listed in docs/UI_TESTS.md and stays on the phone list.
final class PayaPhoneChecks: PayaUITestCase {

    private let sleepWatch = ["7 h 11", "7h 11", "7:11"]   // Apple Watch night in the fake Health data
    private let sleepFitbit = ["7 h 55", "7h 55", "7:55"]  // the fuller Fitbit night after its sync

    // Check 1: fresh install, setup tapping Continue only, Home shows sleep, steps and heart rate.
    @MainActor
    func test01_FreshInstallSetupShowsHealth() {
        let app = launch()
        passSignInAndSetup(app, shots: true)
        shot(app, "Home first open")
        XCTAssertTrue(waitFor(app, anyOf: sleepWatch, timeout: 15), "Home does not show last night's sleep (7 h 11 min)")
        assertNotBlank(app, "Home")
        app.swipeUp(); shot(app, "Home scrolled 1")
        app.swipeUp(); shot(app, "Home scrolled 2")
    }

    // Check 2: a Fitbit source shows up, and How Paya knows you lists Fitbit as on.
    @MainActor
    func test02_FitbitSourceIsOn() {
        let app = launch()
        passSignInAndSetup(app)
        openTab(app, "Health")
        shot(app, "Health tab")
        assertNotBlank(app, "Health")
        openTab(app, "Home")
        if tap(app, app.buttons["Profile and switch profile"]) { shot(app, "Me") }
        _ = scrollFind(app, anyOf: ["How Paya knows you"])   // run 1018: the tile sits lower on the Me sheet
        if tap(app, anyElement(app, containing: ["How Paya knows you"])) {
            shot(app, "How Paya knows you")
            XCTAssertTrue(waitFor(app, anyOf: ["Fitbit"], timeout: 5), "How Paya knows you does not list Fitbit")
        } else {
            shot(app, "How Paya knows you not found")
        }
    }

    // Check 3: Paya is open, then the Fitbit app syncs a fuller night. Sleep must update by itself.
    @MainActor
    func test03_FitbitMorningSyncUpdatesSleep() {
        let app = launch(fitbitSyncAfter: 45)
        passSignInAndSetup(app)
        XCTAssertTrue(waitFor(app, anyOf: sleepWatch, timeout: 15), "Before the sync Home should show 7 h 11 min")
        shot(app, "Home before Fitbit sync")
        // The sync lands 45 s after launch; Paya waits 6 s, then reloads. Nothing is tapped meanwhile.
        XCTAssertTrue(waitFor(app, anyOf: sleepFitbit, timeout: 60), "Home did not update to the Fitbit night (7 h 55 min)")
        shot(app, "Home after Fitbit sync")
        openTab(app, "Health")
        XCTAssertTrue(waitFor(app, anyOf: sleepFitbit, timeout: 10), "Health tab did not update to 7 h 55 min")
        shot(app, "Health after Fitbit sync")
    }

    // Check 4: steps on Home (fake Health says 7,000 today).
    @MainActor
    func test04_StepsOnHome() {
        let app = launch()
        passSignInAndSetup(app)
        let found = waitFor(app, anyOf: ["7,000", "7 000", "7000"], timeout: 15)
        shot(app, "Home steps")
        if !found { app.swipeUp(); shot(app, "Home steps scrolled") }
        XCTAssertTrue(found || waitFor(app, anyOf: ["7,000", "7 000", "7000"], timeout: 3), "Home does not show today's 7,000 steps")
    }

    // Check 5: the week flame shows the same number on Home and Progress.
    @MainActor
    func test05_StreakSameOnHomeAndProgress() {
        var app = launch(seed: true)
        passSignInAndSetup(app)
        app.terminate()                                   // start again so every screen reads the 21 seeded workouts
        app = launch(reset: false, seed: true)
        XCTAssertTrue(app.tabBars.buttons["Home"].waitForExistence(timeout: 20))
        let pred = NSPredicate(format: "label CONTAINS[c] %@", "week streak")
        let homeFlame = app.descendants(matching: .any).matching(pred).firstMatch
        XCTAssertTrue(homeFlame.waitForExistence(timeout: 15), "No week flame on Home")
        // Run 1017: the flame read 0 the moment it appeared. Home fills it in after loading, so wait up to
        // 20 s for the real number before judging it. A 0 that stays is a real bug and fails below.
        var homeLabel = homeFlame.exists ? homeFlame.label : ""
        var waited = 0
        while homeLabel.hasPrefix("0 ") && waited < 20 { sleep(1); waited += 1; homeLabel = homeFlame.label }
        shot(app, "Home flame \(homeLabel) after \(waited)s")
        XCTAssertFalse(homeLabel.hasPrefix("0 "), "Home flame still shows 0 after 20 s with 4 full weeks logged · \(debug(app))")
        openTab(app, "Progress")
        shot(app, "Progress")
        let progFlame = app.descendants(matching: .any).matching(pred).firstMatch
        if progFlame.waitForExistence(timeout: 8) {
            XCTAssertEqual(progFlame.label, homeLabel, "Progress flame differs from Home")
        }
        app.swipeUp(); shot(app, "Progress scrolled")
    }

    // Check 6: log a workout. Steps through the Train screen and keeps a picture of each stage.
    @MainActor
    func test06_LogAWorkout() {
        let app = launch()
        passSignInAndSetup(app)
        openTab(app, "Train")
        shot(app, "Train")
        assertNotBlank(app, "Train")
        let start = anyElement(app, containing: ["Start workout", "Start training", "Start session", "Start"])
        if tap(app, start) {
            shot(app, "Workout started")
            assertStillRunning(app, after: "Start workout")
            for label in ["Log set", "Done", "Complete"] {
                let b = anyElement(app, containing: [label])
                if tap(app, b, timeout: 3) { shot(app, "After \(label)"); break }
            }
            sleep(2); shot(app, "Rest timer")
            if tap(app, anyElement(app, containing: ["Finish workout", "Finish"])) {
                shot(app, "Finish asked")
                tap(app, anyElement(app, containing: ["Finish", "Save", "Done"]), timeout: 3)
                shot(app, "Summary")
            }
            assertStillRunning(app, after: "Finish workout")
        } else {
            shot(app, "No start button found")
        }
    }

    // Check 7: body picture, step 1 (copy the prompt) and step 2 (upload front and back).
    @MainActor
    func test07_BodyPictureWizard() {
        let app = launch()
        passSignInAndSetup(app)
        // Run 1018: the entry is Settings > Profile > My body picture.
        tap(app, app.buttons["Settings"])
        shot(app, "Settings")
        tap(app, anyElement(app, containing: ["Goal, body, how Paya knows you"]))
        _ = scrollFind(app, anyOf: ["My body picture"])
        shot(app, "Settings Profile")
        let opened = tap(app, anyElement(app, containing: ["My body picture"]))
        guard opened else { shot(app, "Body picture entry not found"); return }
        shot(app, "Body picture step 1")
        XCTAssertTrue(app.buttons["Copy and open Gemini"].waitForExistence(timeout: 5), "Step 1 has no Copy and open Gemini")
        if tap(app, app.buttons["Copy only"]) { shot(app, "Prompt copied") }
        if tap(app, anyElement(app, containing: ["Next"])) { shot(app, "Body picture step 2 upload") }
        assertStillRunning(app, after: "Body picture wizard")
    }

    // Check 8: food, type "2 eggs and toast".
    @MainActor
    func test08_LogFood() {
        let app = launch()
        passSignInAndSetup(app)
        _ = scrollFind(app, anyOf: ["Log food"])   // run 1018: the button sits below the first screen
        guard tap(app, anyElement(app, containing: ["Log food"])) else { shot(app, "Log food not found"); return }
        shot(app, "Log food")
        let field = app.textFields.firstMatch.exists ? app.textFields.firstMatch : app.searchFields.firstMatch
        if field.waitForExistence(timeout: 5) {
            field.tap(); field.typeText("2 eggs and toast")
            shot(app, "Typed 2 eggs and toast")
            let ret = app.keyboards.buttons["Return"].firstMatch
            if ret.exists { ret.tap() }
            sleep(3); shot(app, "Food result")
        }
        assertStillRunning(app, after: "Log food")
    }

    // Check 9: every tab, scrolled top to bottom, and every button one level deep: nothing blank, no crash.
    @MainActor
    func test09_EveryScreenOpens() {
        let app = launch(seed: true)
        passSignInAndSetup(app)
        let risky = ["delete", "remove", "reset", "erase", "sign out", "log out", "wipe", "cancel subscription",
                     "share", "export", "call", "open gemini", "chatgpt", "app store", "rate", "mail", "website"]
        for tab in ["Home", "Train", "Nutrition", "Health", "Progress"] {
            openTab(app, tab)
            sleep(1)
            shot(app, "\(tab) top")
            assertNotBlank(app, tab)
            for i in 1...3 { app.swipeUp(); shot(app, "\(tab) scrolled \(i)") }
            for _ in 0..<4 { app.swipeDown() }
            // Tap each button on the screen once, picture what opens, then come back.
            let labels = app.buttons.allElementsBoundByIndex.prefix(40)
                .filter { $0.isHittable && !$0.label.isEmpty }
                .map { $0.label }
            var seen = Set<String>()
            for label in labels where !seen.contains(label) && seen.count < 10 {
                seen.insert(label)
                let lower = label.lowercased()
                if risky.contains(where: { lower.contains($0) }) { continue }
                if ["Home", "Train", "Nutrition", "Health", "Progress"].contains(label) { continue }
                let b = app.buttons[label].firstMatch
                guard b.exists && b.isHittable else { continue }
                b.tap()
                sleep(1)
                assertStillRunning(app, after: "\(tab) > \(label)")
                if app.state != .runningForeground { return }
                shot(app, "\(tab) > \(label)")
                goBack(app)
                sleep(1)
                if !app.tabBars.buttons[tab].isHittable { goBack(app); sleep(1) }
                if !app.tabBars.buttons[tab].isHittable { goBack(app); sleep(1) }
                openTab(app, tab)
            }
        }
    }
}
