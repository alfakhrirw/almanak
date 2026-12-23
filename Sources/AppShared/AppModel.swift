import AlmanakCore
import Observation
import SwiftUI
import WidgetKit

enum ViewMode: String, CaseIterable, Identifiable {
    case day, week, month, agenda
    var id: Self { self }
    var title: String { rawValue.capitalized }
}

enum EditorItem: Identifiable {
    case event(EventDraft), task(TaskDraft)
    var id: String {
        switch self {
        case .event: return "event"
        case .task: return "task"
        }
    }
}

/// A change to a repeating event that waits for the user to choose how much of the series it covers.
struct PendingChange {
    let title: String
    let isDelete: Bool
    let isRecurring: Bool
    let apply: (EventScope) -> Void
}

@MainActor @Observable
final class AppModel {
    static let shared: AppModel = {
        let demo = CommandLine.arguments.contains("--demo")
        // Sample mode keeps its own settings and starts clean every time.
        let defaults = demo ? UserDefaults(suiteName: "id.almanak.demo")! : .almanak
        if demo { defaults.removePersistentDomain(forName: "id.almanak.demo") }
        return AppModel(backend: demo ? DemoBackend() : EventKitBackend(), defaults: defaults)
    }()

    @ObservationIgnored let defaults: UserDefaults
    @ObservationIgnored private let backend: CalendarBackend
    @ObservationIgnored private var reloadTask: Task<Void, Never>?
    @ObservationIgnored private var widgetTask: Task<Void, Never>?
    @ObservationIgnored private var timer: Timer?
    @ObservationIgnored private var ticks = 0

    private(set) var eventAccess: Access
    private(set) var taskAccess: Access
    private(set) var isLoading = true
    private(set) var sources: [CalendarSource] = []
    private var loadedEvents: [CalendarEvent] = []
    private var loadedUpcoming: [CalendarEvent] = []
    private var loadedTasks: [TaskItem] = []
    private(set) var now = Date()

    var selectedDate = Calendar.current.startOfDay(for: Date()) { didSet { if selectedDate != oldValue { reload() } } }
    var mode: ViewMode { didSet { defaults.set(mode.rawValue, forKey: Keys.mode); reload() } }
    var hidden: Set<String> { didSet { defaults.set(Array(hidden), forKey: Keys.hidden); tellWidgets() } }
    var sets: [CalendarSet] { didSet { defaults.set(try? JSONEncoder().encode(sets), forKey: Keys.sets); tellWidgets() } }
    var activeSetID: UUID? { didSet { defaults.set(activeSetID?.uuidString, forKey: Keys.activeSet); tellWidgets() } }

    var editor: EditorItem?
    var pending: PendingChange?
    var openEventKey: String?
    var errorMessage: String?
    var showsTasks = false
    var isSearching = false
    var searchText = ""

    var calendar: Calendar { .current }
    var isDemo: Bool { backend.isDemo }

    init(backend: CalendarBackend, defaults: UserDefaults) {
        self.backend = backend
        self.defaults = defaults
        defaults.register(defaults: [Keys.duration: 60, Keys.dayFirst: Self.localeIsDayFirst, Keys.menuTitle: true, Keys.shortcuts: true])
        eventAccess = backend.eventAccess
        taskAccess = backend.taskAccess
        mode = defaults.string(forKey: Keys.mode).flatMap(ViewMode.init) ?? .week
        hidden = Set(defaults.stringArray(forKey: Keys.hidden) ?? [])
        sets = defaults.calendarSets
        activeSetID = defaults.string(forKey: Keys.activeSet).flatMap(UUID.init)
        backend.onChange = { [weak self] in MainActor.assumeIsolated { self?.reload() } }
        timer = Timer.scheduledTimer(withTimeInterval: 20, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        reload()
    }

    private static var localeIsDayFirst: Bool {
        let format = DateFormatter.dateFormat(fromTemplate: "dM", options: 0, locale: .current) ?? "d/M"
        return format.firstIndex(of: "d")! < format.firstIndex(of: "M")!
    }

    private func tick() {
        let previous = now
        now = Date()
        ticks += 1
        // About once a minute, so a change made on another device shows up without waiting for the system's own schedule.
        if ticks % 3 == 0 { backend.refresh() }
        // Access can change in System Settings while the app runs.
        if !calendar.isDate(previous, inSameDayAs: now) || eventAccess != backend.eventAccess || taskAccess != backend.taskAccess { reload() }
    }

    /// Fetches from the servers now, for example when the app comes to the front.
    func refresh() {
        backend.refresh()
        now = Date()
        reload()
    }

    // MARK: Loading

    func requestAccess() async {
        await backend.requestAccess()
        reload()
    }

    func reload() {
        eventAccess = backend.eventAccess
        taskAccess = backend.taskAccess
        sources = backend.sources()
        let month = DateInterval(start: monthGrid.first!, end: day(1, after: monthGrid.last!))
        let interval = DateInterval(start: min(month.start, visibleDays.first!), end: max(month.end, day(1, after: visibleDays.last!)))
        let start = Date()
        reloadTask?.cancel()
        reloadTask = Task {
            async let events = backend.events(in: interval)
            async let upcoming = backend.events(in: DateInterval(start: start, duration: 7 * 86400))
            async let tasks = backend.tasks()
            let result = await (events, upcoming, tasks)
            guard !Task.isCancelled else { return }
            loadedEvents = result.0
            loadedUpcoming = result.1
            loadedTasks = result.2
            isLoading = false
        }
        tellWidgets()
    }

    /// Several changes at once lead to one check.
    private func tellWidgets() {
        widgetTask?.cancel()
        widgetTask = Task {
            try? await Task.sleep(for: .milliseconds(500))
            if !Task.isCancelled { await WidgetNews.check(backend, defaults) }
        }
    }

    /// Fetches news from every account while the app is in the background.
    func lookForNews() async {
        await backend.fetchNews()
        await WidgetNews.check(backend, defaults)
    }

    // MARK: What is shown

    var visibleDays: [Date] {
        switch mode {
        case .day: return [selectedDate]
        case .week:
            let start = calendar.dateInterval(of: .weekOfYear, for: selectedDate)!.start
            return (0..<7).map { day($0, after: start) }
        case .month: return monthGrid
        case .agenda: return (0..<30).map { day($0, after: selectedDate) }
        }
    }

    /// Six full weeks around the selected month.
    var monthGrid: [Date] {
        let month = calendar.dateInterval(of: .month, for: selectedDate)!.start
        let start = calendar.dateInterval(of: .weekOfYear, for: month)!.start
        return (0..<42).map { day($0, after: start) }
    }

    func day(_ offset: Int, after date: Date) -> Date { calendar.date(byAdding: .day, value: offset, to: date)! }

    /// The names of the event accounts, in order.
    var accounts: [String] { sources(.events).map(\.account).reduce(into: []) { if !$0.contains($1) { $0.append($1) } } }

    var activeSet: CalendarSet? { sets.first { $0.id == activeSetID } }

    func isVisible(_ sourceID: String) -> Bool {
        activeSet.map { $0.sourceIDs.contains(sourceID) } ?? !hidden.contains(sourceID)
    }

    /// While a set is active, checking a calendar changes that set.
    func setVisible(_ sourceID: String, _ visible: Bool) {
        if let index = sets.firstIndex(where: { $0.id == activeSetID }) {
            if visible { sets[index].sourceIDs.insert(sourceID) } else { sets[index].sourceIDs.remove(sourceID) }
        } else if visible { hidden.remove(sourceID) } else { hidden.insert(sourceID) }
    }

    func addSet(named name: String) {
        let set = CalendarSet(name: name, sourceIDs: Set(sources.map(\.id).filter(isVisible)))
        sets.append(set)
        activeSetID = set.id
    }

    func source(_ id: String) -> CalendarSource? { sources.first { $0.id == id } }
    func color(_ id: String) -> Color { source(id)?.color ?? .gray }
    func sources(_ kind: CalendarSource.Kind, writable: Bool = false) -> [CalendarSource] {
        sources.filter { $0.kind == kind && (!writable || $0.isWritable) }
    }

    private static func order(_ a: CalendarEvent, _ b: CalendarEvent) -> Bool {
        (a.start, a.title, a.id) < (b.start, b.title, b.id)
    }

    var events: [CalendarEvent] { loadedEvents.filter { isVisible($0.sourceID) }.sorted(by: Self.order) }
    var tasks: [TaskItem] {
        loadedTasks.filter { isVisible($0.sourceID) }
            .sorted { ($0.due ?? .distantFuture, $0.title, $0.id) < ($1.due ?? .distantFuture, $1.title, $1.id) }
    }
    /// Named groups for the task lists, without the empty ones.
    var taskGroups: [(name: String, tasks: [TaskItem])] {
        let today = calendar.startOfDay(for: now), tomorrow = day(1, after: today), all = tasks
        let groups: [(String, (TaskItem) -> Bool)] = [
            ("Overdue", { $0.due.map { $0 < today } ?? false }),
            ("Today", { $0.due.map { $0 >= today && $0 < tomorrow } ?? false }),
            ("Later", { $0.due.map { $0 >= tomorrow } ?? false }),
            ("No date", { $0.due == nil }),
        ]
        return groups.map { ($0.0, all.filter($0.1)) }.filter { !$0.1.isEmpty }
    }

    var upcoming: [CalendarEvent] { loadedUpcoming.filter { isVisible($0.sourceID) && !$0.isDeclined && isAhead($0) }.sorted(by: Self.order) }
    var nextEvent: CalendarEvent? { upcoming.first { !$0.spansDays } }
    var nextMeeting: CalendarEvent? { upcoming.first { !$0.spansDays && $0.link != nil } }

    private func isAhead(_ event: CalendarEvent) -> Bool { event.isAllDay ? lastDay(event) >= calendar.startOfDay(for: now) : event.end > now }

    func lastDay(_ event: CalendarEvent) -> Date { event.lastDay(in: calendar) }
    func occurs(_ event: CalendarEvent, on day: Date) -> Bool { event.occurs(on: day, in: calendar) }

    func busy(from start: Date, days: Int) async -> [DateInterval] {
        let interval = DateInterval(start: start, end: day(days, after: start))
        return await backend.events(in: interval).filter { !$0.isAllDay && !$0.isDeclined }.map { DateInterval(start: $0.start, end: $0.end) }
    }

    func search(_ text: String) async -> [CalendarEvent] {
        let interval = DateInterval(start: day(-365, after: now), end: day(365, after: now))
        return await backend.events(in: interval).filter { event in
            isVisible(event.sourceID) && [event.title, event.location, event.notes].contains { $0?.localizedStandardContains(text) == true }
        }.sorted(by: Self.order)
    }

    // MARK: Moving around

    func goToToday() { selectedDate = calendar.startOfDay(for: Date()) }

    func step(_ direction: Int) {
        let component: Calendar.Component = switch mode {
        case .day, .agenda: .day
        case .week: .weekOfYear
        case .month: .month
        }
        selectedDate = calendar.date(byAdding: component, value: direction, to: selectedDate)!
    }

    func show(_ date: Date, as mode: ViewMode? = nil) {
        selectedDate = calendar.startOfDay(for: date)
        if let mode { self.mode = mode }
    }

    // MARK: Changes

    private func attempt(_ work: () throws -> Void) -> Bool {
        do { try work(); reload(); return true }
        catch { errorMessage = error.localizedDescription; reload(); return false }
    }

    @discardableResult func save(_ draft: EventDraft, scope: EventScope = .thisEvent) -> Bool { attempt { try backend.save(draft, scope: scope) } }
    @discardableResult func save(_ draft: TaskDraft) -> Bool { attempt { try backend.save(draft) } }
    func toggle(_ task: TaskItem) { _ = attempt { try backend.setCompleted(task, !task.isCompleted) } }
    func delete(_ task: TaskItem) { _ = attempt { try backend.delete(task) } }
    func delete(_ event: CalendarEvent, scope: EventScope) { _ = attempt { try backend.delete(event, scope: scope) } }

    func requestDelete(_ event: CalendarEvent) {
        pending = PendingChange(title: event.title, isDelete: true, isRecurring: event.isRecurring) { [weak self] scope in self?.delete(event, scope: scope) }
    }

    func move(_ event: CalendarEvent, start: Date, end: Date) {
        guard event.canEdit, start != event.start || end != event.end else { return }
        var draft = EventDraft(event)
        draft.start = start
        draft.end = end
        guard event.isRecurring else { save(draft); return }
        pending = PendingChange(title: event.title, isDelete: false, isRecurring: true) { [weak self] scope in self?.save(draft, scope: scope) }
    }

    // MARK: New items

    func defaultSourceID(_ kind: CalendarSource.Kind) -> String {
        let writable = sources(kind, writable: true)
        let candidates = [defaults.string(forKey: kind == .events ? Keys.defaultEvents : Keys.defaultTasks), backend.defaultSourceID(for: kind)]
        return candidates.compactMap { $0 }.first { id in writable.contains { $0.id == id } } ?? writable.first?.id ?? ""
    }

    var defaultDuration: TimeInterval { Double(max(5, defaults.integer(forKey: Keys.duration))) * 60 }

    func newEvent(start: Date? = nil, end: Date? = nil, isAllDay: Bool = false) {
        let start = start ?? suggestedStart
        editor = .event(EventDraft(start: start, end: end ?? (isAllDay ? start : start.addingTimeInterval(defaultDuration)), isAllDay: isAllDay, sourceID: defaultSourceID(.events)))
    }

    func newTask() { editor = .task(TaskDraft(sourceID: defaultSourceID(.tasks))) }

    private var suggestedStart: Date {
        if calendar.isDate(selectedDate, inSameDayAs: now) {
            return calendar.date(byAdding: .hour, value: 1, to: calendar.dateInterval(of: .hour, for: now)!.start)!
        }
        return calendar.date(bySettingHour: 9, minute: 0, second: 0, of: selectedDate)!
    }

    func parse(_ text: String) -> ParsedEntry {
        QuickParser(calendar: calendar, now: Date(), dayFirst: defaults.bool(forKey: Keys.dayFirst), defaultDuration: defaultDuration).parse(text)
    }

    /// The writable calendar or list whose name starts with the typed /name.
    func hintedSource(_ entry: ParsedEntry) -> CalendarSource? {
        guard let hint = entry.calendarHint else { return nil }
        return sources(entry.kind == .event ? .events : .tasks, writable: true).first {
            $0.title.replacingOccurrences(of: " ", with: "").lowercased().hasPrefix(hint.lowercased())
        }
    }

    func editorItem(_ entry: ParsedEntry) -> EditorItem {
        let source = hintedSource(entry)?.id
        if entry.kind == .task {
            var draft = TaskDraft(title: entry.title, due: entry.start, dueHasTime: entry.start != nil && !entry.isAllDay, sourceID: source ?? defaultSourceID(.tasks))
            draft.priority = entry.priority
            draft.recurrence = entry.recurrence
            draft.notes = entry.url?.absoluteString ?? ""
            return .task(draft)
        }
        let start = entry.start ?? suggestedStart
        var draft = EventDraft(title: entry.title, start: start, end: entry.end ?? start, isAllDay: entry.isAllDay, sourceID: source ?? defaultSourceID(.events))
        draft.location = entry.location ?? ""
        draft.url = entry.url?.absoluteString ?? ""
        draft.recurrence = entry.recurrence
        draft.alertMinutes = entry.alertMinutes
        return .event(draft)
    }

    func add(_ entry: ParsedEntry) -> Bool {
        switch editorItem(entry) {
        case .event(let draft):
            guard save(draft) else { return false }
            show(draft.start)
            return true
        case .task(let draft): return save(draft)
        }
    }

    #if os(macOS)
    @ObservationIgnored var openURL: (URL) -> Void = { NSWorkspace.shared.open($0) }
    #else
    @ObservationIgnored var openURL: (URL) -> Void = { UIApplication.shared.open($0) }
    #endif
    func join(_ event: CalendarEvent) { event.link.map { openURL($0.url) } }

    /// A widget's Join button opens `almanak://join?url=...`. Any app could send one, so only known video call addresses pass.
    func callToOpen(_ url: URL) -> URL? {
        guard url.scheme == "almanak", url.host() == "join" else { return nil }
        let address = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems?.first { $0.name == "url" }?.value
        return MeetingLink.find(in: [address])?.url
    }

    /// The widgets and other apps open `almanak://day/2026-12-31`, `almanak://tasks` and `almanak://new`.
    func dayToOpen(_ url: URL) -> Date? {
        guard url.scheme == "almanak", url.host() == "day" else { return nil }
        let parts = url.lastPathComponent.split(separator: "-").compactMap { Int($0) }
        return parts.count == 3 ? calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2])) : nil
    }

    #if os(macOS)
    /// Sample mode leaves the real clipboard alone.
    var pasteboard: NSPasteboard { isDemo ? NSPasteboard(name: NSPasteboard.Name("id.almanak.demo")) : .general }

    func copy(_ text: String) -> Bool {
        pasteboard.clearContents()
        return pasteboard.setString(text, forType: .string)
    }
    #else
    func copy(_ text: String) -> Bool {
        UIPasteboard.general.string = text
        return true
    }
    #endif
}
