import XCTest

/// Presses every control of the iPad window, using the sample data. Run it on an iPad simulator.
@MainActor
final class PadUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        try XCTSkipIf(UIDevice.current.userInterfaceIdiom != .pad, "Only for iPad.")
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    private func launch(_ arguments: [String] = ["--demo"]) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private func button(_ part: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }
    private func text(_ part: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }
    private func expect(_ element: XCUIElement, _ message: String, line: UInt = #line) { XCTAssertTrue(element.waitForExistence(timeout: 5), message, line: line) }
    private func expectGone(_ element: XCUIElement, _ message: String, line: UInt = #line) { XCTAssertTrue(element.waitForNonExistence(timeout: 5), message, line: line) }

    private func picture(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        Thread.sleep(forTimeInterval: 0.8)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent("pad-" + name + ".png"))
    }

    private func view(_ name: String, line: UInt = #line) {
        let segment = app.segmentedControls.buttons[name]
        expect(segment, "\(name) is in the switcher", line: line)
        segment.tap()
    }

    func testPadViews() {
        launch()
        expect(button("Sample design review"), "The week opens first")
        picture("week")
        for (name, sign) in [("Month", "Sample busy day 1"), ("Agenda", "Sample lunch"), ("Day", "Sample one-to-one"), ("Week", "Sample planning workshop")] {
            view(name)
            expect(button(sign), "\(name) shows its events")
            picture(name.lowercased())
        }
        app.buttons["Next"].tap()
        expect(button("Sample busy day 1"), "Next shows next week")
        app.buttons["Previous"].tap()
        expect(button("Sample design review"), "Previous comes back")
        app.swipeLeft(velocity: .fast)
        expect(button("Sample busy day 1"), "Swiping shows next week")
        app.buttons["Today"].tap()
        expect(button("Sample design review"), "Today comes back")
        view("Month")
        XCUIDevice.shared.orientation = .portrait
        expectGone(text("Calendar set"), "Held upright, the sidebar makes room")
        XCTAssertTrue(app.buttons["Show Tasks"].exists, "Turning the iPad leaves the tasks closed")
        expect(app.staticTexts[Date.now.formatted(.dateTime.month(.wide).year())], "The month is named without the sidebar")
        picture("month-portrait")
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch.tap()
        expect(text("Calendar set"), "Its button brings it back")
        picture("sidebar-portrait")
        app.buttons.matching(NSPredicate(format: "label CONTAINS[c] 'sidebar' OR identifier CONTAINS[c] 'sidebar'")).firstMatch.tap()
        view("Week")
        picture("week-portrait")
        launch(["--demo", "--dark"])
        XCUIDevice.shared.orientation = .landscapeLeft
        picture("week-dark")
    }

    func testPadEvents() {
        launch()
        let workshop = button("Sample planning workshop")
        expect(workshop, "The week shows tomorrow's workshop")
        let before = workshop.label, frame = workshop.frame
        // Two hours earlier, touched and held first.
        let start = workshop.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.press(forDuration: 0.7, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -112)))
        picture("dragged")
        XCTAssertTrue(workshop.waitForExistence(timeout: 5))
        let isQuickEnough = workshop.label.contains("11.30")
        if !isQuickEnough {
            start.press(forDuration: 0.8, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -112)), withVelocity: .slow, thenHoldForDuration: 0.3)
            picture("dragged-slowly")
        }
        XCTAssertTrue(workshop.label.contains("11.30"), "It moved two hours: \(before) to \(workshop.label)")
        let sample = button("Sample gym session"), day = sample.label
        let from = sample.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        from.press(forDuration: 0.7, thenDragTo: from.withOffset(CGVector(dx: frame.width + 5, dy: 0)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertNotEqual(sample.label, day, "It moved to another day")
        picture("moved")

        workshop.tap()
        expect(app.buttons["Edit"], "Details open")
        picture("details")
        app.buttons["Edit"].tap()
        expect(app.navigationBars["Edit Event"], "The editor opens")
        app.buttons["Cancel"].tap()

        view("Month")
        let trip = button("Sample trip")
        expect(trip, "The month shows the trip")
        let old = trip.label, bar = trip.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
        bar.press(forDuration: 0.7, thenDragTo: bar.withOffset(CGVector(dx: 0, dy: -110)))
        Thread.sleep(forTimeInterval: 1)
        XCTAssertNotEqual(button("Sample trip").label, old, "It moved to another week")
        picture("month-moved")
        XCTAssertTrue(isQuickEnough, "A quick drag moves an event too, not only a slow one")
    }

    func testPadPanels() {
        launch()
        app.buttons["Show Tasks"].tap()
        expect(text("Sample overdue task"), "The tasks open at the side")
        picture("tasks")
        XCUIDevice.shared.orientation = .portrait
        view("Month")
        picture("tasks-portrait")
        view("Week")
        XCUIDevice.shared.orientation = .landscapeLeft
        app.buttons["Hide Tasks"].tap()
        expect(app.buttons["Show Tasks"], "The tasks close")

        app.buttons["Add"].firstMatch.tap()
        // By name: the tasks panel has a field of its own.
        let field = app.textFields["New event or task"]
        expect(field, "The entry field opens")
        field.typeText("Kopi dengan Sam hari ini jam 16")
        picture("entry")
        field.typeText("\n")
        expect(button("Kopi dengan Sam"), "The event is in the week")

        app.buttons["Offer Times"].tap()
        expect(app.buttons["Options"], "Offer Times opens")
        picture("offer")
        app.buttons["Close"].tap()

        app.buttons["Settings"].tap()
        expect(app.navigationBars["Settings"], "Settings open")
        picture("settings")
        app.buttons["Close"].tap()

        let work = app.switches["Work"].firstMatch
        expect(work, "The calendars are at the side")
        work.switches.firstMatch.exists ? work.switches.firstMatch.tap() : work.tap()
        expectGone(button("Sample design review"), "Turning a calendar off hides its events")

        let search = app.searchFields.firstMatch
        if !search.exists { app.buttons["Search"].firstMatch.tap() }
        search.tap()
        search.typeText("gym")
        expect(button("Sample gym session"), "Search finds an event")
        expectGone(app.segmentedControls.firstMatch, "The switcher makes room for the search field")
        picture("search")
    }
}
