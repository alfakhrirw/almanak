#if DEBUG
import AlmanakCore
import SwiftUI

/// Debug builds only: `Almanak --demo --self-check <folder>` drives the app's own windows
/// with sample data, prints a PASS or FAIL line per check and saves pictures of each screen.
/// Add `--more` for the second half: keyboard use, event details, dragging to create, sets and the menu bar item.
@MainActor
enum SelfCheck {
    private static var folder = URL(fileURLWithPath: "/")
    private static var failures = 0
    private static var model: AppModel { .shared }

    static func startIfAsked() {
        guard let index = CommandLine.arguments.firstIndex(of: "--self-check"), CommandLine.arguments.indices.contains(index + 1) else { return }
        guard model.isDemo else { print("FAIL the self-check needs --demo"); exit(1) }
        folder = URL(fileURLWithPath: CommandLine.arguments[index + 1])
        setvbuf(stdout, nil, _IOLBF, 0)
        Task { await (CommandLine.arguments.contains("--more") ? runMore() : run()); print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED"); exit(failures == 0 ? 0 : 1) }
    }

    private static func check(_ name: String, _ passed: Bool, _ detail: String = "") {
        if !passed { failures += 1 }
        print("\(passed ? "PASS" : "FAIL") \(name)\(detail.isEmpty ? "" : ": \(detail)")\(passed || NSApp.isActive ? "" : " [another app was in front, so clicks and keys may not count]")")
    }

    /// Waits up to three seconds for a window, which can take a while to open on a busy Mac.
    private static func waitForWindow(_ match: (NSWindow) -> Bool) async -> (window: NSWindow?, detail: String) {
        let start = Date.now
        while Date.now.timeIntervalSince(start) < 3 {
            if let window = NSApp.windows.first(where: { $0.isVisible && match($0) }) { return (window, String(format: "after %.1f s", Date.now.timeIntervalSince(start))) }
            await pause(50)
        }
        return (nil, "not open after 3 s")
    }

    private static func pause(_ milliseconds: Int = 250) async { try? await Task.sleep(for: .milliseconds(milliseconds)) }

    private static var main: NSWindow? { NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("main") == true } }

    private static func picture(_ window: NSWindow?, _ name: String) {
        guard let view = window?.contentView?.superview ?? window?.contentView, let image = view.bitmapImageRepForCachingDisplay(in: view.bounds) else { check("picture \(name)", false, "no window"); return }
        view.cacheDisplay(in: view.bounds, to: image)
        try? image.representation(using: .png, properties: [:])?.write(to: folder.appendingPathComponent("\(name).png"))
    }

    /// A point in the day view's grid, which is an AppKit scroll view 24 hours tall. Scrolls it into view first.
    private static func gridPoint(hour: Double, across: Double, _ window: NSWindow) async -> CGPoint? {
        guard let scroll = window.contentView?.firstDescendant(NSScrollView.self, where: { ($0.documentView?.frame.height ?? 0) > 1200 && $0.frame.width > 400 }),
              let document = scroll.documentView else { return nil }
        let y = 8 + CGFloat(hour) * 52
        let point = CGPoint(x: 58 + (document.bounds.width - 58) * across, y: document.isFlipped ? y : document.bounds.height - y)
        document.scrollToVisible(CGRect(x: point.x, y: point.y - 120, width: 1, height: 240))
        await pause(300)
        return document.convert(point, to: nil)
    }

    private static func mouse(_ type: NSEvent.EventType, _ point: CGPoint, _ window: NSWindow, clicks: Int = 1) {
        let event = NSEvent.mouseEvent(with: type, location: point, modifierFlags: [], timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, eventNumber: 0, clickCount: clicks, pressure: type == .leftMouseUp ? 0 : 1)
        event.map { NSApp.postEvent($0, atStart: false) }
    }

    private static func click(_ point: CGPoint, _ window: NSWindow, count: Int = 1) async {
        for number in 1...count {
            mouse(.leftMouseDown, point, window, clicks: number); await pause(30)
            mouse(.leftMouseUp, point, window, clicks: number); await pause(30)
        }
        await pause()
    }

    private static func drag(_ from: CGPoint, by offset: CGSize, _ window: NSWindow) async {
        mouse(.leftMouseDown, from, window); await pause(40)
        for step in 1...8 {
            let part = CGFloat(step) / 8
            mouse(.leftMouseDragged, CGPoint(x: from.x + offset.width * part, y: from.y + offset.height * part), window); await pause(25)
        }
        mouse(.leftMouseUp, CGPoint(x: from.x + offset.width, y: from.y + offset.height), window)
        await pause()
    }

    /// Clicks a point measured from the window's top left corner, as in the saved pictures.
    private static func click(x: CGFloat, top: CGFloat, _ window: NSWindow) async {
        await click(CGPoint(x: x, y: window.frame.height - top), window)
    }

    /// Built from a system key event, so letters and modifiers look the same as from a real keyboard. It is only sent to this app.
    private static func keyEvent(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags, _ window: NSWindow, up: Bool = false) -> NSEvent {
        let real = NSEvent(cgEvent: systemKey(code, modifiers, up: up))!
        return NSEvent.keyEvent(with: real.type, location: .zero, modifierFlags: modifiers, timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber, context: nil, characters: real.characters ?? "", charactersIgnoringModifiers: real.charactersIgnoringModifiers ?? "", isARepeat: false, keyCode: code)!
    }

    private static func systemKey(_ code: UInt16, _ modifiers: NSEvent.ModifierFlags, up: Bool = false) -> CGEvent {
        let key = CGEvent(keyboardEventSource: nil, virtualKey: code, keyDown: !up)!
        key.flags = CGEventFlags(rawValue: UInt64(modifiers.rawValue))
        return key
    }

    private static func press(_ characters: String, _ code: UInt16, _ window: NSWindow) async {
        NSApp.postEvent(keyEvent(code, [], window), atStart: false)
        NSApp.postEvent(keyEvent(code, [], window, up: true), atStart: false)
        await pause(300)
    }

    private static func shortcut(_ characters: String, _ code: UInt16, _ modifiers: NSEvent.ModifierFlags, _ window: NSWindow, menu: Bool = true) async {
        if !menu { NSApp.postEvent(keyEvent(code, modifiers, window), atStart: false); await pause(300); return }
        if NSApp.mainMenu?.performKeyEquivalent(with: NSEvent(cgEvent: systemKey(code, modifiers))!) != true { check("shortcut \(characters) is in a menu", false) }
        await pause(300)
    }

    private static func enter(_ text: String, _ window: NSWindow?) async {
        (window?.firstResponder as? NSTextView)?.insertText(text, replacementRange: NSRange(location: NSNotFound, length: 0))
        await pause(250)
    }

    /// WCAG contrast of the app's text colors on the backgrounds they are used on.
    private static func checkContrast() {
        for scheme in [ColorScheme.light, .dark] {
            var environment = EnvironmentValues()
            environment.colorScheme = scheme
            func rgb(_ color: Color, over base: [Double]? = nil) -> [Double] {
                let value = color.resolve(in: environment), alpha = Double(value.opacity)
                return zip([value.red, value.green, value.blue].map(Double.init), base ?? [0, 0, 0]).map { $0 * alpha + $1 * (1 - alpha) }
            }
            func luminance(_ color: [Double]) -> Double {
                let linear = color.map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
                return 0.2126 * linear[0] + 0.7152 * linear[1] + 0.0722 * linear[2]
            }
            func ratio(_ text: Color, on background: [Double]) -> Double {
                let a = luminance(rgb(text, over: background)), b = luminance(background)
                return (max(a, b) + 0.05) / (min(a, b) + 0.05)
            }
            // Measured from the saved pictures: the content background, the sidebar, and the selected day in the mini month.
            let backgrounds: [[Double]] = (scheme == .light ? [255, 246, 228, 206] : [30, 40, 58, 77]).map { Array(repeating: $0 / 255, count: 3) }
            var lowest: [(String, Double, Double)] = []
            for (name, color) in [("gray text", Color.quiet), ("today", .today), ("error text", .problem)] {
                lowest.append((name, backgrounds.map { ratio(color, on: $0) }.min()!, 4.5))
            }
            lowest.append(("large today numeral on the calendar", backgrounds.prefix(2).map { ratio(.accentColor, on: $0) }.min()!, 3))
            let tints = model.sources.map { rgb($0.color.opacity(0.24), over: backgrounds[0]) } + [rgb(.black.opacity(0.24), over: backgrounds[0]), rgb(.white.opacity(0.24), over: backgrounds[0])]
            lowest.append(("event title on its color", tints.map { ratio(.primary, on: $0) }.min()!, 4.5))
            for (name, value, needed) in lowest { check("contrast, \(scheme), \(name)", value >= needed, String(format: "%.1f, needs %.1f", value, needed)) }
        }
    }

    private static func named(_ title: String) -> CalendarEvent? { model.events.first { $0.title == title } }

    private static func run() async {
        await pause(1200)
        NSApp.appearance = NSAppearance(named: .aqua)
        NSApp.activate(ignoringOtherApps: true)
        guard let window = main else { check("main window opens", false); return }
        window.setContentSize(NSSize(width: 1180, height: 760))
        await pause(600)
        check("main window opens", true)
        checkContrast()
        var opened: [URL] = []
        model.openURL = { opened.append($0) }

        // Toolbar, by position in the 1180 point wide window.
        await click(x: 742, top: 25, window); check("toolbar: Month", model.mode == .month)
        await click(x: 806, top: 25, window); check("toolbar: Agenda", model.mode == .agenda)
        await click(x: 678, top: 25, window); check("toolbar: Week", model.mode == .week)
        let today = model.selectedDate
        await click(x: 348, top: 25, window); check("toolbar: Next", model.selectedDate == model.day(7, after: today))
        await click(x: 304, top: 25, window); check("toolbar: Today", model.selectedDate == today)
        await click(x: 260, top: 25, window); check("toolbar: Previous", model.selectedDate == model.day(-7, after: today))
        model.goToToday(); await pause()
        await click(x: 899, top: 25, window); check("toolbar: Tasks", model.showsTasks)
        model.showsTasks = false; await pause(500)
        await click(x: 938, top: 25, window)
        let (offers, offersDetail) = await waitForWindow { $0.identifier?.rawValue.hasPrefix("availability") == true }
        check("toolbar: Offer Times", offers != nil, offersDetail)
        offers?.close()
        window.makeKeyAndOrderFront(nil); await pause()

        // Sidebar.
        let grid = model.monthGrid
        await click(x: 29 + 30.3 * 3, top: 108 + 27 * 2, window); check("mini month: a day", model.selectedDate == grid[17])
        model.goToToday(); await pause()
        await click(x: 23, top: 388, window); check("sidebar: unchecking a calendar hides it", !model.isVisible("work"))
        model.setVisible("work", true)

        // Menu shortcuts.
        for (index, code) in [UInt16(18), 19, 20, 21].enumerated() {
            await shortcut("\(index + 1)", code, .command, window)
            check("shortcut ⌘\(index + 1)", model.mode == ViewMode.allCases[index])
        }
        model.mode = .week
        await shortcut("]", 30, .command, window); check("shortcut ⌘]", model.selectedDate == model.day(7, after: today))
        await shortcut("t", 17, .command, window); check("shortcut ⌘T", model.selectedDate == today)
        await shortcut("j", 38, [.command, .shift], window); check("shortcut ⇧⌘J opens the next call", opened.last != nil && opened.last == model.nextMeeting?.link?.url)
        await shortcut("n", 45, [.command, .option], window)
        check("shortcut ⌥⌘N opens the task editor", window.attachedSheet != nil)
        if let sheet = window.attachedSheet {
            await enter("Sample typed task", sheet); picture(sheet, "light-task-editor")
            await press("\r", 36, sheet); await pause(500)
            check("task editor: Return saves", model.tasks.contains { $0.title == "Sample typed task" } && model.editor == nil)
        }
        await shortcut("n", 45, [.command, .shift], window); check("shortcut ⇧⌘N opens the event editor", window.attachedSheet != nil)
        if let sheet = window.attachedSheet { await press("\u{1b}", 53, sheet); await pause(500) }
        check("event editor: Escape cancels", model.editor == nil && window.attachedSheet == nil)

        for mode in ViewMode.allCases {
            model.mode = mode
            await pause(500)
            picture(window, "light-\(mode.rawValue)")
        }

        model.mode = .day
        await pause(500)
        if let review = named("Sample design review"), let point = await gridPoint(hour: 13.6, across: 0.25, window) {
            await drag(point, by: CGSize(width: 0, height: -52), window)
            let moved = named("Sample design review")
            check("dragging an event down one hour moves it", moved?.start == review.start.addingTimeInterval(3600) && moved?.end == review.end.addingTimeInterval(3600), "\(moved?.start.timeText ?? "missing")")
        } else { check("event is on screen for dragging", false) }

        if let before = named("Sample design review"), let point = await gridPoint(hour: 15.45, across: 0.25, window) {
            await drag(point, by: CGSize(width: 0, height: -26), window)
            check("dragging the bottom edge extends it 30 minutes", named("Sample design review")?.end == before.end.addingTimeInterval(1800), "\(named("Sample design review")?.end.timeText ?? "missing")")
        }

        if let point = await gridPoint(hour: 14.75, across: 0.25, window) {
            await click(point, window)
            check("clicking an event opens its details", model.openEventKey != nil)
            await pause(400)
            if let popover = NSApp.windows.first(where: { String(describing: type(of: $0)).contains("Popover") && $0.isVisible }) { picture(popover, "light-details") }
            model.openEventKey = nil
            await pause(500)
        }

        if let gym = named("Sample gym session"), let point = await gridPoint(hour: 20.2, across: 0.5, window) {
            await click(point, window, count: 2)
            if case .event(let draft)? = model.editor {
                check("double-clicking an empty slot starts an event there", draft.start == gym.end.addingTimeInterval(3600), draft.start.timeText)
            } else { check("double-clicking an empty slot starts an event there", false, "no editor") }
            await pause(500)
            if let sheet = window.attachedSheet {
                await enter("Sample typed event", sheet)
                picture(sheet, "light-editor")
                await press("\r", 36, sheet); await pause(500)
            }
            check("event editor: Return saves", named("Sample typed event") != nil && model.editor == nil)
            if let typed = named("Sample typed event") {
                model.requestDelete(typed); await pause(500)
                if let sheet = window.attachedSheet { picture(sheet, "light-delete"); await click(CGPoint(x: sheet.frame.width - 71, y: 30), sheet) }
                await pause(400)
                check("deleting asks first, then deletes", named("Sample typed event") == nil && model.pending == nil)
            }
        }

        if let standup = model.events.first(where: { $0.isRecurring && model.calendar.isDate($0.start, inSameDayAs: model.now) }) {
            model.move(standup, start: standup.start.addingTimeInterval(900), end: standup.end.addingTimeInterval(900))
            await pause(500)
            check("moving a repeating event asks about the series", model.pending != nil && window.attachedSheet != nil)
            window.attachedSheet.map { picture($0, "light-series-question") }
            if let sheet = window.attachedSheet { await click(CGPoint(x: sheet.frame.width / 2, y: 98), sheet) }
            await pause(500)
            check("This Event Only moves one event", model.events.filter { $0.title == standup.title && $0.start == standup.start.addingTimeInterval(900) }.count == 1 && model.pending == nil)
        }

        QuickEntryPanel.toggle()
        await pause(500)
        if let panel = NSApp.windows.first(where: { $0 is QuickEntryPanel }) {
            check("quick entry is ready to type in", panel.isKeyWindow && panel.firstResponder is NSTextView, "key: \(panel.isKeyWindow), focus: \(panel.firstResponder.map { String(describing: type(of: $0)) } ?? "none")")
            (panel.firstResponder as? NSTextView)?.insertText("Kopi dengan Rani besok jam 3 di Kemang /work", replacementRange: NSRange(location: NSNotFound, length: 0))
            await pause(400)
            picture(panel, "light-quick-entry")
            (panel.firstResponder as? NSTextView)?.doCommand(by: #selector(NSResponder.insertNewline(_:)))
            await pause(600)
            let added = named("Kopi dengan Rani")
            check("quick entry adds the typed event", added.map { model.calendar.component(.hour, from: $0.start) == 15 && $0.location == "Kemang" && $0.sourceID == "work" } ?? false)
            check("quick entry closes after adding", !NSApp.windows.contains { $0 is QuickEntryPanel && $0.isVisible })
        } else { check("quick entry opens", false) }

        model.goToToday()
        model.showsTasks = true
        model.mode = .week
        await pause(800)
        picture(window, "light-week-tasks")
        if let task = model.tasks.first(where: { $0.title == "Sample overdue task" }), let table = window.contentView?.firstDescendant(NSTableView.self, where: { $0.window != nil && $0.convert($0.bounds, to: nil).minX > 700 }), table.numberOfRows > 1 {
            let row = table.rect(ofRow: 1)
            await click(table.convert(CGPoint(x: row.minX + 24, y: row.minY + 14), to: nil), window)
            check("checking a task completes it", model.tasks.first { $0.id == task.id }?.isCompleted == true)
        } else { check("task checkbox is on screen", false) }
        model.showsTasks = false

        model.addSet(named: "Personal only")
        for source in model.sources where source.id != "personal" { model.setVisible(source.id, false) }
        await pause()
        check("a calendar set shows only its calendars", !model.events.isEmpty && model.events.allSatisfy { $0.sourceID == "personal" })
        model.activeSetID = nil
        await pause()
        check("All calendars brings the rest back", model.events.contains { $0.sourceID == "work" })

        model.searchText = "workshop"
        await pause(800)
        picture(window, "light-search")
        model.searchText = "zzzz"
        await pause(800)
        picture(window, "light-search-empty")
        model.searchText = ""

        for (name, view, size) in [("menu-bar", AnyView(MenuBarView().environment(model)), NSSize(width: 330, height: 560)),
                                   ("offer-times", AnyView(AvailabilityView().environment(model)), NSSize(width: 760, height: 600)),
                                   ("settings", AnyView(SettingsView().environment(model)), NSSize(width: 480, height: 500))] {
            let extra = NSWindow(contentRect: NSRect(origin: .zero, size: size), styleMask: [.titled], backing: .buffered, defer: false)
            extra.isReleasedWhenClosed = false
            extra.contentView = NSHostingView(rootView: view)
            extra.makeKeyAndOrderFront(nil)
            await pause(700)
            if name == "offer-times" {
                await click(x: 364, top: 78, extra)
                await press("\r", 36, extra)
                let copied = model.pasteboard.string(forType: .string)
                check("offer times: checking a time and Return copies the message", copied?.isEmpty == false, copied?.replacingOccurrences(of: "\n", with: " / ") ?? "nothing copied")
            }
            picture(extra, "light-\(name)")
            if name == "menu-bar" {
                await click(x: 293, top: 79, extra)
                let panel = NSApp.windows.first { $0 is QuickEntryPanel && $0.isVisible }
                check("menu bar window: Add opens quick entry", panel != nil)
                panel?.close()
            }
            if name == "settings" {
                await click(x: 437, top: 398, extra); check("settings: menu bar switch", !model.defaults.bool(forKey: Keys.menuTitle))
                await click(x: 437, top: 435, extra); check("settings: global shortcuts switch", !model.defaults.bool(forKey: Keys.shortcuts))
                await click(x: 289, top: 19, extra); picture(extra, "light-settings-sets")
            }
            extra.close()
        }

        // Keyboard only: Tab through the main window, with the Mac's default keyboard settings.
        window.makeKeyAndOrderFront(nil)
        model.mode = .day; model.openEventKey = nil
        await pause(400)
        var openedTask = false, openedEvent = false
        for step in 1...16 where !(openedTask && openedEvent) {
            NSApp.postEvent(keyEvent(48, [], window), atStart: false)
            await pause(150)
            if !openedEvent { picture(window, "light-focus-event") }
            await press("\r", 36, window)
            if model.openEventKey != nil { openedEvent = true; model.openEventKey = nil; await pause(400) }
            if let sheet = window.attachedSheet { openedTask = true; await pause(200); await press("\u{1b}", 53, sheet); await pause(400) }
            print("NOTE tab \(step): \(window.firstResponder.map { String(describing: type(of: $0)) } ?? "nothing"), event \(openedEvent), task \(openedTask)")
        }
        check("keyboard: Tab and Return open a task", openedTask)
        check("keyboard: Tab and Return open an event", openedEvent)
        model.openEventKey = nil; model.mode = .week

        NSApp.appearance = NSAppearance(named: .darkAqua)
        for mode in [ViewMode.week, .month] {
            model.mode = mode
            await pause(600)
            picture(window, "dark-\(mode.rawValue)")
        }
        window.setContentSize(NSSize(width: 760, height: 500))
        model.mode = .week
        await pause(600)
        picture(window, "dark-week-small")
    }

    private static func tab(_ window: NSWindow) async { NSApp.postEvent(keyEvent(48, [], window), atStart: false); await pause(150) }

    private static var popover: NSWindow? { NSApp.windows.first { String(describing: type(of: $0)).contains("Popover") && $0.isVisible } }

    /// Opens an event's details in the day view and returns its window.
    private static func details(_ title: String) async -> NSWindow? {
        guard let event = named(title) else { return nil }
        model.show(event.start, as: .day); await pause(400)
        model.openEventKey = "\(event.id)#0"; await pause(600)
        return popover
    }

    private static func runMore() async {
        await pause(1200)
        NSApp.appearance = NSAppearance(named: .aqua)
        NSApp.activate(ignoringOtherApps: true)
        guard let window = main else { check("main window opens", false); return }
        window.setContentSize(NSSize(width: 1180, height: 760))
        var opened: [URL] = []
        model.openURL = { opened.append($0) }
        model.mode = .week
        await pause(600)
        let today = model.selectedDate

        // Keyboard: Tab to the small month, then to the sidebar list, and use both.
        window.makeFirstResponder(nil)
        var monthWorks = false
        for _ in 1...4 where !monthWorks {
            await tab(window); await press("", 124, window)
            monthWorks = model.selectedDate == model.day(1, after: today)
        }
        check("keyboard: the arrow keys work in the small month", monthWorks)
        picture(window, "light-focus-month")
        await press("", 125, window); check("keyboard: Down moves the small month by a week", model.selectedDate == model.day(8, after: today))
        model.goToToday(); await pause()
        await tab(window)
        await press("", 125, window); await press(" ", 49, window)
        check("keyboard: Down and Space open Save Checked as Set", window.attachedSheet != nil)
        if let sheet = window.attachedSheet {
            await enter("Sample set", sheet); picture(sheet, "light-name-set"); await press("\r", 36, sheet); await pause(500)
            check("naming a set: Return saves", window.attachedSheet == nil)
            if window.attachedSheet != nil { await click(CGPoint(x: sheet.frame.width - 71, y: 30), sheet); await pause(500) }
        }
        check("naming a set saves it once", model.sets.filter { $0.name == "Sample set" }.count == 1)
        await press("", 125, window); await press(" ", 49, window)
        check("keyboard: Space unchecks a calendar", !model.isVisible("work")); picture(window, "light-focus-sidebar")
        await press(" ", 49, window); check("keyboard: Space checks it again", model.isVisible("work"))

        // The tasks panel, by keyboard.
        model.showsTasks = true; await pause(600)
        if let table = window.contentView?.firstDescendant(NSTableView.self, where: { $0.convert($0.bounds, to: nil).minX > 700 }) {
            var reached = false
            for _ in 1...30 where !reached { await tab(window); reached = window.firstResponder === table }
            check("keyboard: Tab reaches the tasks panel", reached)
            await press("", 125, window); await press(" ", 49, window)
            check("keyboard: Space completes a task", model.tasks.contains { $0.isCompleted }); picture(window, "light-focus-tasks")
        } else { check("tasks panel is open", false) }
        model.showsTasks = false; await pause(400)

        // The agenda scrolls along with Tab.
        model.mode = .agenda; await pause(400)
        window.makeFirstResponder(nil)
        for _ in 1...16 { await tab(window) }
        picture(window, "light-focus-agenda")
        model.mode = .week
        model.activeSetID = nil

        // Shortcuts and buttons not covered by the first half.
        await shortcut("f", 3, .command, window); check("shortcut ⌘F opens search", model.isSearching)
        model.isSearching = false; await pause()
        await shortcut("o", 31, [.command, .shift], window)
        let offers = NSApp.windows.first { $0.identifier?.rawValue.hasPrefix("availability") == true && $0.isVisible }
        check("shortcut ⇧⌘O opens Offer Times", offers != nil); offers?.close()
        window.makeKeyAndOrderFront(nil); await pause()
        await click(x: 860, top: 25, window)
        let entry = NSApp.windows.first { $0 is QuickEntryPanel && $0.isVisible }
        check("toolbar: Add opens quick entry", entry != nil); entry?.close()
        window.makeKeyAndOrderFront(nil); await pause()

        // The city whose weather the widgets show, found with the real search.
        let weather = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 420), styleMask: [.titled], backing: .buffered, defer: false)
        weather.isReleasedWhenClosed = false
        weather.contentView = NSHostingView(rootView: Form { Section("Weather in widgets") { WeatherSettings() } }.formStyle(.grouped).environment(model))
        weather.makeKeyAndOrderFront(nil); await pause(600)
        picture(weather, "light-weather")
        await click(x: 80, top: 131, weather); await pause(700)
        check("weather: Choose a City opens the search", weather.attachedSheet != nil)
        if let sheet = weather.attachedSheet {
            for (letter, code) in [("b", 11), ("e", 14), ("r", 15), ("l", 37), ("i", 34), ("n", 45)] as [(String, UInt16)] { await press(letter, code, sheet) }
            await pause(3500)
            picture(sheet, "light-weather-search")
            await click(x: 80, top: 80, sheet); await pause(700)
            check("weather: choosing a city keeps it", model.defaults.weatherPlace?.name == "Berlin", model.defaults.weatherPlace?.name ?? "none")
            picture(weather, "light-weather-chosen")
        }
        model.defaults.removeObject(forKey: Keys.weatherPlace)
        weather.close()

        // Links from the widgets.
        let call = "https://meet.google.com/abc-defg-hij"
        check("widget Join link opens a video call", model.callToOpen(URL(string: "almanak://join?url=\(call)")!)?.absoluteString == call)
        check("a Join link to any other site is ignored", model.callToOpen(URL(string: "almanak://join?url=https://example.com/")!) == nil)
        window.makeKeyAndOrderFront(nil); await pause()

        // Event details: each button by click, then by its shortcut.
        if let panel = await details("Sample design review") {
            await shortcut("l", 37, .command, panel, menu: false); check("details: ⌘L opens the place in Maps", opened.last?.host == "maps.apple.com", opened.last?.absoluteString ?? "nothing opened")
            picture(panel, "light-details-place")
        } else { check("details open", false) }
        model.openEventKey = nil; await pause(400)
        if let panel = await details("Sample standup") {
            opened = []
            await shortcut("j", 38, .command, panel, menu: false); check("details: ⌘J joins the call", opened.last?.host == "meet.google.com", opened.last?.absoluteString ?? "nothing opened")
        } else { check("details with a call open", false) }
        model.openEventKey = nil; model.goToToday(); await pause(600)
        if let panel = await details("Sample one-to-one") {
            await click(CGPoint(x: panel.frame.width - 50, y: 40), panel); await pause(400)
            check("details: Edit opens the editor", window.attachedSheet != nil && model.editor != nil)
            if let sheet = window.attachedSheet { await press("\u{1b}", 53, sheet); await pause(500) }
        } else { check("details open for editing", false) }
        if let panel = await details("Sample one-to-one") {
            await shortcut("⌫", 51, .command, panel, menu: false); await pause(400)
            print("NOTE ⌘⌫ sends \(keyEvent(51, .command, panel).charactersIgnoringModifiers!.unicodeScalars.map(\.value)), SwiftUI .delete is \(KeyEquivalent.delete.character.unicodeScalars.map(\.value)): details open \(model.openEventKey != nil), question \(model.pending != nil), sheet \(window.attachedSheet != nil)")
            check("details: ⌘⌫ asks before deleting", model.pending?.isDelete == true && named("Sample one-to-one") != nil)
            if let sheet = window.attachedSheet { await press("\u{1b}", 53, sheet); await pause(400) }
            check("delete question: Escape keeps the event", named("Sample one-to-one") != nil && model.pending == nil)
        } else { check("details open for deleting", false) }

        model.openEventKey = nil; await pause(400)
        if let panel = await details("Sample one-to-one") {
            await click(CGPoint(x: 13 + 16 + 27, y: 13 + 16 + 10), panel); await pause(400)
            print("NOTE click: details open \(model.openEventKey != nil), question \(model.pending != nil), sheet \(window.attachedSheet != nil), size \(panel.frame.size)")
            check("details: the Delete button asks first", model.pending?.isDelete == true && window.attachedSheet != nil)
            if let sheet = window.attachedSheet { await press("\u{1b}", 53, sheet); await pause(400) }
        }

        // Dragging in an empty part of the day, and in the month.
        model.show(today, as: .day); await pause(400)
        if let point = await gridPoint(hour: 20, across: 0.5, window) {
            await drag(point, by: CGSize(width: 0, height: -78), window)
            if case .event(let draft)? = model.editor {
                check("dragging in an empty slot starts an event of that length", model.calendar.component(.hour, from: draft.start) == 20 && draft.end.timeIntervalSince(draft.start) == 5400, "\(draft.start.timeText) to \(draft.end.timeText)")
            } else { check("dragging in an empty slot starts an event of that length", false, "no editor") }
            await pause(400)
            if let sheet = window.attachedSheet { await press("\u{1b}", 53, sheet); await pause(500) }
        }
        model.mode = .month; await pause(600)
        if let trip = named("Sample trip"), let index = model.monthGrid.firstIndex(of: model.calendar.startOfDay(for: trip.start)) {
            let left: CGFloat = 241, top: CGFloat = 81, width = (window.frame.width - left) / 7, height = (window.frame.height - top) / 6
            let point = CGPoint(x: left + (CGFloat(index % 7) + 0.5) * width, y: window.frame.height - top - CGFloat(index / 7) * height - 40)
            await drag(point, by: CGSize(width: 0, height: height), window)
            check("month: dragging an event up a week moves it", named("Sample trip")?.start == model.day(-7, after: trip.start), named("Sample trip")?.start.formatted(date: .abbreviated, time: .omitted) ?? "missing")
            picture(window, "light-month-moved")
        }

        // Settings reach the rest of the app.
        model.defaults.set(30, forKey: Keys.duration)
        model.defaults.set("Asia/Tokyo", forKey: Keys.secondZone)
        model.defaults.set("work", forKey: Keys.defaultEvents)
        model.newEvent()
        if case .event(let draft)? = model.editor { check("settings: event length and calendar are used", draft.end.timeIntervalSince(draft.start) == 1800 && draft.sourceID == "work") } else { check("settings: event length and calendar are used", false) }
        model.editor = nil
        model.goToToday(); model.mode = .week; await pause(700); picture(window, "light-second-zone")
        model.defaults.set("", forKey: Keys.secondZone)

        // The Sets tab in Settings.
        let settings = NSWindow(contentRect: NSRect(x: 200, y: 200, width: 480, height: 500), styleMask: [.titled], backing: .buffered, defer: false)
        settings.isReleasedWhenClosed = false
        settings.contentView = NSHostingView(rootView: SettingsView().environment(model))
        settings.makeKeyAndOrderFront(nil); await pause(600)
        await click(x: 289, top: 19, settings); await pause(300)
        picture(settings, "light-sets-before")
        let count = model.sets.count
        await click(CGPoint(x: 435, y: 24), settings); check("sets: New Set adds one", model.sets.count == count + 1)
        await click(CGPoint(x: 50, y: 24), settings); check("sets: Delete Set removes the chosen one", model.sets.count == count && model.sets.contains { $0.name == "Sample set" })
        picture(settings, "light-sets"); settings.close()

        // The real menu bar item, and the handler behind the system-wide shortcuts.
        if let bar = NSApp.windows.first(where: { String(describing: type(of: $0)).contains("StatusBarWindow") }), let button = bar.contentView.flatMap({ $0 as? NSStatusBarButton ?? $0.firstDescendant(NSStatusBarButton.self) }) {
            // macOS draws and clicks the item outside this app, so opening it can only be tried by hand.
            check("menu bar item shows the next event", button.title.contains(model.nextMeeting?.title ?? "Sample") || button.title.contains("Sample"), button.title)
        } else { check("menu bar item exists", false) }
        check("global shortcuts register with macOS", AppDelegate.updateHotKeys())
        HotKeys.simulate(1); await pause(500)
        check("global shortcut ⌃⌥N opens quick entry", NSApp.windows.contains { $0 is QuickEntryPanel && $0.isVisible })
        opened = []
        HotKeys.simulate(2); await pause(300)
        check("global shortcut ⌃⌥J joins the next call", opened.last != nil)
    }
}
#endif
