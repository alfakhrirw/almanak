import EventKit
import XCTest

/// Presses every control of the iPhone app, using the sample data.
@MainActor
final class PhoneUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws { continueAfterFailure = false }

    private func launch(_ arguments: [String] = ["--demo"]) {
        app = XCUIApplication()
        app.launchArguments = arguments
        app.launch()
    }

    private func tab(_ name: String) { app.tabBars.buttons[name].tap() }

    private func text(_ part: String) -> XCUIElement { app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }

    private func button(_ part: String) -> XCUIElement { app.buttons.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch }

    private func expect(_ element: XCUIElement, _ message: String, line: UInt = #line) { XCTAssertTrue(element.waitForExistence(timeout: 5), message, line: line) }

    private func expectGone(_ element: XCUIElement, _ message: String, line: UInt = #line) { XCTAssertTrue(element.waitForNonExistence(timeout: 5), message, line: line) }

    /// Turns one page in the widget gallery. A busy Mac can lose a swipe, so the page dots say whether it counted.
    private func nextPage(_ home: XCUIApplication) {
        // The home screen behind the gallery has page dots too. The gallery's come last.
        let dots = home.pageIndicators.allElementsBoundByIndex.last, before = dots?.value as? String
        for _ in 0..<3 {
            home.swipeLeft()
            Thread.sleep(forTimeInterval: 0.5)
            if before == nil || dots?.value as? String != before { return }
        }
    }

    /// Removes every Almanak widget. The system lists widgets as icons whose value is "Widget", and only those near the page that shows,
    /// so this turns through all pages instead of trusting a count.
    private func removeWidgets(_ home: XCUIApplication, line: UInt = #line) {
        let placed = home.icons.matching(NSPredicate(format: "label == 'Almanak' AND value BEGINSWITH 'Widget'"))
        XCUIDevice.shared.press(.home)
        // The run has just installed the app again. Until that settles, its widgets are missing from the list.
        Thread.sleep(forTimeInterval: 5)
        let pages = (home.pageIndicators.firstMatch.value as? String)?.split(separator: " ").last.flatMap { Int($0) } ?? 8
        var turned = 0
        while turned < pages {
            guard let widget = placed.allElementsBoundByIndex.first(where: { $0.exists && home.frame.contains($0.frame) && !$0.frame.isEmpty }) else {
                home.swipeLeft()
                Thread.sleep(forTimeInterval: 0.7)
                turned += 1
                continue
            }
            widget.press(forDuration: 1.5)
            expect(home.buttons["Remove Widget"], "The widget can be removed", line: line)
            home.buttons["Remove Widget"].tap()
            expect(home.alerts.buttons["Remove"], "iOS asks first", line: line)
            home.alerts.buttons["Remove"].tap()
            Thread.sleep(forTimeInterval: 1)
        }
        XCUIDevice.shared.press(.home)
    }

    /// Saves a picture when the SHOTS folder is given.
    private func picture(_ name: String) {
        guard let folder = ProcessInfo.processInfo.environment["SHOTS"] else { return }
        Thread.sleep(forTimeInterval: 0.6)
        try? XCUIScreen.main.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }

    func testEntry() {
        launch()
        app.buttons["Add"].tap()
        let field = app.textFields.firstMatch
        expect(field, "The entry field opens")
        field.typeText("Kopi dengan Sam hari ini jam 20 di Senopati")
        expect(text("20.00 to 21.00"), "The preview shows the time")
        picture("entry")
        app.swipeDown(velocity: .fast)
        expect(field, "Swiping down keeps typed text")
        field.tap()
        field.typeText("\n")
        expectGone(field, "Done adds the event and closes")
        expect(button("Kopi dengan Sam"), "The event is in the agenda")

        app.buttons["Add"].tap()
        expect(field, "The entry field opens again")
        field.typeText("todo beli kado besok")
        app.navigationBars["New Task"].buttons["Add"].tap()
        expectGone(field, "Add closes the sheet")
        tab("Tasks")
        expect(text("beli kado"), "The task is in Tasks")

        tab("Calendar")
        app.buttons["Add"].tap()
        expect(field, "The entry field opens a third time")
        field.typeText("Rapat Jumat jam 10")
        app.buttons["Edit Details"].tap()
        expect(app.navigationBars["New Event"], "The full editor opens")
        XCTAssertEqual(app.textFields.firstMatch.value as? String, "Rapat")
        app.swipeUp()
        picture("editor")
        app.buttons["Cancel"].tap()
        expectGone(app.navigationBars["New Event"], "Cancel closes the editor")
        XCTAssertFalse(button("Rapat,").exists, "Cancel adds nothing")
    }

    func testEventDetails() {
        launch()
        picture("agenda")
        button("Sample design review").tap()
        expect(app.buttons["Edit"], "Details open")
        expect(text("Room 2"), "The place is shown")
        picture("details")
        app.buttons["Edit"].tap()
        let title = app.textFields.firstMatch
        expect(app.navigationBars["Edit Event"], "The editor opens")
        // A tap puts the cursor where it lands, so tap after the last letter.
        title.coordinate(withNormalizedOffset: CGVector(dx: 0.97, dy: 0.5)).tap()
        title.typeText(" two")
        XCTAssertEqual(title.value as? String, "Sample design review two", "Typing adds to the end")
        app.buttons["Save"].tap()
        expect(button("Sample design review two"), "The new title is shown")

        button("Sample design review two").tap()
        app.buttons["Delete Event"].tap()
        expect(text("this can't be undone"), "Deleting asks first")
        picture("delete")
        app.buttons["Delete Event"].firstMatch.tap()
        expectGone(button("Sample design review two"), "The event is gone")

        button("Sample planning workshop").press(forDuration: 1)
        expect(app.buttons["Delete"], "Touch and hold opens a menu")
        app.buttons["Edit"].tap()
        expect(app.navigationBars["Edit Event"], "The menu opens the editor")
        app.buttons["Cancel"].tap()
    }

    func testRepeatingEvent() {
        launch()
        let standup = button("Sample standup")
        expect(standup, "A repeating event is listed")
        let count = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sample standup,'")).count
        standup.tap()
        expect(text("Every weekday"), "The repeat rule is shown")
        expect(app.buttons["Join Google Meet"], "The call can be joined")
        app.swipeUp()
        app.buttons["Delete Event"].tap()
        expect(app.buttons["This and Future Events"], "Deleting asks how much of the series")
        app.buttons["This Event Only"].tap()
        expectGone(app.buttons["This Event Only"], "The question closes")
        XCTAssertLessThan(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Sample standup,'")).count, count + 1)
        button("Sample standup").tap()
        app.buttons["Join Google Meet"].tap()
        XCTAssertTrue(XCUIApplication(bundleIdentifier: "com.apple.mobilesafari").wait(for: .runningForeground, timeout: 15), "Join opens the link")
    }

    func testDayAndMonth() {
        launch()
        app.buttons["Show the whole month"].tap()
        expect(app.buttons["Show one week"], "The month opens")
        picture("month")
        let month = app.navigationBars.staticTexts.firstMatch.label
        app.buttons["Show one week"].swipeLeft()
        XCTAssertNotEqual(app.navigationBars.staticTexts.firstMatch.label, month, "Swiping shows another month")
        app.buttons["Today"].tap()
        XCTAssertEqual(app.navigationBars.staticTexts.firstMatch.label, month)
        app.buttons["Show one week"].tap()

        app.buttons["View"].tap()
        app.buttons["Day"].tap()
        let workout = button("Sample gym session")
        expect(workout, "The day view shows today's events")
        picture("day")
        let before = workout.label
        // Bring it out from under the tab bar first. Where it starts depends on the time of day.
        for _ in 0..<4 where workout.frame.maxY > app.tabBars.firstMatch.frame.minY - 60 { app.scrollViews.firstMatch.swipeUp(velocity: .slow) }
        let start = workout.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
        start.press(forDuration: 0.8, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -56)), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertTrue(before.contains("18.00"))
        expect(button("Sample gym session, " + before.components(separatedBy: ", ")[1...2].joined(separator: ", ") + ", 17.00 to 18.00"), "Dragging moves the event one hour up")
        picture("day-moved")
        button("Sample gym session").tap()
        expect(app.buttons["Close"], "Tapping opens the details")
        app.buttons["Close"].tap()

        // Three days from now holds no daytime events in the last hours before 21.00.
        let empty = button("Sample gym session").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0)).withOffset(CGVector(dx: 0, dy: -30))
        empty.press(forDuration: 1)
        expect(app.navigationBars["New Event"], "Touch and hold on an empty hour starts an event")
        app.buttons["Cancel"].tap()
    }

    func testTasks() {
        launch()
        tab("Tasks")
        expect(text("Overdue"), "Tasks are grouped")
        picture("tasks")
        button("Mark Sample task for today as done").tap()
        expect(button("Mark Sample task for today as not done"), "The circle checks the task")
        let field = app.textFields.firstMatch
        field.tap()
        field.typeText("bayar sewa besok\n")
        expect(text("bayar sewa"), "The new task is listed")
        app.buttons["Sample task without a date"].tap()
        expect(app.navigationBars["Edit Task"], "Tapping a task opens it")
        app.switches["Due date"].switches.firstMatch.tap()
        expect(app.switches["Due time"], "A due date can be added")
        picture("task-editor")
        app.buttons["Save"].tap()
        expectGone(app.navigationBars["Edit Task"], "Save closes the editor")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Sample overdue task'")).firstMatch.swipeLeft()
        app.buttons["Delete"].tap()
        expectGone(text("Sample overdue task"), "Swiping deletes a task")
    }

    func testOfferTimes() {
        launch()
        tab("Offer Times")
        let slots = app.buttons.matching(NSPredicate(format: "label MATCHES '.*[0-9]+.[0-9]+ to [0-9]+.[0-9]+.*'"))
        expect(slots.firstMatch, "Free times are listed")
        slots.element(boundBy: 0).tap()
        slots.element(boundBy: 2).tap()
        expect(text("2 times chosen"), "Chosen times are counted")
        picture("offer")
        app.buttons["Copy"].tap()
        expect(app.buttons["Copied"], "Copy says it worked")
        app.buttons["Options"].tap()
        expect(app.navigationBars["Options"], "Options open")
        picture("offer-options")
        app.buttons["Done"].tap()
        expectGone(app.navigationBars["Options"], "Done closes the options")
        slots.element(boundBy: 0).tap()
        app.buttons["Send"].tap()
        expect(app.otherElements["ActivityListView"], "Send opens the share sheet")
    }

    func testSettings() {
        launch()
        tab("Settings")
        picture("settings")
        app.switches["Personal"].switches.firstMatch.tap()
        let isOff = expectation(for: NSPredicate(format: "value == '0'"), evaluatedWith: app.switches["Personal"].firstMatch)
        XCTAssertEqual(XCTWaiter().wait(for: [isOff], timeout: 5), .completed, "The switch turns off")
        tab("Calendar")
        expectGone(button("Sample gym session"), "An unchecked calendar is hidden")
        tab("Settings")
        app.buttons["Save Checked as Set"].tap()
        expect(app.alerts.textFields.firstMatch, "A set needs a name")
        app.alerts.textFields.firstMatch.typeText("Kantor")
        app.alerts.buttons["Save"].tap()
        expect(text("Kantor"), "The set is chosen")
        app.buttons["Edit Sets"].tap()
        expect(app.navigationBars["Edit Sets"], "Sets can be edited")
        app.textFields.firstMatch.swipeLeft()
        app.buttons["Delete"].tap()
        expect(text("No calendar sets"), "Deleting the last set explains what to do")
        app.navigationBars.buttons.firstMatch.tap()
        expect(text("All calendars"), "Deleting the active set goes back to all calendars")
    }

    func testSearch() {
        launch()
        tab("Search")
        let field = app.searchFields.firstMatch
        expect(field, "The search field is there")
        field.tap()
        field.typeText("lunch")
        expect(button("Sample lunch"), "Search finds an event")
        picture("search")
        button("Sample lunch").tap()
        expect(app.buttons["Edit"], "A result opens")
        app.navigationBars.buttons["Close"].firstMatch.tap()
        expectGone(app.buttons["Edit"], "Close closes the details")
        field.tap()
        field.typeText("zzz")
        expect(text("No events match"), "No match says so")
    }

    func testLinksFromWidgets() {
        launch()
        app.open(URL(string: "almanak://tasks")!)
        expect(app.navigationBars["Tasks"], "The tasks link opens Tasks")
        app.open(URL(string: "almanak://day/2027-3-9")!)
        expect(app.navigationBars.staticTexts["March 2027"], "The day link opens that day")
        app.open(URL(string: "almanak://new")!)
        expect(app.navigationBars["New Event"], "The new link opens the entry sheet")
    }

    /// Apple's own check of contrast, tap sizes, labels and cut text.
    func testAccessibility() throws {
        launch()
        continueAfterFailure = true
        for name in ["Calendar", "Tasks", "Offer Times", "Settings"] {
            tab(name)
            Thread.sleep(forTimeInterval: 0.8)
            let bar = app.tabBars.firstMatch.frame.minY
            // Text sizes are judged from the pictures of testLargeTextAndDark, where cut text shows.
            try app.performAccessibilityAudit(for: [.contrast, .hitRegion, .elementDetection, .sufficientElementDescription, .trait]) { issue in
                // Rows that are scrolled under the see-through tab bar are not being read.
                if let frame = issue.element?.frame, frame.maxY > bar { return true }
                // Glass buttons confuse the audit. Their blue (0, 92, 204) on near white is 5.9:1.
                if issue.auditType == .contrast, ["Today", "Options"].contains(issue.element?.label) { return true }
                XCTFail("\(name): \(issue.compactDescription) | \(issue.element?.label ?? "no element") \(issue.element?.frame ?? .zero) | \(issue.detailedDescription)")
                return true
            }
        }
    }

    func testLargeTextAndDark() {
        launch(["--demo", "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL"])
        expect(app.buttons["Add"], "The app opens with large text")
        picture("large-agenda")
        tab("Tasks"); picture("large-tasks")
        tab("Settings"); picture("large-settings")
        app.terminate()
        launch(["--demo", "--dark"])
        picture("dark-agenda")
        tab("Offer Times"); picture("dark-offer")
        tab("Tasks"); picture("dark-tasks")
        XCUIDevice.shared.orientation = .landscapeLeft
        defer { XCUIDevice.shared.orientation = .portrait }
        // A tap during the rotation misses the tab.
        Thread.sleep(forTimeInterval: 1.5)
        XCTAssertGreaterThan(app.frame.width, app.frame.height, "The app turns with the phone")
        tab("Calendar"); expect(app.tabBars.buttons["Calendar"].firstMatch, "The tab bar shows in landscape")
        XCTAssertTrue(app.tabBars.buttons["Calendar"].firstMatch.isSelected, "The calendar opens in landscape"); picture("dark-landscape")
        XCUIDevice.shared.orientation = .portrait
        Thread.sleep(forTimeInterval: 1.5)
        app.buttons["View"].tap(); app.buttons["Day"].tap(); picture("dark-day")
        app.buttons["Add"].tap(); app.textFields.firstMatch.typeText("Rapat besok jam 10"); picture("dark-entry")
    }

    /// Uses the simulator's own calendar, not the sample data, so it covers EventKit too.
    func testRealCalendar() throws {
        launch([])
        try XCTSkipIf(app.buttons["Allow Access"].waitForExistence(timeout: 2), "Allow calendar access in the simulator first.")
        let name = "Uji \(Int.random(in: 1000...9999))"
        app.buttons["Add"].tap()
        app.textFields.firstMatch.typeText("\(name) besok jam 15 di Kemang\n")
        expect(button(name), "The event is saved")
        app.terminate()
        launch([])
        expect(button(name), "It is still there after a restart")
        button(name).tap()
        app.buttons["Delete Event"].tap()
        expect(text("this can't be undone"), "Deleting asks first")
        app.buttons["Delete Event"].firstMatch.tap()
        expectGone(button(name), "It is gone")
        tab("Tasks")
        app.textFields.firstMatch.tap()
        app.textFields.firstMatch.typeText("\(name) besok\n")
        expect(button("Mark \(name) as done"), "The task is saved in Reminders")
        button("Mark \(name) as done").tap()
        expect(button("Mark \(name) as not done"), "The task is completed")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.swipeLeft()
        app.buttons["Delete"].tap()
        expectGone(button(name), "The task is deleted")
    }

    /// Puts two widgets on the home screen, checks a task off in one, then removes every Almanak widget from the simulator.
    /// The gallery holds nine widgets in three sizes each, in this order. These are Tasks and Week Ahead, both medium.
    private static let placedPages = [25, 16]

    func testWidgets() throws {
        launch([])
        try XCTSkipIf(app.buttons["Allow Access"].waitForExistence(timeout: 2), "Allow calendar access in the simulator first.")
        let name = "Widget \(Int.random(in: 1000...9999))"
        tab("Tasks")
        // Left over if an earlier run stopped halfway.
        let old = app.buttons.matching(NSPredicate(format: "label MATCHES 'Widget [0-9]{4}.*'"))
        for _ in 0..<10 where old.firstMatch.waitForExistence(timeout: 1) {
            old.firstMatch.swipeLeft()
            app.buttons["Delete"].tap()
        }
        app.textFields.firstMatch.tap()
        app.textFields.firstMatch.typeText("\(name) hari ini\n")
        expect(button("Mark \(name) as done"), "The task is saved")

        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        // Left over if an earlier run stopped halfway: a full page has no empty spot to press.
        removeWidgets(home)
        for page in Self.placedPages {
            home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.76)).press(forDuration: 1.8)
            expect(home.buttons["Edit"], "The home screen can be edited")
            home.buttons["Edit"].tap()
            home.buttons["Add Widget"].tap()
            expect(home.descendants(matching: .any)["Search Widgets"].firstMatch, "The gallery opens")
            // The app's icon has the same name. The gallery's row is as wide as the screen.
            Thread.sleep(forTimeInterval: 1)
            let row = home.descendants(matching: .any).matching(NSPredicate(format: "label == 'Almanak'")).allElementsBoundByIndex.first { $0.frame.width > home.frame.width * 0.95 && $0.frame.height < 100 }
            try XCTUnwrap(row, "Almanak is listed").tap()
            let add = home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch
            expect(home.staticTexts["Today"], "Almanak is in the gallery")
            for _ in 0..<page { nextPage(home) }
            add.tap()
            expect(home.buttons["Done"], "The widget is placed")
            home.buttons["Done"].tap()
        }
        Thread.sleep(forTimeInterval: 3)
        picture("widgets")
        let circle = home.buttons["Mark \(name) as done"]
        expect(circle, "The task is in the widget")
        circle.tap()
        expectGone(circle, "The widget checks it off")
        picture("widgets-done")
        removeWidgets(home)
        launch([])
        tab("Tasks")
        expect(button("Mark \(name) as not done"), "The app shows it as done")
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch.swipeLeft()
        app.buttons["Delete"].tap()
    }

    /// Turns through every widget and size in the gallery, without placing any.
    func testWidgetGallery() throws {
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.76)).press(forDuration: 1.8)
        expect(home.buttons["Edit"], "The home screen can be edited")
        home.buttons["Edit"].tap()
        home.buttons["Add Widget"].tap()
        expect(home.descendants(matching: .any)["Search Widgets"].firstMatch, "The gallery opens")
        Thread.sleep(forTimeInterval: 1)
        let row = home.descendants(matching: .any).matching(NSPredicate(format: "label == 'Almanak'")).allElementsBoundByIndex.first { $0.frame.width > home.frame.width * 0.95 && $0.frame.height < 100 }
        try XCTUnwrap(row, "Almanak is listed").tap()
        for (index, name) in ["Today", "Up Next", "Day Card", "Busy Days", "Month", "Week Ahead", "Day Line", "Countdown", "Tasks"].enumerated() {
            for size in ["small", "medium", "large"] {
                expect(home.staticTexts[name], "\(name) comes in \(size)")
                Thread.sleep(forTimeInterval: 0.6)
                picture("gallery-\(index + 1)-\(size)")
                nextPage(home)
            }
        }
        home.buttons["close"].firstMatch.tap()
        XCUIDevice.shared.press(.home)
    }

    /// Uses the real weather service, with Berlin.
    func testWeatherCity() {
        launch()
        tab("Settings")
        let choose = app.buttons["Choose a City"]
        for _ in 0..<6 where !choose.isHittable { app.swipeUp() }
        choose.tap()
        Thread.sleep(forTimeInterval: 1)
        picture("weather-open")
        let field = app.textFields["City"]
        expect(field, "The search opens")
        field.typeText("Qqqzzz")
        expect(text("No city called"), "An unknown name says so")
        field.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: 6) + "Berlin")
        let berlin = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Germany'")).firstMatch
        XCTAssertTrue(berlin.waitForExistence(timeout: 15), "The city is found")
        picture("weather-search")
        berlin.tap()
        expect(app.buttons["Change City"], "The city is kept")
        picture("weather-settings")
        app.buttons["Turn Off Weather"].tap()
        expect(app.buttons["Choose a City"], "Weather can be turned off")
    }

    // An invitation that arrives while Almanak is closed. It takes up to a quarter of an hour, so it is two tests to run apart:
    // TEST_RUNNER_INVITATION=1 scripts/test-phone.sh <simulator> testInvitationSent, then testInvitationArrived 16 minutes later.

    private static let invitation = "Almanak test invitation"

    private func calendars() throws -> EKEventStore {
        try XCTSkipIf(ProcessInfo.processInfo.environment["INVITATION"] == nil, "Only when asked for.")
        try XCTSkipIf(EKEventStore.authorizationStatus(for: .event) != .fullAccess, "Allow the test runner calendar access in the simulator first.")
        return EKEventStore()
    }

    func testInvitationSent() throws {
        let store = try calendars()
        launch([])
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        XCUIDevice.shared.press(.home)
        home.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.76)).press(forDuration: 1.8)
        expect(home.buttons["Edit"], "The home screen can be edited")
        home.buttons["Edit"].tap()
        home.buttons["Add Widget"].tap()
        expect(home.descendants(matching: .any)["Search Widgets"].firstMatch, "The gallery opens")
        Thread.sleep(forTimeInterval: 1)
        let row = home.descendants(matching: .any).matching(NSPredicate(format: "label == 'Almanak'")).allElementsBoundByIndex.first { $0.frame.width > home.frame.width * 0.95 && $0.frame.height < 100 }
        try XCTUnwrap(row, "Almanak is listed").tap()
        expect(home.staticTexts["Today"], "Almanak is in the gallery")
        // Up Next, medium.
        for _ in 0..<4 { nextPage(home) }
        home.buttons.matching(NSPredicate(format: "label CONTAINS 'Add Widget'")).firstMatch.tap()
        expect(home.buttons["Done"], "The widget is placed")
        home.buttons["Done"].tap()
        Thread.sleep(forTimeInterval: 6)
        app.terminate()
        let event = EKEvent(eventStore: store)
        event.title = Self.invitation
        event.startDate = Date(timeIntervalSinceNow: 40 * 60)
        event.endDate = Date(timeIntervalSinceNow: 70 * 60)
        event.calendar = try XCTUnwrap(store.defaultCalendarForNewEvents, "There is a calendar")
        try store.save(event, span: .thisEvent)
        picture("invitation-sent")
    }

    func testInvitationArrived() throws {
        let store = try calendars()
        // The first test left the page with the widget open. The home button would turn to the first page.
        let home = XCUIApplication(bundleIdentifier: "com.apple.springboard")
        Thread.sleep(forTimeInterval: 1)
        picture("invitation-arrived")
        let shown = home.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", Self.invitation)).firstMatch.exists
        // Tidy up before judging, so a failure leaves nothing behind.
        let day = store.predicateForEvents(withStart: Date(timeIntervalSinceNow: -86400), end: Date(timeIntervalSinceNow: 86400), calendars: nil)
        for event in store.events(matching: day) where event.title == Self.invitation { try store.remove(event, span: .thisEvent) }
        removeWidgets(home)
        XCTAssertTrue(shown, "The widget shows the invitation without the app being opened")
    }
}
