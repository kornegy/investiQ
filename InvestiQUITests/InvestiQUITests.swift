import XCTest

/// UI tests run with `--ui-testing`: a throwaway data directory and an in-memory keychain, so they
/// never touch real user data (see AppDependencies.makeUITestingEnvironment).
/// XCUIAutomation APIs are main-actor isolated, so tests and the helpers that use them are `@MainActor`
/// (as in Xcode's UI-test template); `setUpWithError` stays nonisolated like the XCTestCase original.
final class InvestiQUITests: XCTestCase {
    private let password = "Correct horse 2026!"

    override func setUpWithError() throws {
        continueAfterFailure = false
    }

    @MainActor
    private func launchApp() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["--ui-testing", "-AppleLanguages", "(en)", "-AppleLocale", "en_US",
                               "-ApplePersistenceIgnoreState", "YES"]
        app.launch()
        app.activate()
        // On CI runners the initial window is sometimes not created; open one explicitly (File ▸ New Window).
        if !app.windows.firstMatch.waitForExistence(timeout: 10) {
            app.typeKey("n", modifierFlags: .command)
        }
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 10), "no window. Hierarchy:\n\(app.debugDescription)")
        return app
    }

    @MainActor
    private func element(_ app: XCUIApplication, _ identifier: String) -> XCUIElement {
        app.descendants(matching: .any).matching(identifier: identifier).firstMatch
    }

    /// Visible text as macOS exposes it: buttons and radio buttons in `title`/`label`, static text in `value`.
    private func shows(_ text: String) -> NSPredicate {
        NSPredicate(format: "label == %@ OR title == %@ OR value == %@", text, text, text)
    }

    @MainActor
    private func waitUntil(_ element: XCUIElement, shows text: String, timeout: TimeInterval = 10) -> Bool {
        XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: shows(text), object: element)], timeout: timeout) == .completed
    }

    // MARK: - Untranslated keys

    /// First segments of the keys in Localization/*.json. Visible text shaped like
    /// "onboarding.age.under18" is a key SwiftUI could not resolve and printed as-is.
    private static let keyNamespaces: Set<String> = [
        "a11y", "ai", "allocation", "analysis", "analytics", "app", "asset", "auth", "backup", "bond", "brokers",
        "calendar", "chart", "common", "dashboard", "data", "delay", "demo", "disclaimer", "educationalMode", "error",
        "etf", "export", "forecast", "import", "instrument", "learn", "legal", "link", "lock", "market", "menu",
        "metric", "news", "notification", "notifications", "onboarding", "overview", "password", "planner",
        "portfolio", "profile", "provider", "quality", "range", "risk", "rule", "safety", "scenario", "section",
        "settings", "simulator", "source", "status", "strategy", "stress", "thesis", "transaction", "validation",
        "value", "welcome",
    ]

    private func looksLikeRawKey(_ text: String) -> Bool {
        let parts = text.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count >= 2, let namespace = parts.first, Self.keyNamespaces.contains(String(namespace)) else { return false }
        return parts.allSatisfy { part in
            !part.isEmpty && part.allSatisfy { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }
        }
    }

    @MainActor
    private func rawKeys(in app: XCUIApplication) throws -> [String] {
        var found: [String] = []
        func visit(_ element: XCUIElementSnapshot) {
            var texts = [element.label, element.title]
            if let value = element.value as? String { texts.append(value) }
            found.append(contentsOf: texts.filter(looksLikeRawKey))
            element.children.forEach(visit)
        }
        visit(try app.snapshot())
        return Array(Set(found)).sorted()
    }

    /// Checks now and again after `settle` seconds, so content that loads asynchronously is covered too.
    @MainActor
    private func assertNoRawKeys(_ app: XCUIApplication, on screen: String, settle: TimeInterval = 0,
                                 file: StaticString = #filePath, line: UInt = #line) throws {
        XCTAssertEqual(try rawKeys(in: app), [], "untranslated keys on \(screen)", file: file, line: line)
        guard settle > 0 else { return }
        _ = XCTWaiter.wait(for: [XCTestExpectation(description: "content settles")], timeout: settle)
        XCTAssertEqual(try rawKeys(in: app), [], "untranslated keys on \(screen)", file: file, line: line)
    }

    @MainActor
    func testDemoModeNavigatesAllSections() throws {
        let app = launchApp()
        let demo = element(app, "welcome.tryDemo")
        XCTAssertTrue(demo.waitForExistence(timeout: 30), "welcome screen not found. Hierarchy:\n\(app.debugDescription)")
        try assertNoRawKeys(app, on: "welcome")
        demo.click()
        XCTAssertTrue(element(app, "sidebar.overview").waitForExistence(timeout: 10))
        let window = app.windows.firstMatch.frame
        let foundEdge = sidebarMaxX(app, window: window)
        let sidebarEdge = try XCTUnwrap(foundEdge, "sidebar list not found. Hierarchy:\n\(app.debugDescription)")
        for section in ["overview", "market", "portfolio", "news", "risk", "planner", "simulator", "brokers", "learn", "settings"] {
            let item = element(app, "sidebar.\(section)")
            XCTAssertTrue(item.waitForExistence(timeout: 10), "missing sidebar item \(section)")
            item.click()
            try assertNoRawKeys(app, on: section, settle: 2)
            assertDisclaimerFooter(app, on: section, paneMidX: (sidebarEdge + window.maxX) / 2, window: window)
            // A localised window title is drawn in the system language, not the app's (Market showed "Trh").
            XCTAssertEqual(app.windows.firstMatch.title, "InvestiQ", "\(section): window title must be the product name")
        }

        // Broker cards are compact; one click on Details shows the rest (fees, protection schemes, sources).
        element(app, "sidebar.brokers").click()
        let details = element(app, "brokers.details")
        XCTAssertTrue(details.waitForExistence(timeout: 10), "broker card has no Details button")
        let fees = app.descendants(matching: .any).matching(shows("Trading fees")).firstMatch
        XCTAssertFalse(fees.exists, "broker details are shown before Details is clicked")
        details.click()
        XCTAssertTrue(fees.waitForExistence(timeout: 2), "Details did not open the broker's details")
        try assertNoRawKeys(app, on: "broker details")
    }

    /// Every settings category opens with a single click (the old tab strip often needed a second one) and
    /// shows no unresolved keys.
    @MainActor
    func testSettingsCategoriesOpenWithOneClick() throws {
        let app = launchApp()
        let demo = element(app, "welcome.tryDemo")
        XCTAssertTrue(demo.waitForExistence(timeout: 30), "welcome screen not found. Hierarchy:\n\(app.debugDescription)")
        demo.click()
        let settings = element(app, "sidebar.settings")
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        settings.click()
        let title = element(app, "settings.title")
        XCTAssertTrue(title.waitForExistence(timeout: 10), "settings title missing. Hierarchy:\n\(app.debugDescription)")

        let categories = [("security", "Security"), ("providers", "Data Providers"), ("notifications", "Notifications"),
                          ("ai", "AI"), ("data", "Backup & data"), ("legal", "Legal"), ("general", "General")]
        for (category, expectedTitle) in categories {
            let item = element(app, "settings.category.\(category)")
            XCTAssertTrue(item.waitForExistence(timeout: 5), "missing settings category \(category)")
            item.click()
            XCTAssertTrue(waitUntil(title, shows: expectedTitle, timeout: 2),
                          "\(category) did not open with one click. Hierarchy:\n\(app.debugDescription)")
            try assertNoRawKeys(app, on: "settings → \(category)", settle: 1)
        }
    }

    /// Picks Czech on the first step (the whole app switches at once), then walks every onboarding step and
    /// fails if any label is an unresolved key.
    @MainActor
    func testOnboardingLanguageChoiceAndTranslatedText() throws {
        let app = launchApp()
        createProfile(app)
        let continueButton = element(app, "onboarding.continue")
        XCTAssertTrue(continueButton.waitForExistence(timeout: 20))
        XCTAssertTrue(waitUntil(continueButton, shows: "Continue", timeout: 2))
        let czech = app.radioButtons.matching(shows("Čeština")).firstMatch
        XCTAssertTrue(czech.waitForExistence(timeout: 5), "language choice missing on the first step")
        czech.click()
        XCTAssertTrue(waitUntil(continueButton, shows: "Pokračovat"),
                      "interface did not switch to Czech. Hierarchy:\n\(app.debugDescription)")

        try finishOnboarding(app, checkingRawKeys: true)
        try assertNoRawKeys(app, on: "overview after onboarding", settle: 2)
        XCTAssertTrue(app.descendants(matching: .any).matching(shows("Přehled")).firstMatch.waitForExistence(timeout: 10),
                      "the language chosen in onboarding is kept in the app")
    }

    /// Walks every onboarding step choosing the second option of each question (an adult profile) and
    /// finishes; with `checkingRawKeys`, also fails if any label on a step is an unresolved key.
    @MainActor
    private func finishOnboarding(_ app: XCUIApplication, checkingRawKeys: Bool) throws {
        var goalChosen = false
        var finished = false
        for step in 0..<12 where !finished {
            if checkingRawKeys { try assertNoRawKeys(app, on: "onboarding step \(step)") }
            // Step 0 holds only the language choice, which is left as it is.
            if step > 0 {
                let groups = app.radioGroups
                for index in 0..<groups.count {
                    let options = groups.element(boundBy: index).radioButtons
                    if options.count > 1 { options.element(boundBy: 1).click() }
                }
            }
            if !goalChosen, app.checkBoxes.count > 0 {
                app.checkBoxes.element(boundBy: 0).click()
                goalChosen = true
            }
            let finish = element(app, "onboarding.finish")
            if finish.exists {
                if checkingRawKeys { try assertNoRawKeys(app, on: "onboarding summary") }
                XCTAssertTrue(finish.isEnabled, "cannot finish onboarding")
                finish.click()
                finished = true
            } else {
                let next = element(app, "onboarding.continue")
                XCTAssertTrue(next.isEnabled, "cannot leave onboarding step \(step). Hierarchy:\n\(app.debugDescription)")
                next.click()
            }
        }
        XCTAssertTrue(finished, "onboarding did not reach the summary step")
        XCTAssertTrue(element(app, "sidebar.overview").waitForExistence(timeout: 20), "main window not shown after onboarding")
    }

    @MainActor
    private func createProfile(_ app: XCUIApplication) {
        let create = element(app, "welcome.createProfile")
        XCTAssertTrue(create.waitForExistence(timeout: 30), "welcome screen not found. Hierarchy:\n\(app.debugDescription)")
        create.click()

        let name = element(app, "profile.displayName")
        XCTAssertTrue(name.waitForExistence(timeout: 10))
        name.click()
        name.typeText("UI Test")
        let passwordField = element(app, "profile.password")
        passwordField.click()
        passwordField.typeText(password)
        let confirmation = element(app, "profile.passwordConfirmation")
        confirmation.click()
        confirmation.typeText(password)
        element(app, "profile.create.submit").click()
    }

    @MainActor
    func testCreateProfileLockAndUnlock() {
        let app = launchApp()
        createProfile(app)

        XCTAssertTrue(element(app, "onboarding.continue").waitForExistence(timeout: 20))
        app.typeKey("l", modifierFlags: .command)

        let lockPassword = element(app, "lock.password")
        XCTAssertTrue(lockPassword.waitForExistence(timeout: 10))
        lockPassword.click()
        lockPassword.typeText(password)
        element(app, "lock.unlock").click()
        XCTAssertTrue(element(app, "onboarding.continue").waitForExistence(timeout: 20))
    }

    // MARK: - Layout

    /// Largest allowed distance between an empty state's centre and the content pane's centre. The pane edge is
    /// taken from the sidebar list, which can sit a few points inside the sidebar; left-aligned empty states
    /// (the bug) were about 150 pt off.
    private static let centringTolerance: CGFloat = 30
    /// The portfolio toolbar sits right below the title bar; when it slid down it was about 210 pt lower.
    private static let toolbarMaxDistanceFromTop: CGFloat = 120

    /// The footer's text ends at most this far above the window's bottom edge (footer padding is 8 pt).
    private static let footerMaxDistanceFromBottom: CGFloat = 40
    private static let disclaimerText = "This is general information, not a personal recommendation. "
        + "Investing involves risk, including the loss of capital."

    /// The disclaimer is on every screen exactly once, as a quiet footer: at the bottom of the window and
    /// centred in the content pane, not inside the content where it stood in the middle of short screens.
    @MainActor
    private func assertDisclaimerFooter(_ app: XCUIApplication, on screen: String, paneMidX: CGFloat, window: CGRect,
                                        file: StaticString = #filePath, line: UInt = #line) {
        let footer = element(app, "disclaimer.footer")
        XCTAssertTrue(footer.exists, "\(screen): disclaimer footer missing", file: file, line: line)
        let frame = footer.frame
        print("Layout check: \(screen) disclaimer footer \(frame), window \(window)")
        XCTAssertLessThan(abs(frame.midX - paneMidX), Self.centringTolerance,
                          "\(screen): disclaimer footer not centred (midX \(frame.midX), pane centre \(paneMidX))", file: file, line: line)
        XCTAssertLessThan(window.maxY - frame.maxY, Self.footerMaxDistanceFromBottom,
                          "\(screen): disclaimer is not at the bottom of the window", file: file, line: line)
        let copies = app.descendants(matching: .any).matching(shows(Self.disclaimerText)).count
        XCTAssertEqual(copies, 1, "\(screen): the disclaimer must appear once, as the footer", file: file, line: line)
    }

    /// Right edge of the sidebar: the list (outline, table or its scroll view) that holds the sidebar items and
    /// stays in the left half of the window.
    @MainActor
    private func sidebarMaxX(_ app: XCUIApplication, window: CGRect) -> CGFloat? {
        let item = element(app, "sidebar.overview").frame
        let lists = app.outlines.allElementsBoundByIndex + app.tables.allElementsBoundByIndex
            + app.scrollViews.allElementsBoundByIndex
        let frames = lists.map { $0.frame }
        return frames.first { $0.contains(CGPoint(x: item.midX, y: item.midY)) && $0.maxX < window.midX }?.maxX
    }

    /// The empty state's title, whether macOS exposes it as its own text or merged with the description.
    /// `value` is compared with `==` only: it is a number for segmented controls and check boxes, and a
    /// substring test on a number makes the whole query fail ("Timed out while evaluating UI query").
    @MainActor
    private func emptyStateTitle(_ app: XCUIApplication, _ title: String) -> XCUIElement {
        let predicate = NSPredicate(format: "value == %@ OR label BEGINSWITH %@ OR title BEGINSWITH %@", title, title, title)
        return app.descendants(matching: .any).matching(predicate).firstMatch
    }

    /// A new profile has no portfolio, so Overview, Portfolio and Risk show empty states. They must be centred
    /// in the content pane and the portfolio toolbar must stay at the top. On a Mac the empty states hugged the
    /// left edge (`ContentUnavailableView` is only as wide as its text) and the toolbar slid to the middle.
    @MainActor
    func testEmptyStatesAreCentredAndToolbarStaysOnTop() throws {
        let app = launchApp()
        createProfile(app)
        XCTAssertTrue(element(app, "onboarding.continue").waitForExistence(timeout: 20))
        try finishOnboarding(app, checkingRawKeys: false)
        let window = app.windows.firstMatch.frame
        let foundEdge = sidebarMaxX(app, window: window)
        let sidebarEdge = try XCTUnwrap(foundEdge, "sidebar list not found. Hierarchy:\n\(app.debugDescription)")
        let paneMidX = (sidebarEdge + window.maxX) / 2

        // Risk first: "No portfolio" (Portfolio) is a prefix of "No portfolio yet" (Overview, shown after onboarding).
        for (section, title) in [("risk", "No positions to analyse"), ("portfolio", "No portfolio"), ("overview", "No portfolio yet")] {
            element(app, "sidebar.\(section)").click()
            let text = emptyStateTitle(app, title)
            XCTAssertTrue(text.waitForExistence(timeout: 10), "\(section): empty state missing. Hierarchy:\n\(app.debugDescription)")
            print("Layout check: \(section) empty state midX \(text.frame.midX), pane \(sidebarEdge)…\(window.maxX)")
            XCTAssertLessThan(abs(text.frame.midX - paneMidX), Self.centringTolerance,
                              "\(section): empty state not centred (midX \(text.frame.midX), pane centre \(paneMidX))")
        }

        element(app, "sidebar.portfolio").click()
        let addTransaction = element(app, "portfolio.addTransaction")
        XCTAssertTrue(addTransaction.waitForExistence(timeout: 10))
        let toolbar = addTransaction.frame
        print("Layout check: portfolio toolbar button \(toolbar), window \(window)")
        XCTAssertLessThan(toolbar.minY - window.minY, Self.toolbarMaxDistanceFromTop, "portfolio toolbar is not at the top")
        XCTAssertLessThanOrEqual(toolbar.maxX, window.maxX, "portfolio toolbar runs past the window edge")
    }
}
