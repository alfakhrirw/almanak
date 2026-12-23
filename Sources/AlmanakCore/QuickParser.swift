import Foundation

/// Turns a sentence in English or Indonesian into an event or task.
public struct QuickParser: Sendable {
    public var calendar: Calendar
    public var now: Date
    /// Reads 5/12 as 5 December when true, May 12 when false.
    public var dayFirst: Bool
    public var defaultDuration: TimeInterval

    public init(calendar: Calendar = .current, now: Date = Date(), dayFirst: Bool = true, defaultDuration: TimeInterval = 3600) {
        self.calendar = calendar
        self.now = now
        self.dayFirst = dayFirst
        self.defaultDuration = defaultDuration
    }

    // MARK: Vocabulary

    private static let weekday = "(?:monday|mon|tuesday|tues|tue|wednesday|wed|thursday|thurs|thur|thu|friday|fri|saturday|sat|sunday|sun|senin|selasa|rabu|kamis|jum'?at|sabtu|minggu|ahad)"
    private static let month = "(?:january|januari|jan|february|februari|feb|march|maret|mar|april|apr|may|mei|june|juni|jun|july|juli|jul|august|agustus|aug|agu|ags|september|sept|sep|october|oktober|oct|okt|november|nov|nop|december|desember|dec|des)"
    private static let to = "(?:-|\\u2013|\\u2014|to|until|till|sampai|hingga|s/d)"
    private static let ordinal = "(?:st|nd|rd|th)"

    private static func weekdayNumber(_ word: String) -> Int? {
        switch word.lowercased().prefix(3) {
        case "sun", "min", "aha": return 1
        case "mon", "sen": return 2
        case "tue", "sel": return 3
        case "wed", "rab": return 4
        case "thu", "kam": return 5
        case "fri", "jum": return 6
        case "sat", "sab": return 7
        default: return nil
        }
    }

    private static func monthNumber(_ word: String) -> Int? {
        switch word.lowercased().prefix(3) {
        case "jan": return 1
        case "feb": return 2
        case "mar": return 3
        case "apr": return 4
        case "may", "mei": return 5
        case "jun": return 6
        case "jul": return 7
        case "aug", "agu", "ags": return 8
        case "sep": return 9
        case "oct", "okt": return 10
        case "nov", "nop": return 11
        case "dec", "des": return 12
        default: return nil
        }
    }

    /// A clock time. The suffix keeps group names unique when a pattern holds two times.
    private static func time(_ n: Int) -> String {
        "(?:(?<w\(n)>noon|midday|midnight|tengah hari|tengah malam)\\b"
            + "|(?<h\(n)>\\d{1,2})(?:[:.](?<m\(n)>[0-5]\\d))?"
            + "(?:\\s*(?<p\(n)>a\\.?m\\.?|p\\.?m\\.?|in the morning|in the afternoon|in the evening|at night|pagi|siang|sore|malam))?(?!\\w|[:.]\\d))"
    }

    private enum DayPart {
        case morning, midday, afternoon, evening

        init?(_ word: String) {
            let word = word.lowercased()
            if word.hasSuffix("morning") || word == "pagi" { self = .morning }
            else if word == "siang" { self = .midday }
            else if word.hasSuffix("afternoon") || word == "sore" { self = .afternoon }
            else if word.hasSuffix("evening") || word.hasSuffix("night") || word == "malam" { self = .evening }
            else { return nil }
        }

        var defaultHour: Int {
            switch self {
            case .morning: return 9
            case .midday: return 13
            case .afternoon: return 15
            case .evening: return 19
            }
        }

        func apply(to hour: Int) -> Int {
            guard hour <= 12 else { return hour }
            switch self {
            case .morning: return hour == 12 ? 0 : hour
            case .midday: return hour < 7 ? hour + 12 : hour
            case .afternoon: return hour == 12 ? 12 : hour + 12
            // "jam 1 malam" is one in the morning.
            case .evening: return hour == 12 ? 24 : (hour < 5 ? hour : hour + 12)
            }
        }
    }

    private struct DateHit {
        var range: NSRange
        var date: Date
        var end: Date?
        var isWeekday = false
    }

    // MARK: Parsing

    public func parse(_ input: String) -> ParsedEntry {
        var entry = ParsedEntry()
        var text = Workspace(input)

        if let match = text.take("https?://\\S+") { entry.url = URL(string: match.text) }
        if let match = text.take("(?<!\\S)/(?<name>[\\p{L}\\d_-]+)(?!\\S)") { entry.calendarHint = match["name"] }
        entry.alertMinutes = takeAlert(&text)
        if text.take("^\\s*(?:to-?do:?|task:?|tugas:?|remind me to|reminder to|reminder:?|ingatkan(?: saya| aku)?(?: untuk)?)\\s+(?=\\S)") != nil {
            entry.kind = .task
        }
        if let match = text.take("(?<!\\S)(?<marks>!{1,3})(?!\\S)") {
            entry.priority = [1: 9, 2: 5, 3: 1][match["marks"]!.count]!
        }
        var recurrence = takeRecurrence(&text)
        let duration = takeDuration(&text)
        let exactStart = takeOffset(&text)

        var dayPart: DayPart?
        var hits = takeDates(&text, dayPart: &dayPart)
        if recurrence != nil, let index = hits.lastIndex(where: { text.takeBefore($0.range, "(?:until|till|sampai|hingga)") }) {
            recurrence?.until = hits.remove(at: index).date
        }

        var isToday = false
        if let match = text.take("(?:(?<pre>in the|this|nanti)\\s+|(?<=\\x01\\s{1,3}))(?<part>morning|afternoon|evening|night|pagi|siang|sore|malam)\\b(?:\\s+ini\\b)?") {
            dayPart = DayPart(match["part"]!)
            isToday = match["pre"] != nil && match["pre"]!.lowercased() != "in the"
        } else if let match = text.take("\\b(?<part>pagi|siang|sore|malam)\\s+ini\\b") {
            dayPart = DayPart(match["part"]!)
            isToday = true
        }

        let times = takeTimes(&text, dayPart: dayPart)

        // Two dates form a range only when nothing but a connector sits between them.
        var lastDay: Date?
        if hits.count > 1 {
            let gap = NSRange(location: NSMaxRange(hits[0].range), length: hits[1].range.location - NSMaxRange(hits[0].range))
            if gap.length > 0, text.joins(gap, with: Self.to) {
                var end = hits[1].date
                if end < hits[0].date, hits[1].isWeekday { end = add(.day, 7, to: end) }
                if end >= hits[0].date { lastDay = end }
                text.consume(gap)
            }
            for hit in hits.dropFirst(lastDay == nil ? 1 : 2) { text.restore(hit.range) }
        } else if let end = hits.first?.end {
            lastDay = end
        }

        entry.location = takeLocation(&text)
        entry.title = text.remainder()
        entry.recurrence = recurrence

        // MARK: Resolve the dates

        let today = calendar.startOfDay(for: now)
        var start: Date
        if let exactStart {
            start = exactStart
        } else {
            var day = hits.first?.date
            if day == nil, isToday { day = today }
            let clock = times.first ?? dayPart.map { (hour: $0.defaultHour, minute: 0) }

            if day == nil, let recurrence, !recurrence.weekdays.isEmpty {
                day = (0..<8).map { add(.day, $0, to: today) }.first { candidate in
                    recurrence.weekdays.contains(calendar.component(.weekday, from: candidate))
                        && (clock.map { at($0, on: candidate) > now } ?? true)
                }
            }

            if let clock {
                start = at(clock, on: day ?? today)
                if day == nil, start <= now { start = at(clock, on: add(.day, 1, to: today)) }
            } else if let day {
                start = day
                entry.isAllDay = true
            } else if entry.kind == .task && recurrence == nil {
                return entry
            } else if recurrence != nil || entry.kind == .task {
                start = today
                entry.isAllDay = true
            } else {
                let hour = calendar.dateInterval(of: .hour, for: now)!.start
                start = add(.hour, 1, to: hour)
            }
        }
        entry.start = start
        guard entry.kind == .event else { return entry }

        if entry.isAllDay {
            entry.end = lastDay ?? duration.map { add(.day, max(0, Int($0 / 86400) - 1), to: start) } ?? start
        } else if times.count > 1 {
            var end = at(times[1], on: lastDay ?? calendar.startOfDay(for: start))
            if end <= start { end = add(.day, 1, to: end) }
            entry.end = end
        } else {
            entry.end = start.addingTimeInterval(duration ?? defaultDuration)
        }
        return entry
    }

    // MARK: Recognizers

    private func takeAlert(_ text: inout Workspace) -> Int? {
        let unit = "(?<unit>minutes?|mins?|menit|hours?|hrs?|jam|days?|hari)"
        let pattern = "\\b(?:with )?(?:an? )?(?:alert|alarm|remind(?: me)?|reminder|ingatkan|pengingat)\\s+(?<n>\\d+)\\s*\(unit)\\b(?:\\s+(?:before|earlier|sebelumnya|sebelum))?"
        guard let match = text.take(pattern), let n = Int(match["n"]!) else { return nil }
        return Int(Self.seconds(n: Double(n), unit: match["unit"]!) / 60)
    }

    private static func seconds(n: Double, unit: String) -> TimeInterval {
        let unit = unit.lowercased()
        if unit.hasPrefix("d") || unit == "hari" { return n * 86400 }
        if unit.hasPrefix("h") || unit == "jam" { return n * 3600 }
        return n * 60
    }

    private func takeDuration(_ text: inout Workspace) -> TimeInterval? {
        if text.take("\\b(?:for half an hour|selama setengah jam)\\b") != nil { return 1800 }
        if text.take("\\b(?:for an hour|selama sejam)\\b") != nil { return 3600 }
        let pattern = "\\b(?:for|selama)\\s+(?<n>\\d+(?:[.,]\\d+)?)\\s*(?<unit>hours?|hrs?|h|jam|minutes?|mins?|menit|m|days?|hari)"
            + "(?:\\s*(?:and |dan )?(?<n2>\\d+)\\s*(?:minutes?|mins?|menit|m))?\\b"
        guard let match = text.take(pattern),
              let n = Double(match["n"]!.replacingOccurrences(of: ",", with: ".")) else { return nil }
        return Self.seconds(n: n, unit: match["unit"]!) + (match["n2"].flatMap(Double.init) ?? 0) * 60
    }

    /// "in 30 minutes", "2 jam lagi".
    private func takeOffset(_ text: inout Workspace) -> Date? {
        let unit = "(?<unit>minutes?|mins?|menit|hours?|hrs?|jam)"
        guard let match = text.take("\\b(?:in|dalam)\\s+(?<n>\\d+)\\s*\(unit)\\b") ?? text.take("\\b(?<n>\\d+)\\s*\(unit)\\s+lagi\\b"),
              let n = Double(match["n"]!) else { return nil }
        let date = now.addingTimeInterval(Self.seconds(n: n, unit: match["unit"]!))
        return calendar.dateInterval(of: .minute, for: date)!.start
    }

    private func takeRecurrence(_ text: inout Workspace) -> Recurrence? {
        let every = "\\b(?:every|each|setiap|tiap)"
        if text.take("\(every)\\s+(?:weekday|hari kerja)\\b") != nil || text.take("\\bon weekdays\\b") != nil {
            return Recurrence(.weekly, weekdays: [2, 3, 4, 5, 6])
        }
        // "setiap minggu" means every week; "setiap hari minggu" means every Sunday.
        if text.take("\\bweekly\\b|\(every)\\s+(?:week|minggu)\\b(?!\\s*(?:,|dan)\\s*\(Self.weekday)\\b)") != nil {
            return Recurrence(.weekly)
        }
        let list = "\(Self.weekday)(?:\\s*(?:,|&|and|dan)\\s*(?:and |dan )?\(Self.weekday))*"
        if let match = text.take("\(every)\\s+(?<other>other\\s+)?(?:hari\\s+)?(?<list>\(list))\\b") {
            let days = Workspace.all(Self.weekday, in: match["list"]!).compactMap(Self.weekdayNumber)
            return Recurrence(.weekly, interval: match["other"] == nil ? 1 : 2, weekdays: Array(Set(days)).sorted())
        }
        let units: [(String, Recurrence.Frequency)] = [
            ("days?|hari", .daily), ("weeks?|minggu", .weekly), ("months?|bulan", .monthly), ("years?|tahun", .yearly),
        ]
        for (unit, frequency) in units {
            if let match = text.take("\(every)\\s+(?:(?<n>\\d+)\\s+|(?<other>other)\\s+)?(?:\(unit))\\b") {
                return Recurrence(frequency, interval: match["n"].flatMap(Int.init) ?? (match["other"] == nil ? 1 : 2))
            }
        }
        for (word, frequency) in [("daily", Recurrence.Frequency.daily), ("monthly", .monthly), ("yearly|annually", .yearly)]
        where text.take("\\b(?:\(word))\\b") != nil {
            return Recurrence(frequency)
        }
        return nil
    }

    private func takeDates(_ text: inout Workspace, dayPart: inout DayPart?) -> [DateHit] {
        let today = calendar.startOfDay(for: now)
        var hits: [DateHit] = []

        while let m = text.take("(?:\\bon\\s+)?\\b(?<y>\\d{4})-(?<m>\\d{2})-(?<d>\\d{2})\\b") {
            if let date = date(year: Int(m["y"]!), month: Int(m["m"]!)!, day: Int(m["d"]!)!) { hits.append(DateHit(range: m.range, date: date)) }
        }
        let numeric = "(?:\\b(?:on|tanggal|tgl\\.?)\\s+)?(?<![\\w/.])(?!24/7)(?<a>\\d{1,2})/(?<b>\\d{1,2})(?:/(?<y>\\d{4}|\\d{2}))?(?![\\w/])"
        while let m = text.take(numeric, where: { numericDate($0) != nil }) {
            hits.append(DateHit(range: m.range, date: numericDate(m)!))
        }
        let day2 = "(?:\\s*\(Self.to)\\s*(?<d2>\\d{1,2})(?!\\d|\\s*[ap]\\.?m|[:.]\\d)\(Self.ordinal)?)?"
        let dayMonth = "(?:\\b(?:on\\s+)?(?:the|tanggal|tgl\\.?|on)\\s+)?(?<![\\w:.])(?<d>\\d{1,2})\(Self.ordinal)?\(day2)\\s+(?:of\\s+)?(?<mon>\(Self.month))\\b(?:,?\\s+(?<y>20\\d{2}))?"
        let monthDay = "(?:\\bon\\s+)?\\b(?<mon>\(Self.month))\\.?\\s+(?<d>\\d{1,2})(?!\\d|:)\(Self.ordinal)?\(day2)(?:,?\\s+(?<y>20\\d{2}))?(?!\\d)"
        for pattern in [dayMonth, monthDay] {
            while let m = text.take(pattern, where: { namedDate($0) != nil }) {
                let (start, end) = namedDate(m)!
                hits.append(DateHit(range: m.range, date: start, end: end))
            }
        }

        if let m = text.take("\\b(?:tonight|nanti malam|malam ini)\\b") {
            dayPart = .evening
            hits.append(DateHit(range: m.range, date: today))
        }
        for (word, offset) in [("the day after tomorrow|day after tomorrow|lusa", 2), ("tomorrow|tmrw|tmr|besok", 1), ("today|hari ini", 0), ("yesterday|kemarin", -1)] {
            if let m = text.take("\\b(?:\(word))\\b") { hits.append(DateHit(range: m.range, date: add(.day, offset, to: today))) }
        }
        for (unit, component) in [("days?|hari", Calendar.Component.day), ("weeks?|minggu", .weekOfYear), ("months?|bulan", .month)] {
            if let m = text.take("\\b(?:in|dalam)\\s+(?<n>\\d+)\\s+(?:\(unit))\\b") ?? text.take("\\b(?<n>\\d+)\\s+(?:\(unit))\\s+lagi\\b"), let n = Int(m["n"]!) {
                hits.append(DateHit(range: m.range, date: add(component, n, to: today)))
            }
        }
        if let m = text.take("\\bnext week\\b|(?<!hari )\\bminggu depan\\b") { hits.append(DateHit(range: m.range, date: add(.day, 7, to: today))) }
        if let m = text.take("\\bnext month\\b|\\bbulan depan\\b") { hits.append(DateHit(range: m.range, date: add(.month, 1, to: today))) }

        let weekday = "(?:\\b(?:on|hari|pada)\\s+)?(?:\\b(?<mod>next|this)\\s+)?\\b(?<wd>\(Self.weekday))\\b(?:\\s+(?<suffix>depan|ini)\\b)?"
        while let m = text.take(weekday) {
            let modifier = (m["mod"] ?? m["suffix"])?.lowercased()
            let date = weekdayDate(Self.weekdayNumber(m["wd"]!)!, modifier: modifier)
            hits.append(DateHit(range: m.range, date: date, isWeekday: true))
        }
        if let m = text.take("\\b(?:on\\s+the\\s+(?<d>\\d{1,2})\(Self.ordinal)|(?:tanggal|tgl\\.?)\\s+(?<e>\\d{1,2}))(?![\\w:])"),
           let day = Int(m["d"] ?? m["e"]!), let date = nextDay(day) {
            hits.append(DateHit(range: m.range, date: date))
        }
        return hits.sorted { $0.range.location < $1.range.location }
    }

    private func takeTimes(_ text: inout Workspace, dayPart: DayPart?) -> [(hour: Int, minute: Int)] {
        let prefix = "(?:\\b(?<pre>from|dari|at|jam|pukul|pkl\\.?)\\s*(?:jam\\s+|pukul\\s+)?|(?<sign>@)\\s*)?"
        let guardStart = "(?<![\\w:./$-])(?<!rp )"
        let range = "\(prefix)\(guardStart)\(Self.time(1))\\s*\(Self.to)\\s*(?:jam\\s+|pukul\\s+)?\(Self.time(2))"
        if let m = text.take(range, where: { m in
            ["pre", "sign", "m1", "m2", "p1", "p2", "w1", "w2"].contains { m[$0] != nil } && Self.valid(m, 1) && Self.valid(m, 2)
        }) {
            let second = clock(m, 2, dayPart: nil)
            var first = clock(m, 1, dayPart: dayPart)
            if m["p1"] == nil, m["w1"] == nil, m["p2"] != nil, let hour = Int(m["h1"]!), hour <= 12 {
                // "3-5pm" is 15:00 to 17:00, "10-2pm" is 10:00 to 14:00.
                let end = second.hour * 60 + second.minute
                let options = [hour % 12 + 12, hour % 12].map { (hour: $0, minute: first.minute) }
                first = options.first { $0.hour * 60 + $0.minute < end } ?? first
            }
            var last = second
            if m["p2"] == nil, m["w2"] == nil, let hour = Int(m["h2"]!), hour <= 12 {
                let begin = first.hour * 60 + first.minute
                let options = [hour, hour + 12].map { (hour: $0, minute: second.minute) }
                last = options.first { $0.hour * 60 + $0.minute > begin && $0.hour <= 24 } ?? (hour: hour, minute: second.minute)
            }
            return [first, last]
        }

        var found: [(range: NSRange, hour: Int, minute: Int)] = []
        while found.count < 2, let m = text.take("\(prefix)\(guardStart)\(Self.time(1))", where: { m in
            guard Self.valid(m, 1) else { return false }
            if ["m1", "p1", "w1"].contains(where: { m[$0] != nil }) { return true }
            guard m["pre"] != nil || m["sign"] != nil else { return false }
            // "at 10 Downing Street" is an address.
            return m.following.range(of: "^\\s+\\p{Lu}", options: .regularExpression) == nil
        }) {
            let value = clock(m, 1, dayPart: dayPart)
            found.append((m.range, value.hour, value.minute))
        }
        found.sort { $0.range.location < $1.range.location }
        return found.map { ($0.hour, $0.minute) }
    }

    private static func valid(_ m: Workspace.Match, _ n: Int) -> Bool {
        guard let hour = m["h\(n)"].flatMap(Int.init) else { return m["w\(n)"] != nil }
        return hour <= (m["p\(n)"] == nil ? 24 : 12) || (hour <= 23 && !(m["p\(n)"]!.lowercased().hasSuffix("m") && m["p\(n)"]!.count <= 4))
    }

    private func clock(_ m: Workspace.Match, _ n: Int, dayPart: DayPart?) -> (hour: Int, minute: Int) {
        if let word = m["w\(n)"]?.lowercased() {
            return (word == "midnight" || word == "tengah malam" ? 24 : 12, 0)
        }
        let raw = m["h\(n)"]!
        let hour = Int(raw)!
        let minute = m["m\(n)"].flatMap(Int.init) ?? 0
        if let period = m["p\(n)"]?.lowercased().replacingOccurrences(of: ".", with: "") {
            if period == "am" { return (hour == 12 ? 0 : hour, minute) }
            if period == "pm" { return (hour < 12 ? hour + 12 : hour, minute) }
            return (DayPart(period)?.apply(to: hour) ?? hour, minute)
        }
        if raw.hasPrefix("0") || hour > 12 { return (hour, minute) }
        if let dayPart { return (dayPart.apply(to: hour), minute) }
        // Without am or pm, 1 to 6 means the afternoon.
        return ((1...6).contains(hour) ? hour + 12 : hour, minute)
    }

    private func takeLocation(_ text: inout Workspace) -> String? {
        let pattern = "(?<=^|[\\s\\x01])(?:(?:at|di)\\s+|@\\s*)(?<loc>[^\\x01\\s][^\\x01]*?)(?=\\s+(?:with|dengan|bersama|sama|bareng)\\s|\\s*\\x01|\\s*$)"
        guard let match = text.last(pattern), let place = match["loc"]?.trimmingCharacters(in: Workspace.trim), !place.isEmpty else { return nil }
        var copy = text
        copy.consume(match.range)
        guard !copy.remainder().isEmpty, copy.remainder().lowercased() != "look" else { return nil }
        text = copy
        return place
    }

    // MARK: Date arithmetic

    private func add(_ component: Calendar.Component, _ value: Int, to date: Date) -> Date {
        calendar.date(byAdding: component, value: value, to: date)!
    }

    private func at(_ clock: (hour: Int, minute: Int), on day: Date) -> Date {
        let base = clock.hour >= 24 ? add(.day, 1, to: day) : day
        return calendar.date(bySettingHour: clock.hour % 24, minute: clock.minute, second: 0, of: base)!
    }

    private func date(year: Int?, month: Int, day: Int) -> Date? {
        guard (1...12).contains(month), (1...31).contains(day) else { return nil }
        let today = calendar.startOfDay(for: now)
        let firstYear = year ?? calendar.component(.year, from: now)
        // Without a year, use the next time the date occurs. Four years covers 29 February.
        for candidate in firstYear...(year ?? firstYear + 8) {
            let parts = DateComponents(year: candidate, month: month, day: day)
            guard parts.isValidDate(in: calendar), let date = calendar.date(from: parts) else { continue }
            if year != nil || date >= today { return date }
        }
        return nil
    }

    private func numericDate(_ m: Workspace.Match) -> Date? {
        guard let a = Int(m["a"]!), let b = Int(m["b"]!) else { return nil }
        let year = m["y"].flatMap(Int.init).map { $0 < 100 ? $0 + 2000 : $0 }
        let first = dayFirst ? date(year: year, month: b, day: a) : date(year: year, month: a, day: b)
        return first ?? (dayFirst ? date(year: year, month: a, day: b) : date(year: year, month: b, day: a))
    }

    private func namedDate(_ m: Workspace.Match) -> (Date, Date?)? {
        guard let month = Self.monthNumber(m["mon"]!), let day = Int(m["d"]!),
              let start = date(year: m["y"].flatMap(Int.init), month: month, day: day) else { return nil }
        guard let last = m["d2"].flatMap(Int.init) else { return (start, nil) }
        guard last > day, let end = date(year: calendar.component(.year, from: start), month: month, day: last) else { return nil }
        return (start, end)
    }

    private func nextDay(_ day: Int) -> Date? {
        let month = calendar.dateInterval(of: .month, for: now)!.start
        for offset in 0..<12 {
            let base = calendar.dateComponents([.year, .month], from: add(.month, offset, to: month))
            let parts = DateComponents(year: base.year, month: base.month, day: day)
            if parts.isValidDate(in: calendar), let date = calendar.date(from: parts), date >= calendar.startOfDay(for: now) { return date }
        }
        return nil
    }

    /// A bare weekday is the next one after today, "this" may be today, "next" is in the following Monday-to-Sunday week.
    private func weekdayDate(_ weekday: Int, modifier: String?) -> Date {
        let today = calendar.startOfDay(for: now)
        let current = calendar.component(.weekday, from: today)
        if modifier == "next" || modifier == "depan" {
            let monday = add(.day, -((current + 5) % 7), to: today)
            return add(.day, 7 + (weekday + 5) % 7, to: monday)
        }
        let delta = (weekday - current + 7) % 7
        return add(.day, delta == 0 && modifier == nil ? 7 : delta, to: today)
    }
}

/// The input with recognized parts blanked out, so positions still match the original.
private struct Workspace {
    struct Match {
        let range: NSRange
        let text: String
        /// The unconsumed text after the match.
        let following: String
        fileprivate let result: NSTextCheckingResult
        fileprivate let source: NSString

        subscript(_ name: String) -> String? {
            guard result.regularExpression?.pattern.contains("(?<\(name)>") == true else { return nil }
            let range = result.range(withName: name)
            return range.location == NSNotFound ? nil : source.substring(with: range)
        }
    }

    static let trim = CharacterSet.whitespacesAndNewlines.union(CharacterSet(charactersIn: ",;-"))
    private static let blank = "\u{1}"

    private let original: NSString
    private var text: NSString

    init(_ input: String) {
        let clean = input.replacingOccurrences(of: Self.blank, with: " ").replacingOccurrences(of: "\n", with: " ")
        original = clean as NSString
        text = original
    }

    private static func expression(_ pattern: String) -> NSRegularExpression {
        do { return try NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) }
        catch { preconditionFailure("Invalid pattern: \(pattern)") }
    }

    static func all(_ pattern: String, in string: String) -> [String] {
        let source = string as NSString
        return expression(pattern).matches(in: string, range: NSRange(location: 0, length: source.length)).map { source.substring(with: $0.range) }
    }

    private func matches(_ pattern: String) -> [Match] {
        Self.expression(pattern).matches(in: text as String, range: NSRange(location: 0, length: text.length)).map {
            Match(range: $0.range, text: text.substring(with: $0.range), following: text.substring(from: NSMaxRange($0.range)), result: $0, source: text)
        }
    }

    func last(_ pattern: String) -> Match? { matches(pattern).last }

    mutating func take(_ pattern: String, where accept: (Match) -> Bool = { _ in true }) -> Match? {
        guard let match = matches(pattern).first(where: accept) else { return nil }
        consume(match.range)
        return match
    }

    /// Consumes `pattern` when it sits directly before `range`.
    mutating func takeBefore(_ range: NSRange, _ pattern: String) -> Bool {
        guard let match = matches("\\b\(pattern)\\s+(?=\\x01)").first(where: { NSMaxRange($0.range) == range.location }) else { return false }
        consume(match.range)
        return true
    }

    /// True when `range` holds only `pattern`, ignoring parts already recognized.
    func joins(_ range: NSRange, with pattern: String) -> Bool {
        let gap = text.substring(with: range).replacingOccurrences(of: Self.blank, with: "").trimmingCharacters(in: .whitespaces)
        return gap.range(of: "^\(pattern)$", options: [.regularExpression, .caseInsensitive]) != nil
    }

    mutating func consume(_ range: NSRange) {
        text = text.replacingCharacters(in: range, with: String(repeating: Self.blank, count: range.length)) as NSString
    }

    mutating func restore(_ range: NSRange) {
        text = text.replacingCharacters(in: range, with: original.substring(with: range)) as NSString
    }

    func remainder() -> String {
        var result = (text as String).replacingOccurrences(of: Self.blank, with: " ")
        result = result.replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression).trimmingCharacters(in: Self.trim)
        result = result.replacingOccurrences(of: "\\s+(?:on|at|from|pada|di|dari|jam|@)$", with: "", options: [.regularExpression, .caseInsensitive])
        return result.replacingOccurrences(of: "\\s+,", with: ",", options: .regularExpression).trimmingCharacters(in: Self.trim)
    }
}
