import AlmanakCore
import SwiftUI

enum CalendarItem: Identifiable {
    case event(CalendarEvent), task(TaskItem)

    var id: String {
        switch self {
        case .event(let event): return event.id
        case .task(let task): return "task-\(task.id)"
        }
    }

    /// Events first by day-long then start time, followed by tasks.
    @MainActor static func items(_ model: AppModel, on days: [Date], where include: (CalendarEvent) -> Bool = { _ in true }) -> [CalendarItem] {
        guard let first = days.first, let last = days.last else { return [] }
        // An event shorter than a day belongs to the day it starts, even when it ends after midnight.
        let events = model.events.filter { event in
            let start = model.calendar.startOfDay(for: event.start)
            return include(event) && start <= last && (event.spansDays ? model.lastDay(event) : start) >= first
        }
        let tasks = model.tasks.filter { task in task.due.map { $0 >= first && $0 < model.day(1, after: last) } ?? false }
        return (events.filter(\.spansDays) + events.filter { !$0.spansDays }).map(CalendarItem.event) + tasks.map(CalendarItem.task)
    }
}

/// Which days of a row an item covers, and how many rows of bars they need.
@MainActor enum SpanLayout {
    static func span(_ item: CalendarItem, days: [Date], model: AppModel) -> ClosedRange<Int> {
        let first: Date, last: Date
        switch item {
        case .event(let event): 
            first = model.calendar.startOfDay(for: event.start)
            last = event.spansDays ? model.lastDay(event) : first
        case .task(let task): (first, last) = (task.due!, task.due!)
        }
        let start = days.lastIndex { $0 <= first } ?? 0
        return start...max(start, days.lastIndex { $0 <= last } ?? 0)
    }

    static func laneCount(_ items: [CalendarItem], days: [Date], model: AppModel) -> Int {
        (DayLayout.lanes(items.map { span($0, days: days, model: model) }).max() ?? -1) + 1
    }
}

/// The current time across a day. It lies behind the events: over one, it would look like the line through a declined event.
struct NowLine: View {
    let width: CGFloat
    var body: some View { Rectangle().fill(Color.accentColor).frame(width: width, height: 1.5).allowsHitTesting(false).accessibilityHidden(true) }
}

/// The start of that line. It lies above the events, so the time still shows during one.
struct NowDot: View {
    var body: some View { Circle().fill(Color.accentColor).frame(width: 8, height: 8).offset(x: -4, y: -3.25).allowsHitTesting(false).accessibilityElement() }
}
