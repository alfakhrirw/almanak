import AlmanakCore
import SwiftUI

/// One day or a week by the hour. Touch and hold an event to move it, or an empty hour to add one.
struct DayGrid: View {
    @Environment(AppModel.self) private var model
    let days: [Date]
    @Binding var openEvent: CalendarEvent?
    @State private var moving: Shift?

    private struct Shift: Equatable { let id: String; var minutes: Int; var days: Int }

    private let hourHeight: CGFloat = 56
    private let gutter: CGFloat = 60

    private var isWeek: Bool { days.count > 1 }

    var body: some View {
        let events = model.events
        VStack(spacing: 0) {
            if isWeek { heading; barStrip } else { allDay(events.filter { $0.spansDays && model.occurs($0, on: days[0]) }) }
            ScrollViewReader { proxy in
                ScrollView {
                    ZStack(alignment: .topLeading) {
                        hours
                        GeometryReader { grid(events.filter { !$0.spansDays }, width: $0.size.width / CGFloat(days.count)) }.padding(.leading, gutter).padding(.trailing, 12)
                    }
                    .frame(height: 24 * hourHeight)
                    .padding(.vertical, 10)
                }
                .onAppear { proxy.scrollTo(firstHour(events), anchor: UnitPoint(x: 0, y: 0.02)) }
            }
        }
        .sensoryFeedback(.impact, trigger: moving?.id) { old, new in old == nil && new != nil }
        .modifier(SwipeToStep(isEnabled: isWeek && moving == nil))
    }

    private func firstHour(_ events: [CalendarEvent]) -> Int {
        if days.contains(where: { model.calendar.isDate($0, inSameDayAs: model.now) }) { return max(0, model.calendar.component(.hour, from: model.now) - 1) }
        if isWeek { return 7 }
        let first = events.first { !$0.spansDays && $0.start >= days[0] && model.occurs($0, on: days[0]) }.map { model.calendar.component(.hour, from: $0.start) } ?? 8
        return max(0, min(first, 9) - 1)
    }

    // MARK: Above the hours

    private var heading: some View {
        HStack(spacing: 0) {
            ForEach(days, id: \.self) { day in
                let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
                Button { model.show(day, as: .day) } label: {
                    VStack(alignment: .leading, spacing: 0) {
                        Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.callout).foregroundStyle(.quiet)
                        Text(day.formatted(.dateTime.day())).font(.system(.title, weight: isToday ? .medium : .light)).monospacedDigit()
                            .foregroundStyle(isToday ? Color.accentColor : .primary)
                    }
                    .padding(.horizontal, 6).frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain).hoverEffect()
                .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : ""))
                .accessibilityHint("Shows this day")
            }
        }
        .padding(.leading, gutter).padding(.trailing, 12).padding(.vertical, 4)
    }

    @ViewBuilder private var barStrip: some View {
        let items = CalendarItem.items(model, on: days) { $0.spansDays }
        let rows = min(4, SpanLayout.laneCount(items, days: days, model: model))
        if rows > 0 {
            HStack(alignment: .top, spacing: 0) {
                Text("All day").font(.caption).foregroundStyle(.quiet).padding(.trailing, 8).padding(.top, 5).frame(width: gutter, alignment: .trailing)
                TouchBars(days: days, items: items, maxLanes: 4, weekHeight: nil, openEvent: $openEvent, movingID: .constant(nil))
                    .frame(height: CGFloat(rows) * TouchBars.laneHeight).padding(.trailing, 12)
            }
            .padding(.bottom, 6)
        }
        Divider()
    }

    @ViewBuilder private func allDay(_ events: [CalendarEvent]) -> some View {
        let tasks = model.tasks.filter { $0.due.map { model.calendar.isDate($0, inSameDayAs: days[0]) } ?? false }
        if !events.isEmpty || !tasks.isEmpty {
            VStack(alignment: .leading, spacing: 2) {
                ForEach(events) { event in
                    Button { openEvent = event } label: {
                        HStack(spacing: 8) { CalendarDot(color: model.color(event.sourceID)); Text(event.title).strikethrough(event.isDeclined).lineLimit(1) }
                            .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(event.title), all day")
                }
                ForEach(tasks) { TaskLine(task: $0) }
            }
            .padding(.horizontal, 16).padding(.vertical, 4)
            Divider()
        }
    }

    // MARK: Hours

    private func time(_ hour: Int, on day: Date) -> Date { model.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: day)! }

    private var hours: some View {
        VStack(spacing: 0) {
            ForEach(0..<24, id: \.self) { hour in
                HStack(alignment: .top, spacing: 8) {
                    Text(time(hour, on: days[0]).timeText).font(.caption).monospacedDigit().foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.7).frame(width: gutter - 8, alignment: .trailing).offset(y: -7)
                    VStack(spacing: 0) { Divider(); Color.clear }
                }
                .frame(height: hourHeight)
                .id(hour)
            }
        }
        .accessibilityHidden(true)
    }

    private func position(_ date: Date, on day: Date) -> CGFloat {
        if date <= day { return 0 }
        if date >= model.day(1, after: day) { return 24 * hourHeight }
        let parts = model.calendar.dateComponents([.hour, .minute], from: date)
        return (CGFloat(parts.hour!) + CGFloat(parts.minute!) / 60) * hourHeight
    }

    private func grid(_ events: [CalendarEvent], width: CGFloat) -> some View {
        let today = days.firstIndex { model.calendar.isDate($0, inSameDayAs: model.now) }
        return ZStack(alignment: .topLeading) {
            HStack(spacing: 0) {
                ForEach(days, id: \.self) { day in
                    VStack(spacing: 0) {
                        ForEach(0..<24, id: \.self) { hour in
                            Color.clear.contentShape(Rectangle()).frame(height: hourHeight)
                                .onLongPressGesture(minimumDuration: 0.45) { model.newEvent(start: time(hour, on: day)) }
                        }
                    }
                    .frame(width: width)
                    .overlay(alignment: .leading) { if isWeek { Rectangle().fill(Color(uiColor: .separator)).frame(width: 0.5) } }
                }
            }
            .accessibilityHidden(true)
            if let today { NowLine(width: width).offset(x: CGFloat(today) * width, y: position(model.now, on: days[today])) }
            ForEach(Array(days.enumerated()), id: \.element) { index, day in
                column(day, events.filter { model.occurs($0, on: day) }, x: CGFloat(index) * width, width: width)
            }
            if let today { NowDot().offset(x: CGFloat(today) * width, y: position(model.now, on: days[today])).accessibilityLabel("Current time \(model.now.timeText)") }
        }
    }

    private func column(_ day: Date, _ events: [CalendarEvent], x: CGFloat, width: CGFloat) -> some View {
        let slots = DayLayout.arrange(events.map { event in
            let top = max(event.start, day), bottom = min(event.end, model.day(1, after: day))
            return DateInterval(start: top, end: max(top, bottom))
        }, minimum: 30 * 60)
        return ForEach(slots, id: \.index) { slot in
            let event = events[slot.index], top = position(event.start, on: day), column = (width - (isWeek ? 3 : 0)) / CGFloat(slot.columns)
            let shift = moving?.id == event.id ? moving : nil
            block(event, width: column - 2, height: max(26, position(event.end, on: day) - top - 1), dayWidth: width)
                .frame(width: max(8, column - 2))
                .offset(x: x + (isWeek ? 2 : 0) + CGFloat(slot.column) * column + CGFloat(shift?.days ?? 0) * width, y: top + CGFloat(shift?.minutes ?? 0) / 60 * hourHeight)
                .zIndex(shift == nil ? 0 : 1)
        }
    }

    private func block(_ event: CalendarEvent, width: CGFloat, height: CGFloat, dayWidth: CGFloat) -> some View {
        let shift = moving?.id == event.id ? Double(moving!.minutes) * 60 : 0, isMoving = moving?.id == event.id
        let color = model.color(event.sourceID), isNarrow = width < 130
        let start = event.start.addingTimeInterval(shift).timeText
        return VStack(alignment: .leading, spacing: 1) {
            Text(event.title).font((isNarrow ? Font.caption : .subheadline).weight(.medium)).strikethrough(event.isDeclined).lineLimit(height > 60 ? 2 : 1)
            if height > 42 {
                Text(isNarrow ? start : "\(start) to \(event.end.addingTimeInterval(shift).timeText)" + (event.location.map { ", \($0)" } ?? "")).font(.caption).monospacedDigit().lineLimit(1)
            }
        }
        .padding(.horizontal, isNarrow ? 4 : 8).padding(.vertical, 4)
        .frame(maxWidth: .infinity, minHeight: height, maxHeight: height, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 6).fill(Color(uiColor: .systemBackground))
            RoundedRectangle(cornerRadius: 6).fill(color.opacity(isMoving ? 0.4 : 0.24))
        }
        .contentShape(Rectangle())
        .hoverEffect()
        .onTapGesture { openEvent = event }
        .gesture(move(event, dayWidth: dayWidth))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(event.title), \(timeRange(event)), \(model.source(event.sourceID)?.title ?? "")\(event.isDeclined ? ", declined" : "")")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { openEvent = event }
    }

    private func move(_ event: CalendarEvent, dayWidth: CGFloat) -> HoldAndDrag {
        func shift(_ size: CGSize) -> Shift {
            Shift(id: event.id, minutes: Int((size.height / hourHeight * 4).rounded()) * 15, days: isWeek ? Int((size.width / dayWidth).rounded()) : 0)
        }
        return HoldAndDrag(isEnabled: event.canEdit) { moving = shift($0) } onEnd: { size in
            moving = nil
            guard let shift = size.map(shift), shift.minutes != 0 || shift.days != 0 else { return }
            let seconds = Double(shift.minutes) * 60
            model.move(event, start: model.day(shift.days, after: event.start).addingTimeInterval(seconds), end: model.day(shift.days, after: event.end).addingTimeInterval(seconds))
        }
    }
}

/// Touch, hold, then drag. SwiftUI's own combination loses to the scroll view.
struct HoldAndDrag: UIGestureRecognizerRepresentable {
    let isEnabled: Bool
    let onChange: (CGSize) -> Void
    /// Nil when the system interrupted the drag.
    let onEnd: (CGSize?) -> Void

    final class Coordinator { var start = CGPoint.zero }

    /// Whether an event is being dragged, or was a moment ago. The same finger must not also count as a swipe to another week.
    @MainActor static var isRecent: Bool { active?.state == .began || active?.state == .changed || Date.now.timeIntervalSince(lastEnd) < 0.4 }
    /// Weak, so a view that disappears during a drag cannot block swiping for good.
    @MainActor private static weak var active: UILongPressGestureRecognizer?
    @MainActor private static var lastEnd = Date.distantPast

    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.35
        recognizer.isEnabled = isEnabled
        return recognizer
    }

    func updateUIGestureRecognizer(_ recognizer: UILongPressGestureRecognizer, context: Context) { recognizer.isEnabled = isEnabled }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        // The recognizer's own window position ignores that an iPad is turned on its side.
        let point = context.converter.location(in: .global), start = context.coordinator.start
        let size = CGSize(width: point.x - start.x, height: point.y - start.y)
        Self.active = recognizer
        if recognizer.state != .began, recognizer.state != .changed { Self.lastEnd = .now }
        switch recognizer.state {
        case .began: context.coordinator.start = point; onChange(.zero)
        case .changed: onChange(size)
        case .ended: onEnd(size)
        default: onEnd(nil)
        }
    }
}

/// Swiping sideways shows the next or previous week or month.
struct SwipeToStep: ViewModifier {
    @Environment(AppModel.self) private var model
    let isEnabled: Bool

    func body(content: Content) -> some View {
        // Blank places, such as an empty all-day row, take the swipe too.
        content.contentShape(Rectangle()).simultaneousGesture(DragGesture(minimumDistance: 30).onEnded { value in
            guard !HoldAndDrag.isRecent, abs(value.translation.width) > 90, abs(value.translation.width) > abs(value.translation.height) * 2 else { return }
            model.step(value.translation.width < 0 ? 1 : -1)
        }, isEnabled: isEnabled)
    }
}
