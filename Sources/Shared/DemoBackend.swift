import AlmanakCore
import SwiftUI

/// Sample data held in memory, started with `--demo`. It never touches real calendars.
final class DemoBackend: CalendarBackend {
    let isDemo = true
    let eventAccess = Access.allowed
    let taskAccess = Access.allowed
    var onChange: (() -> Void)?
    private var allEvents: [CalendarEvent] = []
    private var allTasks: [TaskItem] = []

    private let allSources = [
        CalendarSource(id: "work", title: "Work", account: "Sample account", color: .blue, isWritable: true, kind: .events),
        CalendarSource(id: "personal", title: "Personal", account: "Sample account", color: .green, isWritable: true, kind: .events),
        CalendarSource(id: "holidays", title: "Holidays", account: "Sample subscriptions", color: .orange, isWritable: false, kind: .events),
        CalendarSource(id: "todo", title: "To do", account: "Sample account", color: .purple, isWritable: true, kind: .tasks),
    ]

    init() {
        let calendar = Calendar.current
        let today = calendar.startOfDay(for: Date())
        func at(_ day: Int, _ hour: Double) -> Date { calendar.date(byAdding: .minute, value: Int(hour * 60), to: calendar.date(byAdding: .day, value: day, to: today)!)! }
        func add(_ title: String, _ source: String, _ day: Int, _ from: Double, _ to: Double, allDay: Bool = false, configure: (inout CalendarEvent) -> Void = { _ in }) {
            var event = CalendarEvent(eventID: UUID().uuidString, sourceID: source, title: title, start: at(day, from), end: at(day, to), isAllDay: allDay, canEdit: source != "holidays")
            configure(&event)
            allEvents.append(event)
        }
        for day in -7...21 where !calendar.isDateInWeekend(at(day, 0)) {
            add("Sample standup", "work", day, 9.5, 9.75) {
                $0.isRecurring = true
                $0.recurrence = Recurrence(.weekly, weekdays: [2, 3, 4, 5, 6])
                $0.url = URL(string: "https://meet.google.com/sample-link")
            }
        }
        add("Sample design review", "work", 0, 13, 14.5) { $0.location = "Room 2" }
        add("Sample one-to-one", "work", 0, 14, 14.5)
        add("Sample gym session", "personal", 0, 18, 19)
        add("Sample lunch", "personal", 1, 12, 13) { $0.location = "Senopati" }
        add("Sample planning workshop", "work", 1, 13.5, 16) { $0.notes = "Bring the draft plan." }
        add("Sample invitation, declined", "work", 2, 10, 11) { $0.isDeclined = true; $0.canEdit = false }
        add("Sample late flight", "personal", 3, 22, 25.5)
        add("Sample trip", "personal", 4, 0, 72, allDay: true) { $0.end = at(6, 0) }
        add("Sample public holiday", "holidays", 2, 0, 0, allDay: true)
        for hour in 0..<6 { add("Sample busy day \(hour + 1)", hour % 2 == 0 ? "work" : "personal", 8, 9 + Double(hour), 10 + Double(hour)) }

        allTasks = [
            TaskItem(id: "1", sourceID: "todo", title: "Sample overdue task", due: at(-1, 0)),
            TaskItem(id: "2", sourceID: "todo", title: "Sample task for today", due: at(0, 17), dueHasTime: true, priority: 1),
            TaskItem(id: "3", sourceID: "todo", title: "Sample task for tomorrow", due: at(1, 0)),
            TaskItem(id: "4", sourceID: "todo", title: "Sample task without a date"),
        ]
    }

    func requestAccess() async {}
    func refresh() {}
    func fetchNews() async {}
    func sources() -> [CalendarSource] { allSources }
    func defaultSourceID(for kind: CalendarSource.Kind) -> String? { kind == .events ? "personal" : "todo" }
    func tasks() async -> [TaskItem] { allTasks }

    func events(in interval: DateInterval) async -> [CalendarEvent] {
        allEvents.filter { $0.start < interval.end && ($0.end > interval.start || $0.isAllDay && $0.end >= interval.start) }
    }

    func save(_ draft: EventDraft, scope: EventScope) throws {
        var event = CalendarEvent(eventID: draft.existing?.eventID ?? UUID().uuidString, sourceID: draft.sourceID, title: draft.title, start: draft.start, end: draft.end, isAllDay: draft.isAllDay)
        event.location = draft.location.nonEmpty
        event.notes = draft.notes.nonEmpty
        event.url = try draft.url.webAddress()
        event.recurrence = draft.recurrence
        event.isRecurring = draft.recurrence != nil
        event.alertMinutes = draft.alertMinutes
        if let existing = draft.existing { try delete(existing, scope: .thisEvent) }
        allEvents.append(event)
        onChange?()
    }

    func delete(_ event: CalendarEvent, scope: EventScope) throws {
        guard let index = allEvents.firstIndex(where: { $0.id == event.id }) else { throw BackendError.notFound }
        allEvents.remove(at: index)
        onChange?()
    }

    func save(_ draft: TaskDraft) throws {
        let task = TaskItem(id: draft.existing?.id ?? UUID().uuidString, sourceID: draft.sourceID, title: draft.title, due: draft.due, dueHasTime: draft.dueHasTime, priority: draft.priority, notes: draft.notes.nonEmpty)
        allTasks.removeAll { $0.id == task.id }
        allTasks.append(task)
        onChange?()
    }

    func setCompleted(_ task: TaskItem, _ completed: Bool) throws {
        guard let index = allTasks.firstIndex(where: { $0.id == task.id }) else { throw BackendError.notFound }
        allTasks[index].isCompleted = completed
        onChange?()
    }

    func delete(_ task: TaskItem) throws {
        allTasks.removeAll { $0.id == task.id }
        onChange?()
    }
}
