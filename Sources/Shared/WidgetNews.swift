import CryptoKit
import Foundation
import WidgetKit

/// Tells the widgets to look again, but only when something they show has changed: the system allows each widget a limited number of updates a day.
@MainActor
enum WidgetNews {
    /// What the widgets show: this month, and at least the next two weeks.
    nonisolated static func interval(from now: Date, calendar: Calendar = .current) -> DateInterval {
        let month = calendar.dateInterval(of: .month, for: now)!
        return DateInterval(start: month.start, end: max(month.end, now.addingTimeInterval(14 * 86400)))
    }

    static func check(_ backend: CalendarBackend, _ defaults: UserDefaults) async {
        guard !backend.isDemo else { return }
        // Whole days, so that the time of the check makes no difference.
        let today = Calendar.current.startOfDay(for: Date())
        let events = await backend.events(in: interval(from: today)), tasks = await backend.tasks()
        guard !Task.isCancelled else { return }
        let parts = events.map { "\($0.eventID)|\($0.sourceID)|\($0.title)|\($0.start.timeIntervalSince1970)|\($0.end.timeIntervalSince1970)|\($0.isAllDay)|\($0.isDeclined)|\($0.location ?? "")|\($0.url?.absoluteString ?? "")|\($0.notes ?? "")" }.sorted()
            + tasks.map { "\($0.id)|\($0.sourceID)|\($0.title)|\($0.due?.timeIntervalSince1970 ?? 0)|\($0.dueHasTime)|\($0.isCompleted)" }.sorted()
            + backend.sources().map { "\($0.id)|\($0.color)" }.sorted()
            + (defaults.stringArray(forKey: Keys.hidden) ?? []).sorted()
            + [defaults.string(forKey: Keys.activeSet) ?? "", "\(backend.eventAccess)|\(backend.taskAccess)"]
            + defaults.calendarSets.map { "\($0.id)|\($0.sourceIDs.sorted())" }
        // Only a fingerprint is kept, never the events.
        let mark = SHA256.hash(data: Data(parts.joined(separator: "\n").utf8)).map { String(format: "%02x", $0) }.joined()
        guard mark != defaults.string(forKey: Keys.widgetMark) else { return }
        defaults.set(mark, forKey: Keys.widgetMark)
        WidgetCenter.shared.reloadAllTimelines()
    }
}
