import AlmanakCore
import SwiftUI

struct CalendarSource: Identifiable, Hashable {
    enum Kind { case events, tasks }
    let id: String
    let title: String
    let account: String
    let color: Color
    let isWritable: Bool
    let kind: Kind
}

struct CalendarEvent: Identifiable, Hashable {
    let eventID: String
    let sourceID: String
    var title: String
    var start: Date
    /// For all-day events, any moment on the last day.
    var end: Date
    var isAllDay = false
    var location: String?
    var notes: String?
    var url: URL?
    var attendees: [String] = []
    var isRecurring = false
    /// Nil for a recurring event means the rule is too complex to edit here.
    var recurrence: Recurrence?
    var alertMinutes: Int?
    var isDeclined = false
    var canEdit = true

    /// Occurrences of a repeating event share an eventID.
    var id: String { "\(eventID)@\(start.timeIntervalSinceReferenceDate)" }
    var link: MeetingLink? { MeetingLink.find(in: [url?.absoluteString, location, notes]) }
    var spansDays: Bool { isAllDay || end.timeIntervalSince(start) >= 86400 }

    /// An event that ends at midnight does not occupy the next day.
    func lastDay(in calendar: Calendar) -> Date {
        calendar.startOfDay(for: isAllDay ? end : max(start, end.addingTimeInterval(-1)))
    }

    func occurs(on day: Date, in calendar: Calendar) -> Bool {
        calendar.startOfDay(for: start) <= day && lastDay(in: calendar) >= day
    }
}

struct TaskItem: Identifiable, Hashable {
    let id: String
    let sourceID: String
    var title: String
    var due: Date?
    var dueHasTime = false
    var isCompleted = false
    var priority = 0
    var notes: String?
    var isRecurring = false
    var canEdit = true
}

struct EventDraft: Equatable {
    var existing: CalendarEvent?
    var title = ""
    var start: Date
    var end: Date
    var isAllDay = false
    var sourceID: String
    var location = ""
    var notes = ""
    var url = ""
    var recurrence: Recurrence?
    var alertMinutes: Int?

    init(title: String = "", start: Date, end: Date, isAllDay: Bool = false, sourceID: String) {
        self.title = title
        self.start = start
        self.end = end
        self.isAllDay = isAllDay
        self.sourceID = sourceID
    }

    init(_ event: CalendarEvent) {
        self.init(title: event.title, start: event.start, end: event.end, isAllDay: event.isAllDay, sourceID: event.sourceID)
        existing = event
        location = event.location ?? ""
        notes = event.notes ?? ""
        url = event.url?.absoluteString ?? ""
        recurrence = event.recurrence
        alertMinutes = event.alertMinutes
    }
}

struct TaskDraft: Equatable {
    var existing: TaskItem?
    var title = ""
    var due: Date?
    var dueHasTime = false
    var sourceID: String
    var notes = ""
    var priority = 0
    var recurrence: Recurrence?

    init(title: String = "", due: Date? = nil, dueHasTime: Bool = false, sourceID: String) {
        self.title = title
        self.due = due
        self.dueHasTime = dueHasTime
        self.sourceID = sourceID
    }

    init(_ task: TaskItem) {
        self.init(title: task.title, due: task.due, dueHasTime: task.dueHasTime, sourceID: task.sourceID)
        existing = task
        notes = task.notes ?? ""
        priority = task.priority
    }
}

enum EventScope { case thisEvent, futureEvents }

enum Access { case notAsked, allowed, denied }

enum BackendError: LocalizedError {
    case notFound, noCalendar, invalidLink

    var errorDescription: String? {
        switch self {
        case .notFound: return "This item was changed or deleted somewhere else. The calendar has been refreshed."
        case .noCalendar: return "Choose a calendar or list that allows changes."
        case .invalidLink: return "The link is not a valid web address."
        }
    }
}

protocol CalendarBackend: AnyObject {
    var isDemo: Bool { get }
    var eventAccess: Access { get }
    var taskAccess: Access { get }
    /// Called on the main thread when data changes outside the app.
    var onChange: (() -> Void)? { get set }

    func requestAccess() async
    /// Asks the system to fetch from Google, Exchange and other servers. New data arrives through `onChange`.
    func refresh()
    /// The same, but waits a few seconds for the news to arrive.
    func fetchNews() async
    func sources() -> [CalendarSource]
    func defaultSourceID(for kind: CalendarSource.Kind) -> String?
    func events(in interval: DateInterval) async -> [CalendarEvent]
    func tasks() async -> [TaskItem]
    func save(_ draft: EventDraft, scope: EventScope) throws
    func delete(_ event: CalendarEvent, scope: EventScope) throws
    func save(_ draft: TaskDraft) throws
    func setCompleted(_ task: TaskItem, _ completed: Bool) throws
    func delete(_ task: TaskItem) throws
}

extension String {
    var nonEmpty: String? {
        let trimmed = trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// Nil when empty. Throws when it cannot be a web address.
    func webAddress() throws -> URL? {
        guard let text = nonEmpty else { return nil }
        guard let url = URL(string: text.contains("://") ? text : "https://" + text), url.host() != nil else { throw BackendError.invalidLink }
        return url
    }
}
