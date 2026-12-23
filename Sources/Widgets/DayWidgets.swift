import AlmanakCore
import SwiftUI
import WidgetKit

// MARK: Today

struct TodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AlmanakEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: card(size: 84)
            case .systemMedium:
                HStack(alignment: .top, spacing: 18) {
                    card(size: 84, showsWeather: false).frame(width: 118)
                    VStack(alignment: .leading, spacing: 8) {
                        WeatherBadge(weather: entry.weather?[entry.today])
                        DayEvents(entry: entry, day: entry.today)
                        Spacer(minLength: 0)
                    }
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            default:
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .top, spacing: 18) {
                        Numeral(day: entry.date, size: 132).padding(.vertical, -22)
                        VStack(alignment: .leading, spacing: 4) {
                            weekday(.title2.weight(.semibold), wide: true)
                            Text(entry.date.formatted(.dateTime.month(.wide).year())).font(.subheadline).foregroundStyle(.quiet)
                            Text(load).font(.subheadline).foregroundStyle(.quiet).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    if entry.weather != nil { WeatherStrip(entry: entry) }
                    Divider()
                    HStack(alignment: .top, spacing: 16) { plan(0); plan(1) }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(AlmanakLink.day(entry.date))
    }

    private func card(size: CGFloat, showsWeather: Bool = true) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                weekday(.headline, wide: !showsWeather)
                Spacer(minLength: 2)
                if showsWeather { WeatherBadge(weather: entry.weather?[entry.today]) }
            }
            Spacer(minLength: 0)
            Numeral(day: entry.date, size: size).padding(.vertical, -12).padding(.leading, -3)
            Spacer(minLength: 0)
            HStack {
                Text(entry.date.formatted(.dateTime.month(.abbreviated))).font(.subheadline).foregroundStyle(.quiet)
                Spacer(minLength: 4)
                Beads(entry: entry, day: entry.today, limit: 5)
            }
        }
    }

    private func plan(_ offset: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(offset == 0 ? "Today" : "Tomorrow").font(.caption.weight(.semibold)).foregroundStyle(.quiet)
            DayEvents(entry: entry, day: entry.day(offset))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private func weekday(_ font: Font, wide: Bool) -> some View { Weekday(day: entry.date, font: font, wide: wide) }

    private var load: String {
        guard entry.eventAccess == .allowed else { return entry.emptyText }
        let count = entry.events(on: entry.today).count, minutes = entry.busyMinutes(on: entry.today)
        if count == 0 { return "Nothing planned" }
        return (count == 1 ? "1 event" : "\(count) events") + (minutes > 0 ? ", \(hoursText(minutes)) in all" : "")
    }
}

private struct Weekday: View {
    @Environment(\.palette) private var palette
    let day: Date
    let font: Font
    let wide: Bool
    var body: some View {
        Text(day.formatted(.dateTime.weekday(wide ? .wide : .abbreviated))).font(font).foregroundStyle(palette.accent).lineLimit(1).minimumScaleFactor(0.8)
    }
}

/// The next six days of weather side by side.
private struct WeatherStrip: View {
    let entry: AlmanakEntry
    var body: some View {
        HStack(spacing: 0) {
            ForEach(0..<6, id: \.self) { offset in
                let day = entry.day(offset)
                if let weather = entry.weather?[day] {
                    VStack(spacing: 3) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.caption2).foregroundStyle(.quiet)
                        WeatherSymbol(weather: weather).font(.body).frame(height: 20)
                        Text(weather.highText).font(.caption.weight(.medium)).monospacedDigit()
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}

// MARK: Day Card

struct DayCardView: View {
    @Environment(\.widgetFamily) private var family
    let entry: AlmanakEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: card(0)
            case .systemMedium: HStack(alignment: .top, spacing: 16) { card(0); card(1) }
            default:
                VStack(spacing: 14) {
                    HStack(alignment: .top, spacing: 16) { card(0); card(1) }
                    Divider()
                    HStack(alignment: .top, spacing: 16) { card(2); card(3) }
                }
            }
        }
        .widgetURL(AlmanakLink.day(entry.date))
    }

    private func card(_ offset: Int) -> some View {
        let day = entry.day(offset)
        return Link(destination: AlmanakLink.day(day)) {
            VStack(alignment: .leading, spacing: 7) {
                HStack(alignment: .firstTextBaseline, spacing: 5) {
                    Numeral(day: day, size: 28)
                    Weekday(day: day, font: .subheadline.weight(.semibold), wide: false)
                    Spacer(minLength: 0)
                    if let weather = entry.weather?[day] {
                        WeatherSymbol(weather: weather).font(.caption)
                        Text(weather.highText).font(.caption.weight(.medium)).monospacedDigit()
                    }
                }
                .padding(.vertical, -4)
                DayEvents(entry: entry, day: day)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

// MARK: Day Line

/// The day from morning to night as one line, with each event where it falls.
struct DayLineView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        Group {
            switch family {
            #if os(iOS)
            case .accessoryRectangular:
                VStack(alignment: .leading, spacing: 4) {
                    headline(.headline).widgetAccentable()
                    line.frame(height: 18)
                    ticks
                }
            #endif
            case .systemSmall:
                VStack(alignment: .leading, spacing: 0) {
                    headline(.title3.weight(.semibold), lines: 3)
                    Spacer(minLength: 6)
                    line.frame(height: 44)
                    ticks.padding(.top, 5)
                }
            case .systemMedium:
                VStack(alignment: .leading, spacing: 0) {
                    HStack(alignment: .firstTextBaseline) {
                        headline(.title3.weight(.semibold))
                        Spacer(minLength: 8)
                        WeatherBadge(weather: entry.weather?[entry.today])
                    }
                    Spacer(minLength: 6)
                    line.frame(height: 40)
                    ticks.padding(.top, 5)
                    Spacer(minLength: 6)
                    next
                }
            default:
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        headline(.title2.weight(.semibold))
                        Spacer(minLength: 8)
                        WeatherBadge(weather: entry.weather?[entry.today])
                    }
                    DayColumn(entry: entry, hours: hours)
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(AlmanakLink.day(entry.date))
    }

    private var timed: [CalendarEvent] { entry.events(on: entry.today).filter { !$0.spansDays } }

    /// From 7 to 21, or wider when something is planned earlier or later, or it is already past that.
    private var hours: ClosedRange<Double> {
        let now = hour(entry.date), starts = timed.map { max(0, hour($0.start)) }, ends = timed.map { min(24, hour($0.end)) }
        return floor(min(7, now, starts.min() ?? 7))...ceil(max(21, now, ends.max() ?? 21))
    }

    private func hour(_ date: Date) -> Double { date.timeIntervalSince(entry.today) / 3600 }

    private func headline(_ font: Font, lines: Int = 1) -> some View {
        let text: String
        if entry.eventAccess != .allowed {
            text = entry.emptyText
        } else {
            switch DayLoad.state(at: entry.date, entry.timedIntervals(on: entry.today), before: entry.tomorrow) {
            case .busy(let until): text = "Busy until \(until.timeText)"
            case .free(.some(let until)): text = "Free until \(until.timeText)"
            case .free(nil): text = timed.isEmpty ? "Free all day" : "Free for the rest of today"
            }
        }
        return Text(text).font(font).lineLimit(lines).minimumScaleFactor(0.75)
    }

    private var line: some View {
        GeometryReader { proxy in
            let hours = hours, width = proxy.size.width, length = hours.upperBound - hours.lowerBound
            let slots = DayLayout.arrange(timed.map { DateInterval(start: $0.start, end: max($0.start, $0.end)) })
            let x = { (value: Double) in CGFloat((min(max(value, hours.lowerBound), hours.upperBound) - hours.lowerBound) / length) * width }
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: 6).fill(.primary.opacity(0.08)).frame(width: width, height: proxy.size.height)
                ForEach(slots, id: \.index) { slot in
                    let event = timed[slot.index], left = x(hour(event.start)), height = proxy.size.height / CGFloat(slot.columns)
                    RoundedRectangle(cornerRadius: 4).fill(entry.color(event.sourceID))
                        .overlay { if palette.style == .color { RoundedRectangle(cornerRadius: 4).strokeBorder(.white, lineWidth: 1) } }
                        .opacity(event.end <= entry.date ? 0.45 : 1)
                        .frame(width: max(4, x(hour(event.end)) - left - 1), height: max(3, height - (slot.columns > 1 ? 1 : 0)))
                        .offset(x: left, y: height * CGFloat(slot.column))
                }
                // Now.
                Capsule().fill(palette.accent).frame(width: 3, height: proxy.size.height + 8)
                    .background { Capsule().fill(palette.background).padding(-1.5) }
                    .offset(x: min(max(0, x(hour(entry.date)) - 1.5), width - 3), y: -4)
            }
        }
        .accessibilityHidden(true)
    }

    private var ticks: some View {
        let hours = hours, step = (hours.upperBound - hours.lowerBound) / 2
        return HStack {
            ForEach(0..<3, id: \.self) { index in
                Text(entry.today.addingTimeInterval((hours.lowerBound + step * Double(index)) * 3600).timeText)
                if index < 2 { Spacer(minLength: 0) }
            }
        }
        .font(.caption2).monospacedDigit().foregroundStyle(.quiet).lineLimit(1)
        .accessibilityHidden(true)
    }

    @ViewBuilder private var next: some View {
        if let event = entry.nextEvent {
            HStack(spacing: 6) {
                Dot(color: entry.color(event.sourceID))
                Text(event.title).font(.subheadline).lineLimit(1)
                Spacer(minLength: 4)
                Text(event.start <= entry.date ? "Now" : (event.start < entry.tomorrow ? "" : dayName(entry.calendar.startOfDay(for: event.start), from: entry.today) + ", ") + event.start.timeText).font(.caption).monospacedDigit().foregroundStyle(.quiet)
                if event == entry.nextCall, let link = event.link { JoinButton(link: link) }
            }
        }
    }
}

/// The large size: the same day top to bottom, with room for names.
private struct DayColumn: View {
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry
    let hours: ClosedRange<Double>

    var body: some View {
        let day = entry.today, all = entry.events(on: day), timed = all.filter { !$0.spansDays }
        VStack(alignment: .leading, spacing: 6) {
            ForEach(all.filter(\.spansDays).prefix(2)) { AllDayBar(entry: entry, event: $0) }
            GeometryReader { proxy in
                let scale = proxy.size.height / (hours.upperBound - hours.lowerBound), gutter: CGFloat = 40, width = proxy.size.width - gutter
                let y = { (date: Date) in CGFloat(min(max(date.timeIntervalSince(day) / 3600, hours.lowerBound), hours.upperBound) - hours.lowerBound) * scale }
                // An event needs 18 points to hold its name, so shorter ones are laid out as if they were that long.
                let slots = DayLayout.arrange(timed.map { DateInterval(start: $0.start, end: max($0.start, $0.end)) }, minimum: 18 / scale * 3600)
                ZStack(alignment: .topLeading) {
                    ForEach(Array(stride(from: hours.lowerBound, through: hours.upperBound, by: 2)), id: \.self) { hour in
                        HStack(spacing: 6) {
                            Text(day.addingTimeInterval(hour * 3600).timeText).font(.caption2).monospacedDigit().foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.7).frame(width: gutter - 6, alignment: .leading)
                            Rectangle().fill(.primary.opacity(0.1)).frame(height: 1)
                        }
                        .frame(height: 12).offset(y: CGFloat(hour - hours.lowerBound) * scale - 6)
                    }
                    ForEach(slots, id: \.index) { slot in
                        let event = timed[slot.index], top = min(y(event.start), proxy.size.height - 18), column = width / CGFloat(slot.columns)
                        let color = entry.color(event.sourceID), isPlain = palette.style == .color || !palette.isFullColor
                        HStack(spacing: 5) {
                            if palette.style == .color { Dot(color: color, size: 7) }
                            Text(event.title).font(.caption.weight(.medium)).lineLimit(1)
                        }
                            .padding(.horizontal, 6)
                            .frame(width: column - 2, height: max(18, y(event.end) - y(event.start) - 1), alignment: .leading)
                            .background(isPlain ? AnyShapeStyle(.primary.opacity(0.2)) : AnyShapeStyle(color.opacity(palette.isDark ? 0.45 : 0.3)), in: RoundedRectangle(cornerRadius: 5))
                            .background(palette.background, in: RoundedRectangle(cornerRadius: 5))
                            .offset(x: gutter + column * CGFloat(slot.column), y: top)
                    }
                    Capsule().fill(palette.accent).frame(width: width + 4, height: 2).offset(x: gutter - 4, y: y(entry.date) - 1).accessibilityHidden(true)
                }
            }
        }
    }
}

// MARK: Countdown

struct CountdownView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: main(size: 40)
            case .systemMedium:
                HStack(alignment: .top, spacing: 16) {
                    main(size: 40).frame(maxWidth: .infinity)
                    after.frame(maxWidth: .infinity)
                }
            default:
                VStack(alignment: .leading, spacing: 14) {
                    main(size: 76, isLarge: true).frame(height: 176)
                    Divider()
                    after
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(link)
    }

    private var after: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("After that").font(.caption.weight(.semibold)).foregroundStyle(palette.accent)
            EventList(entry: entry, limit: 6, isNarrow: family == .systemMedium, skipsNext: true)
        }
    }

    /// A tap joins the call once it is close, and opens the day before that.
    private var link: URL {
        guard let event = entry.nextEvent else { return AlmanakLink.day(entry.date) }
        if canJoin(event), let link = event.link { return AlmanakLink.join(link) }
        return AlmanakLink.day(max(event.start, entry.today))
    }

    private func canJoin(_ event: CalendarEvent) -> Bool { event.link != nil && event.start.addingTimeInterval(-AlmanakLink.joinWindow) <= entry.date }

    @ViewBuilder private func main(size: CGFloat, isLarge: Bool = false) -> some View {
        if let event = entry.nextEvent {
            let isRunning = event.start <= entry.date, target = isRunning ? event.end : event.start
            VStack(alignment: .leading, spacing: 2) {
                Text(isRunning ? "Ends in" : "Starts in").font(isLarge ? .headline : .subheadline.weight(.semibold)).foregroundStyle(palette.accent)
                Group {
                    if target.timeIntervalSince(entry.date) < 86400 {
                        // Counts down by itself, without waiting for the widget to refresh.
                        Text(timerInterval: entry.date...max(target, entry.date), countsDown: true)
                    } else {
                        let days = entry.calendar.dateComponents([.day], from: entry.today, to: entry.calendar.startOfDay(for: target)).day ?? 0
                        Text(days == 1 ? "1 day" : "\(days) days")
                    }
                }
                .font(.system(size: size, weight: .light)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.5)
                Spacer(minLength: 2)
                HStack(alignment: .bottom, spacing: 8) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(event.title).font(isLarge ? .title3.weight(.semibold) : .subheadline.weight(.semibold)).lineLimit(2)
                        HStack(spacing: 5) {
                            Dot(color: entry.color(event.sourceID))
                            Text(detail(event)).font(isLarge ? .subheadline : .caption).monospacedDigit().foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.8)
                        }
                    }
                    if family != .systemSmall, event == entry.nextCall, let link = event.link {
                        Spacer(minLength: 0)
                        JoinButton(link: link)
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        } else {
            VStack(alignment: .leading) {
                Numeral(day: entry.date, size: size)
                Spacer(minLength: 0)
                Text(entry.eventAccess == .allowed ? "Nothing in the next 14 days" : entry.emptyText).font(.subheadline).foregroundStyle(.quiet)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }

    private func detail(_ event: CalendarEvent) -> String {
        if family == .systemSmall, canJoin(event) { return "Tap to join" }
        let day = entry.calendar.startOfDay(for: event.start)
        let time = day <= entry.today ? "\(event.start.timeText) to \(event.end.timeText)" : "\(dayName(day, from: entry.today)), \(event.start.timeText)"
        return family == .systemLarge ? [time, event.location].compactMap(\.self).joined(separator: ", ") : time
    }
}
