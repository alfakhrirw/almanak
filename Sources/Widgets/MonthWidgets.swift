import AlmanakCore
import SwiftUI
import WidgetKit

// MARK: Month

struct MonthView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall: month
            case .systemMedium: HStack(alignment: .top, spacing: 16) { month.frame(maxWidth: .infinity); EventList(entry: entry, limit: 5, isNarrow: true) }
            default:
                VStack(alignment: .leading, spacing: 10) {
                    month.frame(height: 214)
                    Divider()
                    EventList(entry: entry, limit: 6)
                }
            }
        }
        .widgetURL(AlmanakLink.day(entry.date))
    }

    private var month: some View {
        let isLarge = family == .systemLarge
        return VStack(alignment: .leading, spacing: isLarge ? 8 : 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(entry.date.formatted(.dateTime.month(entry.weather == nil || isLarge ? .wide : .abbreviated))).font(isLarge ? .title3.weight(.semibold) : .subheadline.weight(.semibold)).foregroundStyle(palette.accent).lineLimit(1)
                Spacer(minLength: 2)
                WeatherBadge(weather: entry.weather?[entry.today])
            }
            MonthGrid(entry: entry, headerSize: isLarge ? 11 : 9) { cell($0, isLarge: isLarge) }
        }
    }

    private func cell(_ day: Date, isLarge: Bool) -> some View {
        let isToday = day == entry.today, events = entry.events(on: day)
        // One dot per calendar with something that day.
        let sources = events.map(\.sourceID).reduce(into: [String]()) { if !$0.contains($1) { $0.append($1) } }.prefix(3)
        return VStack(spacing: isLarge ? 3 : 1) {
            Text(day.formatted(.dateTime.day())).font(.system(size: isLarge ? 14 : 10.5, weight: isToday ? .bold : .regular)).monospacedDigit()
                .foregroundStyle(isToday ? palette.onFill : .primary)
                .frame(width: isLarge ? 24 : 15, height: isLarge ? 24 : 15)
                .background { if isToday { Circle().fill(palette.fill) } }
            HStack(spacing: isLarge ? 3 : 1.5) { ForEach(Array(sources), id: \.self) { Circle().fill(palette.style == .color ? .white : entry.color($0)).frame(width: isLarge ? 5 : 3, height: isLarge ? 5 : 3) } }
                .frame(height: isLarge ? 5 : 3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (events.isEmpty ? "" : ", \(events.count) \(events.count == 1 ? "event" : "events")"))
    }
}

// MARK: Busy Days

struct BusyView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        Group {
            switch family {
            case .systemSmall:
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.date.formatted(.dateTime.month(entry.weather == nil ? .wide : .abbreviated))).font(.subheadline.weight(.semibold)).foregroundStyle(palette.accent)
                        Spacer(minLength: 2)
                        WeatherBadge(weather: entry.weather?[entry.today])
                    }
                    grid(spacing: 2, radius: 4, size: 10)
                }
            case .systemMedium:
                HStack(spacing: 18) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(entry.date.formatted(.dateTime.month(.wide))).font(.subheadline).foregroundStyle(.quiet)
                        Text(entry.date.formatted(.dateTime.weekday(.wide))).font(.headline).foregroundStyle(palette.accent).lineLimit(1).minimumScaleFactor(0.8)
                        Spacer(minLength: 0)
                        Numeral(day: entry.date, size: 68).padding(.vertical, -10).padding(.leading, -2)
                        Spacer(minLength: 0)
                        WeatherBadge(weather: entry.weather?[entry.today])
                    }
                    .frame(width: 104, alignment: .leading)
                    grid(spacing: 3, radius: 5, size: 11)
                }
            default:
                VStack(alignment: .leading, spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(entry.date.formatted(.dateTime.month(.wide))).font(.title3.weight(.semibold)).foregroundStyle(palette.accent)
                        Spacer()
                        legend
                    }
                    grid(spacing: 4, radius: 7, size: 14).frame(height: 208)
                    EventList(entry: entry, limit: 5)
                }
            }
        }
        .widgetURL(AlmanakLink.day(entry.date))
    }

    private var legend: some View {
        HStack(spacing: 3) {
            Text("Free").padding(.trailing, 2)
            ForEach(0..<5, id: \.self) { RoundedRectangle(cornerRadius: 3).fill(palette.heat($0).background).frame(width: 12, height: 12) }
            Text("Full").padding(.leading, 2)
        }
        .font(.caption2).foregroundStyle(.quiet)
        .accessibilityHidden(true)
    }

    private func grid(spacing: CGFloat, radius: CGFloat, size: CGFloat) -> some View {
        MonthGrid(entry: entry, spacing: spacing, headerSize: size - 1.5) { day in
            let minutes = entry.busyMinutes(on: day), shade = palette.heat(DayLoad.level(minutes: minutes)), isToday = day == entry.today
            RoundedRectangle(cornerRadius: radius).fill(shade.background)
                .overlay { Text(day.formatted(.dateTime.day())).font(.system(size: size, weight: isToday ? .bold : .medium)).monospacedDigit().foregroundStyle(shade.text) }
                // Today keeps its shade and gets a ring.
                .overlay { if isToday { RoundedRectangle(cornerRadius: radius + 1).strokeBorder(.primary, lineWidth: 2).padding(-1.5) } }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(day.formatted(.dateTime.weekday(.wide).day().month(.wide)) + (minutes == 0 ? ", free" : ", \(hoursText(minutes)) planned"))
        }
    }
}

// MARK: Week Ahead

struct WeekView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        Group {
            if family == .systemLarge {
                ViewThatFits(in: .vertical) { ForEach((3...7).reversed(), id: \.self) { rows($0) } }
            } else {
                HStack(alignment: .bottom, spacing: family == .systemSmall ? 3 : 6) { ForEach(0..<7, id: \.self) { building(entry.day($0)) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(AlmanakLink.day(entry.date))
    }

    /// One day of the skyline: each event is a floor, as tall as it is long.
    private func building(_ day: Date) -> some View {
        let isSmall = family == .systemSmall, isToday = day == entry.today, events = entry.events(on: day)
        let timed = events.filter { !$0.spansDays }, allDay = events.filter(\.spansDays)
        return Link(destination: AlmanakLink.day(day)) {
            VStack(spacing: 4) {
                GeometryReader { proxy in
                    let total = timed.reduce(0) { $0 + hours($1, on: day) }
                    // Five hours fill the height. A fuller day is scaled down to fit.
                    let gaps = CGFloat(max(0, timed.count + allDay.prefix(2).count - 1)) * 2
                    let scale = max(0, proxy.size.height - gaps - CGFloat(allDay.prefix(2).count) * 4) / max(5, total)
                    VStack(spacing: 2) {
                        Spacer(minLength: 0)
                        ForEach(allDay.prefix(2)) { floor($0, height: 4) }
                        ForEach(timed.reversed()) { floor($0, height: max(3, hours($0, on: day) * scale)) }
                        if events.isEmpty { Capsule().fill(.primary.opacity(0.15)).frame(height: 3) }
                    }
                }
                if !isSmall, let weather = entry.weather?[day] { WeatherSymbol(weather: weather).font(.caption).frame(height: 14) }
                Text(isSmall ? day.formatted(.dateTime.weekday(.narrow)) : day.formatted(.dateTime.weekday(.abbreviated))).font(.system(size: isSmall ? 10 : 11, weight: .medium)).foregroundStyle(isToday ? palette.accent : .quiet)
                Text(day.formatted(.dateTime.day())).font(.system(size: isSmall ? 12 : 19, weight: isToday ? .semibold : isSmall ? .regular : .light)).monospacedDigit().lineLimit(1).fixedSize().foregroundStyle(isToday ? palette.accent : .primary)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(dayName(day, from: entry.today)), \(events.count) \(events.count == 1 ? "event" : "events")")
    }

    /// An event that runs past midnight counts on each day only for its part of it.
    private func hours(_ event: CalendarEvent, on day: Date) -> Double {
        max(0, min(event.end, entry.calendar.date(byAdding: .day, value: 1, to: day)!).timeIntervalSince(max(event.start, day))) / 3600
    }

    private func floor(_ event: CalendarEvent, height: CGFloat) -> some View {
        RoundedRectangle(cornerRadius: min(3, height / 2)).fill(entry.color(event.sourceID))
            .overlay { if palette.style == .color { RoundedRectangle(cornerRadius: min(3, height / 2)).strokeBorder(.white, lineWidth: 1) } }
            .frame(height: height)
    }

    private func rows(_ count: Int) -> some View {
        VStack(spacing: 5) {
            ForEach(0..<count, id: \.self) { offset in
                let day = entry.day(offset), events = entry.events(on: day), isToday = offset == 0
                Link(destination: AlmanakLink.day(day)) {
                    HStack(spacing: 10) {
                        Numeral(day: day, size: 28).frame(width: 36, alignment: .trailing)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.subheadline.weight(.semibold)).foregroundStyle(isToday ? palette.accent : .primary)
                            if let weather = entry.weather?[day] {
                                HStack(spacing: 3) { WeatherSymbol(weather: weather).font(.caption2); Text(weather.highText).font(.caption2).monospacedDigit().foregroundStyle(.quiet) }
                            }
                        }
                        .frame(width: 52, alignment: .leading)
                        VStack(alignment: .leading, spacing: 2) {
                            if events.isEmpty { Text(entry.eventAccess == .allowed ? "Free" : offset == 0 ? entry.emptyText : "").font(.caption).foregroundStyle(.quiet) }
                            ForEach(events.prefix(2)) { event in
                                HStack(spacing: 5) {
                                    Dot(color: entry.color(event.sourceID), size: 7)
                                    Text(event.title).font(.caption).lineLimit(1)
                                    Spacer(minLength: 4)
                                    // A third event and later ones are counted on the second line.
                                    Text(event == events.prefix(2).last && events.count > 2 ? "+\(events.count - 2) more" : event.spansDays ? "All day" : event.start < day ? "Until \(event.end.timeText)" : event.start.timeText).font(.caption2).monospacedDigit().foregroundStyle(.quiet).fixedSize()
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(height: 37)
                }
                if offset < count - 1 { Divider() }
            }
        }
    }
}
