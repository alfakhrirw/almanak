import AlmanakCore
@preconcurrency import EventKit
import SwiftUI

/// Reads and writes every account set up in System Settings, including iCloud, Google and Exchange.
final class EventKitBackend: CalendarBackend {
    let isDemo = false
    var onChange: (() -> Void)?
    private let store = EKEventStore()
    private var observer: NSObjectProtocol?

    init() {
        observer = NotificationCenter.default.addObserver(forName: .EKEventStoreChanged, object: store, queue: .main) { [weak self] _ in
            self?.onChange?()
        }
    }

    deinit { observer.map(NotificationCenter.default.removeObserver) }

    var eventAccess: Access { Self.access(.event) }
    var taskAccess: Access { Self.access(.reminder) }

    private static func access(_ type: EKEntityType) -> Access {
        switch EKEventStore.authorizationStatus(for: type) {
        case .fullAccess: return .allowed
        case .notDetermined: return .notAsked
        default: return .denied
        }
    }

    func requestAccess() async {
        // A refusal shows up in eventAccess and taskAccess, which the interface reads next.
        _ = try? await store.requestFullAccessToEvents()
        _ = try? await store.requestFullAccessToReminders()
        store.reset()
    }

    func refresh() { if eventAccess == .allowed || taskAccess == .allowed { store.refreshSourcesIfNecessary() } }

    func fetchNews() async {
        guard eventAccess == .allowed || taskAccess == .allowed else { return }
        let store = store
        await withTaskGroup(of: Void.self) { group in
            group.addTask { for await _ in NotificationCenter.default.notifications(named: .EKEventStoreChanged, object: store) { return } }
            group.addTask {
                store.refreshSourcesIfNecessary()
                try? await Task.sleep(for: .seconds(4))
            }
            await group.next()
            group.cancelAll()
        }
    }

    func sources() -> [CalendarSource] {
        let events = eventAccess == .allowed ? store.calendars(for: .event).map { source($0, .events) } : []
        let tasks = taskAccess == .allowed ? store.calendars(for: .reminder).map { source($0, .tasks) } : []
        return (events + tasks).sorted { ($0.account, $0.title) < ($1.account, $1.title) }
    }

    private func source(_ calendar: EKCalendar, _ kind: CalendarSource.Kind) -> CalendarSource {
        CalendarSource(
            id: calendar.calendarIdentifier, title: calendar.title, account: calendar.source?.title ?? "Other",
            color: calendar.cgColor.map { Color(cgColor: $0) } ?? .gray, isWritable: calendar.allowsContentModifications, kind: kind
        )
    }

    func defaultSourceID(for kind: CalendarSource.Kind) -> String? {
        (kind == .events ? store.defaultCalendarForNewEvents : store.defaultCalendarForNewReminders())?.calendarIdentifier
    }

    // MARK: Reading

    func events(in interval: DateInterval) async -> [CalendarEvent] {
        guard eventAccess == .allowed else { return [] }
        let store = store
        return await Task.detached(priority: .userInitiated) {
            let predicate = store.predicateForEvents(withStart: interval.start, end: interval.end, calendars: nil)
            return store.events(matching: predicate).compactMap(Self.event)
        }.value
    }

    private static func event(_ item: EKEvent) -> CalendarEvent? {
        guard let id = item.eventIdentifier, let calendar = item.calendar, let start = item.startDate, let end = item.endDate else { return nil }
        let rule = item.recurrenceRules?.count == 1 ? item.recurrenceRules?.first : nil
        let offset = item.alarms?.first { $0.absoluteDate == nil }?.relativeOffset
        return CalendarEvent(
            eventID: id, sourceID: calendar.calendarIdentifier, title: item.title?.nonEmpty ?? "Untitled",
            start: start, end: max(start, end), isAllDay: item.isAllDay,
            location: item.location?.nonEmpty, notes: item.notes?.nonEmpty, url: item.url,
            attendees: (item.attendees ?? []).filter { $0.participantType != .room }.map {
                $0.name ?? $0.url.absoluteString.replacingOccurrences(of: "mailto:", with: "")
            },
            isRecurring: item.hasRecurrenceRules || item.isDetached, recurrence: rule.flatMap(recurrence),
            alertMinutes: offset.map { Int(-$0 / 60) },
            isDeclined: item.attendees?.first { $0.isCurrentUser }?.participantStatus == .declined,
            canEdit: calendar.allowsContentModifications && (item.organizer?.isCurrentUser ?? true)
        )
    }

    func tasks() async -> [TaskItem] {
        guard taskAccess == .allowed else { return [] }
        let open = await reminders(store.predicateForIncompleteReminders(withDueDateStarting: nil, ending: nil, calendars: nil))
        // Tasks finished today stay visible, so a mistaken click can be undone.
        let today = Calendar.current.startOfDay(for: Date())
        let done = await reminders(store.predicateForCompletedReminders(withCompletionDateStarting: today, ending: nil, calendars: nil))
        return open + done
    }

    private func reminders(_ predicate: NSPredicate) async -> [TaskItem] {
        await withCheckedContinuation { continuation in
            store.fetchReminders(matching: predicate) { items in
                continuation.resume(returning: (items ?? []).map { item in
                    TaskItem(
                        id: item.calendarItemIdentifier, sourceID: item.calendar?.calendarIdentifier ?? "", title: item.title?.nonEmpty ?? "Untitled",
                        due: item.dueDateComponents.flatMap { Calendar.current.date(from: $0) }, dueHasTime: item.dueDateComponents?.hour != nil,
                        isCompleted: item.isCompleted, priority: item.priority, notes: item.notes?.nonEmpty,
                        isRecurring: item.hasRecurrenceRules, canEdit: item.calendar?.allowsContentModifications ?? false
                    )
                })
            }
        }
    }

    // MARK: Writing

    /// event(withIdentifier:) returns the first occurrence of a series, so look the exact one up by date.
    private func find(_ event: CalendarEvent) throws -> EKEvent {
        let predicate = store.predicateForEvents(withStart: event.start.addingTimeInterval(-1), end: event.end.addingTimeInterval(1), calendars: nil)
        if let match = store.events(matching: predicate).first(where: { $0.eventIdentifier == event.eventID && $0.startDate == event.start }) { return match }
        if !event.isRecurring, let match = store.event(withIdentifier: event.eventID) { return match }
        throw BackendError.notFound
    }

    private func calendar(_ id: String) throws -> EKCalendar {
        guard let calendar = store.calendar(withIdentifier: id), calendar.allowsContentModifications else { throw BackendError.noCalendar }
        return calendar
    }

    func save(_ draft: EventDraft, scope: EventScope) throws {
        let original = draft.existing.map(EventDraft.init)
        let url = try draft.url.webAddress()
        let item = try draft.existing.map(find) ?? EKEvent(eventStore: store)
        if original?.sourceID != draft.sourceID { item.calendar = try calendar(draft.sourceID) }
        item.title = draft.title
        item.isAllDay = draft.isAllDay
        item.startDate = draft.start
        item.endDate = draft.end
        item.location = draft.location.nonEmpty
        item.notes = draft.notes.nonEmpty
        item.url = url
        // Alerts and rules are only replaced when edited, so ones this app cannot show are kept.
        if original == nil || original?.alertMinutes != draft.alertMinutes {
            item.alarms = draft.alertMinutes.map { [EKAlarm(relativeOffset: -Double($0) * 60)] }
        }
        if original == nil || original?.recurrence != draft.recurrence {
            item.recurrenceRules = draft.recurrence.map { [Self.rule($0)] }
        }
        do {
            try store.save(item, span: scope == .futureEvents ? .futureEvents : .thisEvent, commit: true)
        } catch {
            store.reset()
            throw error
        }
    }

    func delete(_ event: CalendarEvent, scope: EventScope) throws {
        try store.remove(find(event), span: scope == .futureEvents ? .futureEvents : .thisEvent, commit: true)
    }

    private func find(_ task: TaskItem) throws -> EKReminder {
        guard let item = store.calendarItem(withIdentifier: task.id) as? EKReminder else { throw BackendError.notFound }
        return item
    }

    func save(_ draft: TaskDraft) throws {
        let item = try draft.existing.map(find) ?? EKReminder(eventStore: store)
        if draft.existing?.sourceID != draft.sourceID { item.calendar = try calendar(draft.sourceID) }
        item.title = draft.title
        item.notes = draft.notes.nonEmpty
        item.priority = draft.priority
        if draft.existing == nil || draft.existing?.due != draft.due || draft.existing?.dueHasTime != draft.dueHasTime {
            let parts: Set<Calendar.Component> = draft.dueHasTime ? [.year, .month, .day, .hour, .minute] : [.year, .month, .day]
            item.dueDateComponents = draft.due.map { Calendar.current.dateComponents(parts, from: $0) }
            for alarm in item.alarms ?? [] where alarm.absoluteDate != nil { item.removeAlarm(alarm) }
            if let due = draft.due, draft.dueHasTime { item.addAlarm(EKAlarm(absoluteDate: due)) }
        }
        if draft.existing == nil { item.recurrenceRules = draft.recurrence.map { [Self.rule($0)] } }
        do {
            try store.save(item, commit: true)
        } catch {
            store.reset()
            throw error
        }
    }

    func setCompleted(_ task: TaskItem, _ completed: Bool) throws {
        let item = try find(task)
        item.isCompleted = completed
        try store.save(item, commit: true)
    }

    func delete(_ task: TaskItem) throws {
        try store.remove(find(task), commit: true)
    }

    // MARK: Repeat rules

    private static func rule(_ recurrence: Recurrence) -> EKRecurrenceRule {
        let frequency: EKRecurrenceFrequency = switch recurrence.frequency {
        case .daily: .daily
        case .weekly: .weekly
        case .monthly: .monthly
        case .yearly: .yearly
        }
        let days = recurrence.weekdays.compactMap(EKWeekday.init).map { EKRecurrenceDayOfWeek($0) }
        // The end date counts, so include all of it.
        let end = recurrence.until.map { Calendar.current.startOfDay(for: $0).addingTimeInterval(86399) }
        return EKRecurrenceRule(
            recurrenceWith: frequency, interval: recurrence.interval, daysOfTheWeek: days.isEmpty ? nil : days,
            daysOfTheMonth: nil, monthsOfTheYear: nil, weeksOfTheYear: nil, daysOfTheYear: nil, setPositions: nil,
            end: end.map(EKRecurrenceEnd.init(end:))
        )
    }

    private static func recurrence(_ rule: EKRecurrenceRule) -> Recurrence? {
        let extras: [[Any]?] = [rule.daysOfTheMonth, rule.monthsOfTheYear, rule.weeksOfTheYear, rule.daysOfTheYear, rule.setPositions]
        let days = rule.daysOfTheWeek ?? []
        guard extras.allSatisfy({ $0?.isEmpty ?? true }), days.allSatisfy({ $0.weekNumber == 0 }),
              (rule.recurrenceEnd?.occurrenceCount ?? 0) == 0 else { return nil }
        let frequency: Recurrence.Frequency
        switch rule.frequency {
        case .daily: frequency = .daily
        case .weekly: frequency = .weekly
        case .monthly where days.isEmpty: frequency = .monthly
        case .yearly where days.isEmpty: frequency = .yearly
        default: return nil
        }
        return Recurrence(frequency, interval: rule.interval, weekdays: days.map(\.dayOfTheWeek.rawValue).sorted(), until: rule.recurrenceEnd?.endDate)
    }
}
