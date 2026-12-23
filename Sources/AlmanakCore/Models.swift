import Foundation

public struct Recurrence: Equatable, Hashable, Codable, Sendable {
    public enum Frequency: String, Codable, CaseIterable, Sendable {
        case daily, weekly, monthly, yearly
    }

    public var frequency: Frequency
    public var interval: Int
    /// Calendar weekday numbers, 1 = Sunday.
    public var weekdays: [Int]
    public var until: Date?

    public init(_ frequency: Frequency, interval: Int = 1, weekdays: [Int] = [], until: Date? = nil) {
        self.frequency = frequency
        self.interval = max(1, interval)
        self.weekdays = weekdays
        self.until = until
    }
}

public struct ParsedEntry: Equatable, Sendable {
    public enum Kind: Sendable { case event, task }

    public var kind: Kind = .event
    public var title = ""
    /// Nil only for a task without a due date.
    public var start: Date?
    public var end: Date?
    public var isAllDay = false
    public var location: String?
    public var url: URL?
    public var recurrence: Recurrence?
    public var alertMinutes: Int?
    public var calendarHint: String?
    /// EventKit scale: 0 none, 1 high, 5 medium, 9 low.
    public var priority = 0

    public init() {}
}

/// A named group of calendars and task lists shown together.
public struct CalendarSet: Identifiable, Equatable, Hashable, Codable, Sendable {
    public var id: UUID
    public var name: String
    public var sourceIDs: Set<String>

    public init(id: UUID = UUID(), name: String, sourceIDs: Set<String>) {
        self.id = id
        self.name = name
        self.sourceIDs = sourceIDs
    }
}
