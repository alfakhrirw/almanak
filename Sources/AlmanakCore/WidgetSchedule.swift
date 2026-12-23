import Foundation

/// How long a widget waits before it reads the calendars again.
public enum WidgetSchedule {
    /// The system gives each widget about 40 to 70 updates a day. This asks for 64, most of them when meetings happen.
    public static func wait(at date: Date, calendar: Calendar) -> TimeInterval {
        switch calendar.component(.hour, from: date) {
        case 8..<20: 15 * 60
        case 6..<8, 20..<22: 30 * 60
        default: 60 * 60
        }
    }
}
