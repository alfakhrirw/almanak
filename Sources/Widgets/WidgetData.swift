import AlmanakCore
import AppIntents
import SwiftUI
import WidgetKit

struct AlmanakEntry: TimelineEntry {
    var date: Date
    var eventAccess = Access.allowed
    var taskAccess = Access.allowed
    var events: [CalendarEvent] = []
    var tasks: [TaskItem] = []
    var colors: [String: Color] = [:]
    var weather: Weather?
    var look = LookIntent()

    var calendar: Calendar { .current }
    var today: Date { calendar.startOfDay(for: date) }
    func color(_ id: String) -> Color { colors[id] ?? .gray }

    /// Still to come or going on now, soonest first.
    var upcoming: [CalendarEvent] {
        events.filter { $0.isAllDay ? $0.lastDay(in: calendar) >= today : $0.end > date }
    }
    var nextEvent: CalendarEvent? { upcoming.first { !$0.spansDays } }
    /// The one event that gets a Join button: the next one with a video call, if it is today.
    var nextCall: CalendarEvent? { upcoming.first { !$0.spansDays && $0.link != nil && $0.start < tomorrow } }
    var tomorrow: Date { day(1) }
    func day(_ offset: Int) -> Date { calendar.date(byAdding: .day, value: offset, to: today)! }

    /// Everything on a day, all-day events first.
    func events(on day: Date) -> [CalendarEvent] {
        events.filter { $0.occurs(on: day, in: calendar) }.sorted { ($0.spansDays ? 0 : 1, $0.start, $0.title) < ($1.spansDays ? 0 : 1, $1.start, $1.title) }
    }

    func timedIntervals(on day: Date) -> [DateInterval] {
        events(on: day).filter { !$0.spansDays && $0.end >= $0.start }.map { DateInterval(start: $0.start, end: $0.end) }
    }

    func busyMinutes(on day: Date) -> Int {
        DayLoad.minutes(timedIntervals(on: day), in: DateInterval(start: day, end: calendar.date(byAdding: .day, value: 1, to: day)!))
    }

    static let askForAccess = "Open Almanak to allow access"
    var emptyText: String { eventAccess == .allowed ? "Nothing planned" : Self.askForAccess }

    /// Upcoming events by day, at most `limit` rows in all.
    func days(limit: Int, without skipped: CalendarEvent? = nil) -> [(day: Date, events: [CalendarEvent])] {
        let groups = Dictionary(grouping: upcoming.filter { $0 != skipped }.prefix(limit)) { max(today, calendar.startOfDay(for: $0.start)) }
        return groups.keys.sorted().map { ($0, groups[$0]!) }
    }

    /// Open tasks, the ones with the nearest due date first.
    var openTasks: [TaskItem] {
        tasks.filter { !$0.isCompleted }.sorted { ($0.due ?? .distantFuture, $0.title) < ($1.due ?? .distantFuture, $1.title) }
    }
}

struct AlmanakProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> AlmanakEntry { AlmanakEntry(date: Date()) }

    func snapshot(for look: LookIntent, in context: Context) async -> AlmanakEntry {
        // The gallery shows sample events, which say so in their titles.
        context.isPreview ? await Self.sample(look) : await Self.load(EventKitBackend(), look)
    }

    func timeline(for look: LookIntent, in context: Context) async -> Timeline<AlmanakEntry> {
        let backend = EventKitBackend()
        // A new invitation may still be on the server.
        let looked = await NewsLook.shared.look { await backend.fetchNews() }
        let entry = await Self.load(backend, look)
        let now = entry.date, limit = max(looked.addingTimeInterval(WidgetSchedule.wait(at: now, calendar: entry.calendar)), now.addingTimeInterval(60))
        // Redraw when an event starts or ends, shortly before a call, and at midnight. Then read the calendars again.
        let moments = Set(entry.events.flatMap { [$0.start, $0.end, $0.start.addingTimeInterval(-AlmanakLink.joinWindow)] } + [entry.tomorrow]).filter { $0 > now && $0 < limit }.sorted()
        let entries = [entry] + moments.map { moment in var copy = entry; copy.date = moment; return copy }
        return Timeline(entries: entries, policy: .after(limit))
    }

    static func sample(_ look: LookIntent) async -> AlmanakEntry {
        var entry = await load(DemoBackend(), look)
        let codes = [1, 61, 0, 3, 95, 2, 0]
        let format = Date.ISO8601FormatStyle(timeZone: .current).year().month().day()
        entry.weather = look.showsWeather ? Weather(placeID: 0, fetched: entry.date, days: Dictionary(uniqueKeysWithValues: codes.enumerated().map { (entry.day($0).formatted(format), DayWeather(code: $1, high: 31 - Double($0 % 3), low: 24 - Double($0 % 2))) })) : nil
        return entry
    }

    static func load(_ backend: CalendarBackend, _ look: LookIntent) async -> AlmanakEntry {
        let now = Date()
        let events = await backend.events(in: WidgetNews.interval(from: now)), tasks = await backend.tasks()
        let defaults = UserDefaults.almanak
        #if os(iOS)
        let cache = defaults
        #else
        // The Mac widget may not write to the app's settings, so it keeps the forecast in its own.
        let cache = UserDefaults.standard
        #endif
        var weather: Weather?
        if look.showsWeather, !backend.isDemo, let place = defaults.weatherPlace { weather = await WeatherStore.shared.weather(for: place, cache: cache) }
        let active = defaults.string(forKey: Keys.activeSet), hidden = Set(defaults.stringArray(forKey: Keys.hidden) ?? [])
        let set = backend.isDemo ? nil : defaults.calendarSets.first { $0.id.uuidString == active }
        func isVisible(_ id: String) -> Bool { set.map { $0.sourceIDs.contains(id) } ?? !hidden.contains(id) }
        return AlmanakEntry(
            date: now, eventAccess: backend.eventAccess, taskAccess: backend.taskAccess,
            events: events.filter { isVisible($0.sourceID) && !$0.isDeclined }.sorted { ($0.start, $0.title) < ($1.start, $1.title) },
            tasks: tasks.filter { isVisible($0.sourceID) },
            colors: Dictionary(backend.sources().map { ($0.id, $0.color) }, uniquingKeysWith: { first, _ in first }),
            weather: weather, look: look
        )
    }
}

/// Asking the accounts for news takes up to four seconds. Widgets that redraw together share one look, and a ticked task does not wait for it.
actor NewsLook {
    static let shared = NewsLook()
    private var last: (date: Date, task: Task<Void, Never>)?
    private var ticked = Date.distantPast

    func tick() { ticked = .now }

    /// Returns when the accounts were last asked, so that skipping a look does not put off the next one.
    func look(_ fetch: @escaping @Sendable () async -> Void) async -> Date {
        if Date.now.timeIntervalSince(ticked) < 5 { return last?.date ?? .now }
        if let last, Date.now.timeIntervalSince(last.date) < 30 { await last.task.value; return last.date }
        let look = (date: Date.now, task: Task { await fetch() })
        last = look
        await look.task.value
        return look.date
    }
}

/// Checks off a task without opening the app.
struct CompleteTask: AppIntent {
    static let title: LocalizedStringResource = "Complete Task"
    static let isDiscoverable = false

    @Parameter(title: "Task") var id: String

    init() {}
    init(_ task: TaskItem) { id = task.id }

    func perform() async throws -> some IntentResult {
        let backend = EventKitBackend()
        guard let task = await backend.tasks().first(where: { $0.id == id }) else { throw BackendError.notFound }
        try backend.setCompleted(task, true)
        await NewsLook.shared.tick()
        return .result()
    }
}

enum AlmanakLink {
    static let tasks = URL(string: "almanak://tasks")!
    static let new = URL(string: "almanak://new")!
    /// How long before a call a tap on a small widget joins it instead of opening the day.
    static let joinWindow: TimeInterval = 10 * 60

    /// A widget can only open its own app, which then opens the call.
    static func join(_ link: MeetingLink) -> URL {
        var parts = URLComponents(string: "almanak://join")!
        parts.queryItems = [URLQueryItem(name: "url", value: link.url.absoluteString)]
        return parts.url!
    }

    static func day(_ date: Date) -> URL {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: date)
        return URL(string: "almanak://day/\(parts.year!)-\(parts.month!)-\(parts.day!)")!
    }
}
