import AlmanakCore
import SwiftUI

extension Date {
    var timeText: String { formatted(date: .omitted, time: .shortened) }
}

/// Text colors that stay at 4.5:1 or better on the app's backgrounds, in light and dark.
/// The system's secondary gray is only about 4:1 on white, too faint for small text.
extension ShapeStyle where Self == Color {
    static var quiet: Color { .primary.opacity(0.8) }
    /// Examples inside empty fields: fainter than typed text, still 4.5:1.
    static var hint: Color { .primary.opacity(0.62) }
    static var today: Color { .accentColor.mix(with: .primary, by: 0.6) }
    static var problem: Color { .red.mix(with: .primary, by: 0.6) }
}

func timeRange(_ event: CalendarEvent) -> String {
    let calendar = Calendar.current
    if event.isAllDay {
        let first = event.start.formatted(.dateTime.weekday().day().month())
        guard !calendar.isDate(event.start, inSameDayAs: event.end) else { return "\(first), all day" }
        return "\(first) to \(event.end.formatted(.dateTime.weekday().day().month()))"
    }
    func full(_ date: Date) -> String { "\(date.formatted(.dateTime.weekday().day().month())), \(date.timeText)" }
    let start = full(event.start)
    let end = calendar.isDate(event.start, inSameDayAs: event.end) ? event.end.timeText : full(event.end)
    return "\(start) to \(end)"
}

/// "in 12 min", "in 2 h 5 min" or "now".
func countdown(to date: Date, from now: Date) -> String {
    let minutes = Int((date.timeIntervalSince(now) / 60).rounded(.up))
    if minutes <= 0 { return "now" }
    if minutes < 60 { return "in \(minutes) min" }
    let hours = minutes / 60, rest = minutes % 60
    if hours >= 24 { return "in \(hours / 24) d" }
    return rest == 0 ? "in \(hours) h" : "in \(hours) h \(rest) min"
}

extension Recurrence {
    var text: String {
        let unit: String = switch frequency {
        case .daily: "day"
        case .weekly: "week"
        case .monthly: "month"
        case .yearly: "year"
        }
        var text = interval == 1 ? "Every \(unit)" : "Every \(interval) \(unit)s"
        if weekdays == [2, 3, 4, 5, 6] {
            text = interval == 1 ? "Every weekday" : text + " on weekdays"
        } else if !weekdays.isEmpty {
            let names = weekdays.map { Calendar.current.weekdaySymbols[$0 - 1] }
            text = (interval == 1 ? "Every " : text + " on ") + names.formatted(.list(type: .and))
        }
        if let until { text += " until \(until.formatted(date: .abbreviated, time: .omitted))" }
        return text
    }
}

func alertText(_ minutes: Int) -> String {
    if minutes == 0 { return "At start time" }
    if minutes < 0 { return "\(-minutes) min after start" }
    if minutes % 1440 == 0 { return minutes == 1440 ? "1 day before" : "\(minutes / 1440) days before" }
    if minutes % 60 == 0 { return minutes == 60 ? "1 hour before" : "\(minutes / 60) hours before" }
    return "\(minutes) min before"
}

/// The calendar's color. Always shown next to its name or an event that names it.
struct CalendarDot: View {
    @Environment(\.backgroundProminence) private var prominence
    let color: Color
    var body: some View {
        Circle().fill(color).frame(width: 8, height: 8)
            // On a selected row the accent color can match the dot.
            .overlay { if prominence == .increased { Circle().stroke(.white, lineWidth: 1.5) } }
            .accessibilityHidden(true)
    }
}
