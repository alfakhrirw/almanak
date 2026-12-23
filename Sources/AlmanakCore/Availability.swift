import Foundation

/// Finds open times to offer someone.
public struct Availability: Sendable {
    public var calendar: Calendar
    public var startHour: Int
    public var endHour: Int
    public var includeWeekends: Bool

    public init(calendar: Calendar, startHour: Int = 9, endHour: Int = 17, includeWeekends: Bool = false) {
        self.calendar = calendar
        self.startHour = startHour
        self.endHour = endHour
        self.includeWeekends = includeWeekends
    }

    /// Slots of `duration` that start on `step` boundaries, avoid `busy` and never start before `now`.
    public func slots(
        from firstDay: Date, days: Int, duration: TimeInterval, step: TimeInterval = 30 * 60,
        busy: [DateInterval], now: Date
    ) -> [DateInterval] {
        guard duration > 0, step > 0, endHour > startHour else { return [] }
        var result: [DateInterval] = []
        for offset in 0..<max(0, days) {
            guard let day = calendar.date(byAdding: .day, value: offset, to: calendar.startOfDay(for: firstDay)),
                  includeWeekends || !calendar.isDateInWeekend(day),
                  let open = calendar.date(bySettingHour: startHour, minute: 0, second: 0, of: day)
            else { continue }
            let close = endHour >= 24
                ? calendar.date(byAdding: .day, value: 1, to: day)!
                : calendar.date(bySettingHour: endHour, minute: 0, second: 0, of: day)!
            var cursor = open
            while cursor.addingTimeInterval(duration) <= close {
                let slot = DateInterval(start: cursor, duration: duration)
                let clash = busy.contains { $0.start < slot.end && $0.end > slot.start }
                if cursor >= now && !clash { result.append(slot) }
                cursor = cursor.addingTimeInterval(step)
            }
        }
        return result
    }

    /// A message to paste into chat or email.
    public static func message(for slots: [DateInterval], title: String, calendar: Calendar, indonesian: Bool) -> String {
        let locale = Locale(identifier: indonesian ? "id_ID" : "en_GB")
        let day = DateFormatter()
        day.calendar = calendar
        day.timeZone = calendar.timeZone
        day.locale = locale
        day.dateFormat = "EEEE, d MMMM"
        let time = DateFormatter()
        time.calendar = calendar
        time.timeZone = calendar.timeZone
        time.locale = locale
        time.dateFormat = indonesian ? "HH.mm" : "HH:mm"

        let subject = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let intro: String
        if indonesian {
            intro = subject.isEmpty ? "Saya bisa di waktu berikut:" : "Untuk \(subject), saya bisa di waktu berikut:"
        } else {
            intro = subject.isEmpty ? "I'm free at these times:" : "For \(subject), I'm free at these times:"
        }
        var lines = [intro, ""]
        let groups = Dictionary(grouping: slots) { calendar.startOfDay(for: $0.start) }
        for key in groups.keys.sorted() {
            let times = groups[key]!.sorted { $0.start < $1.start }
                .map { "\(time.string(from: $0.start))-\(time.string(from: $0.end))" }
            lines.append("\(day.string(from: key)): \(times.joined(separator: ", "))")
        }
        let zone = calendar.timeZone.localizedName(for: .shortStandard, locale: locale) ?? calendar.timeZone.identifier
        lines += ["", indonesian ? "Zona waktu: \(zone). Mana yang cocok?" : "Time zone: \(zone). Which one suits you?"]
        return lines.joined(separator: "\n")
    }
}
