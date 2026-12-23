import AlmanakCore
import SwiftUI
import WidgetKit

/// The day's name when it is close, its date otherwise.
func dayName(_ day: Date, from today: Date) -> String {
    switch Calendar.current.dateComponents([.day], from: today, to: day).day {
    case 0: return "Today"
    case 1: return "Tomorrow"
    default: return day.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated))
    }
}

func hoursText(_ minutes: Int) -> String {
    let hours = minutes / 60, rest = minutes % 60
    return hours == 0 ? "\(rest) min" : rest == 0 ? "\(hours) h" : "\(hours) h \(rest) min"
}

/// The date numeral, Almanak's own mark: the largest and lightest figure on each widget.
struct Numeral: View {
    let day: Date
    var size: CGFloat = 40
    var body: some View {
        Text(day.formatted(.dateTime.day())).font(.system(size: size, weight: .light)).monospacedDigit().tracking(-size / 30).lineLimit(1).minimumScaleFactor(0.7)
    }
}

struct WeatherSymbol: View {
    @Environment(\.palette) private var palette
    let weather: DayWeather

    var body: some View {
        Group {
            if !palette.isFullColor || palette.style == .color {
                Image(systemName: weather.symbol).symbolRenderingMode(.hierarchical)
            } else {
                // The symbol's parts in order. Clouds are gray so they show on white.
                let cloud = Color.gray, sun = Color.orange, water = Color.blue
                switch weather.code {
                case 0: Image(systemName: weather.symbol).foregroundStyle(sun)
                case 1, 2: Image(systemName: weather.symbol).symbolRenderingMode(.palette).foregroundStyle(cloud, sun)
                case 95...99: Image(systemName: weather.symbol).symbolRenderingMode(.palette).foregroundStyle(cloud, sun, water)
                default: Image(systemName: weather.symbol).symbolRenderingMode(.palette).foregroundStyle(cloud, water)
                }
            }
        }
        .accessibilityLabel(weather.name)
    }
}

/// The day's symbol with its highest and lowest temperature.
struct WeatherBadge: View {
    let weather: DayWeather?
    var body: some View {
        if let weather {
            HStack(spacing: 5) {
                WeatherSymbol(weather: weather).font(.subheadline)
                Text("\(weather.highText) \(Text(weather.lowText).foregroundStyle(.quiet))").font(.caption.weight(.medium)).monospacedDigit().lineLimit(1).fixedSize()
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(weather.name), high \(weather.highText), low \(weather.lowText)")
        }
    }
}

/// A calendar's color. On a colored background it gets a white edge, so it never blends in.
struct Dot: View {
    @Environment(\.palette) private var palette
    let color: Color
    var size: CGFloat = 8
    var body: some View {
        Circle().fill(color).frame(width: size, height: size)
            .overlay { if palette.style == .color { Circle().strokeBorder(.white, lineWidth: 1) } }
            .accessibilityHidden(true)
    }
}

/// One bead for each of the day's events, in its calendar's color.
struct Beads: View {
    let entry: AlmanakEntry
    let day: Date
    var limit = 6
    var body: some View {
        let events = entry.events(on: day)
        HStack(spacing: 4) {
            ForEach(events.prefix(limit)) { Dot(color: entry.color($0.sourceID)) }
            if events.count > limit { Text("+\(events.count - limit)").font(.caption2.weight(.medium)).monospacedDigit() }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(events.isEmpty ? "No events" : events.count == 1 ? "1 event" : "\(events.count) events")
    }
}

struct JoinButton: View {
    @Environment(\.palette) private var palette
    let link: MeetingLink
    var body: some View {
        Link(destination: AlmanakLink.join(link)) {
            Text("Join").font(.caption.weight(.semibold)).foregroundStyle(palette.onFill)
                .padding(.horizontal, 12).padding(.vertical, 5)
                .background(palette.fill, in: Capsule())
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Join \(link.service) call")
    }
}

/// An all-day event as a bar in its calendar's color.
struct AllDayBar: View {
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry
    let event: CalendarEvent
    var body: some View {
        let color = entry.color(event.sourceID)
        HStack(spacing: 5) {
            // The bar itself is not in the calendar's color on a colored background.
            if palette.style == .color { Dot(color: color, size: 7) }
            Text(event.title).font(.caption.weight(.medium)).lineLimit(1)
        }
            .padding(.horizontal, 7).padding(.vertical, 3)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(palette.style == .color || !palette.isFullColor ? AnyShapeStyle(.primary.opacity(0.18)) : AnyShapeStyle(color.opacity(palette.isDark ? 0.4 : 0.28)), in: RoundedRectangle(cornerRadius: 5))
    }
}

/// As many events of one day as fit, then how many are left.
struct DayEvents: View {
    let entry: AlmanakEntry
    let day: Date
    /// Leaves out what is already over today.
    var hidesPast = true

    private var events: [CalendarEvent] { entry.events(on: day).filter { !hidesPast || $0.spansDays || $0.end > entry.date } }

    var body: some View {
        let events = events
        if events.isEmpty {
            Text(entry.eventAccess != .allowed ? entry.emptyText : entry.events(on: day).isEmpty ? "Nothing planned" : "Done for today").font(.subheadline).foregroundStyle(.quiet)
        } else {
            ViewThatFits(in: .vertical) { ForEach((1...min(events.count, 9)).reversed(), id: \.self) { list(Array(events.prefix($0)), left: events.count - $0) } }
        }
    }

    private func list(_ shown: [CalendarEvent], left: Int) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            ForEach(shown) { event in
                if event.spansDays {
                    AllDayBar(entry: entry, event: event)
                } else {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Dot(color: entry.color(event.sourceID))
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.title).font(.caption.weight(.semibold)).lineLimit(1)
                            Text(event.start < day ? "Until \(event.end.timeText)" : "\(event.start.timeText) to \(event.end.timeText)").font(.caption2).monospacedDigit().foregroundStyle(.quiet).lineLimit(1)
                        }
                    }
                }
            }
            if left > 0 { Text("\(left) more").font(.caption2.weight(.medium)).foregroundStyle(.quiet) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// As many upcoming events as fit. How many depends on the phone and on how many days need a heading.
struct EventList: View {
    let entry: AlmanakEntry
    let limit: Int
    /// Puts the time under the title, for a list too narrow to hold both.
    var isNarrow = false
    /// For a widget that already shows the first event.
    var skipsNext = false

    var body: some View {
        ViewThatFits(in: .vertical) { ForEach((1...limit).reversed(), id: \.self) { list($0) } }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func list(_ count: Int) -> some View {
        let days = entry.days(limit: count, without: skipsNext ? entry.nextEvent : nil)
        return VStack(alignment: .leading, spacing: 5) {
            if days.isEmpty { Text(entry.eventAccess == .allowed ? "Nothing else in the next 14 days" : entry.emptyText).font(.subheadline).foregroundStyle(.quiet) }
            ForEach(days, id: \.day) { day, events in
                // The numeral already says which day today is.
                if day != entry.today { Text(dayName(day, from: entry.today)).font(.caption.weight(.semibold)).foregroundStyle(.quiet).padding(.top, day == days.first?.day ? 0 : 3) }
                ForEach(events) { event in row(event, day: day) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    private func row(_ event: CalendarEvent, day: Date) -> some View {
        let time = Text(event.spansDays ? "All day" : event.start < day ? "Now" : event.start.timeText).font(.caption).monospacedDigit().foregroundStyle(.quiet)
        let call = event == entry.nextCall ? event.link : nil
        return HStack(spacing: 6) {
            Link(destination: AlmanakLink.day(day)) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Dot(color: entry.color(event.sourceID))
                    if isNarrow {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(event.title).font(.subheadline).lineLimit(1)
                            // An all-day event is already under its day's name.
                            if !event.spansDays || day == entry.today { time }
                        }
                    } else {
                        Text(event.title).font(.subheadline).lineLimit(1)
                        Spacer(minLength: 4)
                        time.layoutPriority(1)
                    }
                }
            }
            if let call {
                if isNarrow { Spacer(minLength: 0) }
                JoinButton(link: call)
            }
        }
    }
}

/// The weeks of a month, each day drawn by the widget.
struct MonthGrid<Cell: View>: View {
    let entry: AlmanakEntry
    var spacing: CGFloat = 0
    var headerSize: CGFloat = 9
    @ViewBuilder let cell: (Date) -> Cell

    private var weeks: [[Date?]] {
        let calendar = entry.calendar
        let month = calendar.dateInterval(of: .month, for: entry.date)!
        let count = calendar.range(of: .day, in: .month, for: entry.date)!.count
        let lead = (calendar.component(.weekday, from: month.start) - calendar.firstWeekday + 7) % 7
        var days: [Date?] = Array(repeating: nil, count: lead) + (0..<count).map { calendar.date(byAdding: .day, value: $0, to: month.start) }
        while days.count % 7 != 0 { days.append(nil) }
        return stride(from: 0, to: days.count, by: 7).map { Array(days[$0..<$0 + 7]) }
    }

    var body: some View {
        let calendar = entry.calendar, symbols = calendar.veryShortStandaloneWeekdaySymbols
        VStack(spacing: spacing) {
            HStack(spacing: spacing) {
                ForEach(0..<7, id: \.self) { Text(symbols[($0 + calendar.firstWeekday - 1) % 7]).font(.system(size: headerSize, weight: .medium)).foregroundStyle(.quiet).frame(maxWidth: .infinity) }
            }
            .accessibilityHidden(true)
            ForEach(Array(weeks.enumerated()), id: \.offset) { _, week in
                HStack(spacing: spacing) {
                    ForEach(0..<7, id: \.self) { index in
                        if let day = week[index] { cell(day).frame(maxWidth: .infinity, maxHeight: .infinity) } else { Color.clear }
                    }
                }
            }
        }
    }
}
