import AlmanakCore
import SwiftUI

/// The day and week views.
struct TimeGridView: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Keys.secondZone, store: AppModel.shared.defaults) private var secondZoneID = ""
    let days: [Date]

    private let hourHeight: CGFloat = 52
    private let laneHeight: CGFloat = 22
    /// How close to the bottom of an event a drag resizes it.
    private let edge: CGFloat = 7

    private struct Segment: Identifiable {
        let event: CalendarEvent
        let day: Int
        let start: Double
        let end: Double
        let column: Int
        let columns: Int
        var id: String { "\(event.id)#\(day)" }
    }

    private struct EventDrag { let eventID: String; let resizes: Bool; var translation: CGSize }
    private struct Ghost { let day: Int; let start: Double; let end: Double }

    @State private var drag: EventDrag?
    @State private var ghost: Ghost?
    @State private var resizeHover: String?
    /// The hour of the event that Tab just reached, to bring it into view.
    @State private var focusedHour: Int?

    private var secondZone: TimeZone? { secondZoneID.isEmpty ? nil : TimeZone(identifier: secondZoneID) }
    private var gutter: CGFloat { secondZone == nil ? 58 : 112 }

    var body: some View {
        VStack(spacing: 0) {
            header
            allDay
            Divider()
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        hourLabels
                        GeometryReader { grid(columnWidth: $0.size.width / CGFloat(days.count)) }.padding(.leading, gutter)
                    }
                    .frame(height: 24 * hourHeight)
                    .padding(.vertical, 8)
                }
                // A visible scroll bar would shift the columns away from their headings.
                .scrollIndicators(.never)
                .onAppear { proxy.scrollTo(firstHour, anchor: .top) }
                .onChange(of: focusedHour) { _, hour in
                    guard let hour else { return }
                    proxy.scrollTo(hour)
                    focusedHour = nil
                }
            }
        }
    }

    private var firstHour: Int {
        let now = model.calendar.component(.hour, from: model.now)
        return days.contains { model.calendar.isDateInToday($0) } ? max(0, min(now - 2, 14)) : 7
    }

    // MARK: Heading

    private var header: some View {
        HStack(spacing: 0) {
            ZStack {
                Color.clear.frame(height: 1)
                if let secondZone {
                    HStack(spacing: 0) {
                        Text(zoneName(secondZone)).frame(width: 54, alignment: .trailing)
                        Text(zoneName(.current)).frame(width: 50, alignment: .trailing)
                    }
                    .font(.caption).foregroundStyle(.quiet).lineLimit(1)
                }
            }
            .frame(width: gutter, alignment: .leading)
            ForEach(days, id: \.self) { day in
                let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
                Button { model.show(day, as: .day) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(day.formatted(.dateTime.weekday(days.count == 1 ? .wide : .abbreviated))).font(.callout).foregroundStyle(.quiet)
                        Text(day.formatted(.dateTime.day())).font(.system(size: days.count == 1 ? 40 : 28, weight: isToday ? .medium : .light)).monospacedDigit()
                            .foregroundStyle(isToday ? Color.accentColor : .primary)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 6)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : ""))
                .help("Show this day")
            }
        }
        .padding(.vertical, 6)
    }

    private func zoneName(_ zone: TimeZone) -> String {
        zone.identifier.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? zone.identifier
    }

    @ViewBuilder private var allDay: some View {
        let items = CalendarItem.items(model, on: days) { $0.spansDays }
        let rows = SpanLayout.laneCount(items, days: days, model: model)
        if rows > 0 {
            Divider()
            HStack(alignment: .top, spacing: 0) {
                Text("All day").font(.caption).foregroundStyle(.quiet).padding(.trailing, 8).padding(.top, 5).frame(width: gutter, alignment: .trailing)
                SpanBars(days: days, items: items, maxLanes: 5, laneHeight: laneHeight, dayHeight: nil)
                    .frame(height: CGFloat(min(rows, 5)) * laneHeight)
            }
            .padding(.vertical, 4)
        }
    }

    private var hourLabels: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                let date = model.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: days[0])!
                HStack(spacing: 0) {
                    if let secondZone { label(date, zone: secondZone).frame(width: 54, alignment: .trailing) }
                    label(date, zone: .current).frame(width: 50, alignment: .trailing)
                }
                .offset(y: -7)
                .frame(width: gutter, height: hourHeight, alignment: .topLeading)
                .id(hour)
            }
        }
        .accessibilityHidden(true)
    }

    private func label(_ date: Date, zone: TimeZone) -> some View {
        var style = Date.FormatStyle.dateTime.hour().minute()
        style.timeZone = zone
        return Text(date.formatted(style)).font(.caption).monospacedDigit().foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.8)
    }

    // MARK: Grid

    private func minutes(_ date: Date, on day: Date) -> Double {
        if date <= day { return 0 }
        if date >= model.day(1, after: day) { return 1440 }
        let parts = model.calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour! * 60 + parts.minute!)
    }

    private var segments: [Segment] {
        let events = model.events.filter { !$0.spansDays }
        return days.enumerated().flatMap { index, day in
            let today = events.filter { model.occurs($0, on: day) }
            let spans = today.map { (minutes($0.start, on: day), minutes($0.end, on: day)) }
            let slots = DayLayout.arrange(spans.map { DateInterval(start: Date(timeIntervalSinceReferenceDate: $0.0 * 60), duration: max(0, $0.1 - $0.0) * 60) })
            return slots.map { Segment(event: today[$0.index], day: index, start: spans[$0.index].0, end: spans[$0.index].1, column: $0.column, columns: $0.columns) }
        }
    }

    private func grid(columnWidth: CGFloat) -> some View {
        let today = days.firstIndex { model.calendar.isDate($0, inSameDayAs: model.now) }
        return ZStack(alignment: .topLeading) {
            Canvas { context, size in
                var lines = Path()
                for hour in 0...24 {
                    lines.move(to: CGPoint(x: 0, y: CGFloat(hour) * hourHeight))
                    lines.addLine(to: CGPoint(x: size.width, y: CGFloat(hour) * hourHeight))
                }
                for day in 0..<days.count {
                    lines.move(to: CGPoint(x: CGFloat(day) * columnWidth, y: 0))
                    lines.addLine(to: CGPoint(x: CGFloat(day) * columnWidth, y: size.height))
                }
                context.stroke(lines, with: .color(Color(nsColor: .separatorColor)), lineWidth: 0.5)
            }
            .accessibilityHidden(true)

            Color.clear.contentShape(Rectangle())
                .gesture(SpatialTapGesture(count: 2).onEnded { tap in
                    let start = snap(tap.location.y, to: 30, rounding: .down)
                    create(Ghost(day: dayIndex(tap.location.x, columnWidth), start: start, end: start + model.defaultDuration / 60))
                })
                .gesture(DragGesture(minimumDistance: 6)
                    .onChanged { ghost = makeGhost($0, columnWidth) }
                    .onEnded { create(makeGhost($0, columnWidth)); ghost = nil })
                .help("Double-click or drag to add an event")
                .accessibilityHidden(true)

            if let today { NowLine(width: columnWidth).offset(x: CGFloat(today) * columnWidth, y: CGFloat(minutes(model.now, on: days[today])) / 60 * hourHeight) }

            ForEach(segments) { block($0, columnWidth: columnWidth) }

            if let ghost {
                RoundedRectangle(cornerRadius: 4).fill(Color.accentColor.opacity(0.25))
                    .overlay(alignment: .topLeading) { Text(time(ghost.start, on: ghost.day).timeText + " to " + time(ghost.end, on: ghost.day).timeText).font(.caption).monospacedDigit().padding(4) }
                    .frame(width: columnWidth - 4, height: CGFloat(ghost.end - ghost.start) / 60 * hourHeight)
                    .offset(x: CGFloat(ghost.day) * columnWidth + 2, y: CGFloat(ghost.start) / 60 * hourHeight)
                    .allowsHitTesting(false)
            }

            if let today { NowDot().offset(x: CGFloat(today) * columnWidth, y: CGFloat(minutes(model.now, on: days[today])) / 60 * hourHeight).accessibilityLabel("Current time \(model.now.timeText)") }
        }
        .coordinateSpace(.named("grid"))
    }

    private func block(_ segment: Segment, columnWidth: CGFloat) -> some View {
        let event = segment.event
        let moving = drag?.eventID == event.id ? drag : nil
        let dx = moving.map { $0.resizes ? 0 : ($0.translation.width / columnWidth).rounded() * columnWidth } ?? 0
        let dy = moving.map { CGFloat(snap($0.translation.height, to: 15)) / 60 * hourHeight } ?? 0
        let width = (columnWidth - 4) / CGFloat(segment.columns)
        let height = max(CGFloat(segment.end - segment.start) / 60 * hourHeight + (moving?.resizes == true ? dy : 0), 17) - 1

        return Button { model.openEventKey = segment.id } label: {
            VStack(alignment: .leading, spacing: 1) {
                // Side by side events get narrow: one smaller line, cut at the edge, shows more than a broken word or an ellipsis.
                Text(event.title).font((width < 60 ? Font.caption : .callout).weight(.medium)).strikethrough(event.isDeclined).lineLimit(height > 50 && width >= 60 ? 2 : 1)
                    .fixedSize(horizontal: width < 60, vertical: false)
                    .frame(minWidth: 0, maxWidth: .infinity, alignment: .leading)
                    .clipped()
                // Below 34 points the time no longer fits; the position in the grid still shows it.
                if height > 34 && width >= 34 {
                    Text(shownTime(event, moving, startOnly: width < 90) + (width < 90 ? "" : event.location.map { ", \($0)" } ?? "")).font(.caption).monospacedDigit().lineLimit(height > 66 && width >= 90 ? 2 : 1)
                }
            }
            .padding(.horizontal, width < 60 ? 2 : 5)
            .padding(.vertical, height < 22 ? 0 : 3)
        }
        .buttonStyle(EventButtonStyle(color: model.color(event.sourceID)))
        .keyboardAction(onFocus: { focusedHour = min(23, Int(segment.start / 60)) }) { model.openEventKey = segment.id }
        .help("\(event.title)\n\(timeRange(event))")
        .accessibilityLabel("\(event.title), \(timeRange(event)), \(model.source(event.sourceID)?.title ?? "")\(event.isDeclined ? ", declined" : "")")
        .highPriorityGesture(dragGesture(segment, columnWidth: columnWidth), isEnabled: event.canEdit)
        .frame(width: max(8, width - 2), height: height)
        .onContinuousHover { phase in
            if case .active(let point) = phase, event.canEdit, height > 24, point.y > height - edge { resizeHover = segment.id }
            else if resizeHover == segment.id { resizeHover = nil }
        }
        .pointerStyle(resizeHover == segment.id ? .frameResize(position: .bottom) : nil)
        .eventPopover(event, key: segment.id, model: model)
        .offset(x: CGFloat(segment.day) * columnWidth + 2 + CGFloat(segment.column) * width + dx,
                y: CGFloat(segment.start) / 60 * hourHeight + (moving?.resizes == true ? 0 : dy))
        .zIndex(moving == nil ? 0 : 1)
    }

    // MARK: Dragging

    /// Dragging from the bottom edge changes the length, from anywhere else the time.
    private func dragGesture(_ segment: Segment, columnWidth: CGFloat) -> some Gesture {
        let event = segment.event
        func state(_ value: DragGesture.Value) -> EventDrag {
            let bottom = CGFloat(segment.end) / 60 * hourHeight
            let isTall = CGFloat(segment.end - segment.start) / 60 * hourHeight > 25
            return EventDrag(eventID: event.id, resizes: isTall && value.startLocation.y > bottom - edge - 1, translation: value.translation)
        }
        return DragGesture(minimumDistance: 4, coordinateSpace: .named("grid"))
            .onChanged { drag = state($0) }
            .onEnded { value in
                let moved = moved(event, state(value), columnWidth)
                drag = nil
                model.move(event, start: moved.start, end: moved.end)
            }
    }

    private func moved(_ event: CalendarEvent, _ drag: EventDrag, _ columnWidth: CGFloat?) -> (start: Date, end: Date) {
        let minutes = Int(snap(drag.translation.height, to: 15))
        if drag.resizes {
            let end = model.calendar.date(byAdding: .minute, value: minutes, to: event.end)!
            return (event.start, max(end, event.start.addingTimeInterval(15 * 60)))
        }
        let days = columnWidth.map { Int((drag.translation.width / $0).rounded()) } ?? 0
        let start = model.calendar.date(byAdding: .minute, value: minutes, to: model.day(days, after: event.start))!
        return (start, start.addingTimeInterval(event.end.timeIntervalSince(event.start)))
    }

    private func shownTime(_ event: CalendarEvent, _ drag: EventDrag?, startOnly: Bool) -> String {
        let shown = drag.map { moved(event, $0, nil) } ?? (event.start, event.end)
        // While resizing, the end is the part that changes.
        if startOnly { return drag?.resizes == true ? "to \(shown.1.timeText)" : shown.0.timeText }
        return "\(shown.0.timeText) to \(shown.1.timeText)"
    }

    private func snap(_ y: CGFloat, to step: Double, rounding: FloatingPointRoundingRule = .toNearestOrAwayFromZero) -> Double {
        (Double(y / hourHeight) * 60 / step).rounded(rounding) * step
    }

    private func dayIndex(_ x: CGFloat, _ columnWidth: CGFloat) -> Int { min(max(Int(x / columnWidth), 0), days.count - 1) }

    private func makeGhost(_ value: DragGesture.Value, _ columnWidth: CGFloat) -> Ghost {
        let top = min(value.startLocation.y, value.location.y), bottom = max(value.startLocation.y, value.location.y)
        let start = min(max(snap(top, to: 15, rounding: .down), 0), 1425)
        return Ghost(day: dayIndex(value.startLocation.x, columnWidth), start: start, end: min(max(snap(bottom, to: 15, rounding: .up), start + 15), 1440))
    }

    private func time(_ minutes: Double, on day: Int) -> Date {
        let date = minutes >= 1440 ? model.day(1, after: days[day]) : days[day]
        let minutes = Int(minutes) % 1440
        return model.calendar.date(bySettingHour: minutes / 60, minute: minutes % 60, second: 0, of: date)!
    }

    private func create(_ ghost: Ghost) { model.newEvent(start: time(ghost.start, on: ghost.day), end: time(ghost.end, on: ghost.day)) }
}
