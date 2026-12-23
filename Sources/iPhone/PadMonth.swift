import AlmanakCore
import SwiftUI

/// Six weeks with each day's events as bars. Tap a day to open it, or touch and hold a bar to move it to another day.
struct PadMonth: View {
    @Environment(AppModel.self) private var model
    @Binding var openEvent: CalendarEvent?
    @State private var movingID: String?

    var body: some View {
        let days = model.monthGrid
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { day in
                    Text(day.formatted(.dateTime.weekday())).font(.callout).foregroundStyle(.quiet)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 8)
                }
            }
            .padding(.vertical, 6).accessibilityHidden(true)
            GeometryReader { geometry in
                let height = geometry.size.height / 6
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { week in
                        let row = Array(days[week * 7..<week * 7 + 7]), items = CalendarItem.items(model, on: row)
                        ZStack(alignment: .topLeading) {
                            HStack(spacing: 0) { ForEach(row, id: \.self) { cell($0) } }
                            TouchBars(days: row, items: items, maxLanes: max(1, Int((height - 36) / TouchBars.laneHeight)), weekHeight: height, openEvent: $openEvent, movingID: $movingID)
                                .padding(.top, 34)
                        }
                        .frame(height: height)
                        // The week an event is dragged out of stays above the others.
                        .zIndex(items.contains { $0.id == movingID } ? 1 : 0)
                    }
                }
            }
        }
        .modifier(SwipeToStep(isEnabled: movingID == nil))
        .sensoryFeedback(.impact, trigger: movingID) { old, new in old == nil && new != nil }
    }

    private func cell(_ day: Date) -> some View {
        let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
        let isCurrentMonth = model.calendar.isDate(day, equalTo: model.selectedDate, toGranularity: .month)
        return Text(day.formatted(.dateTime.day())).font(.system(.title3, weight: isToday ? .semibold : .light)).monospacedDigit()
            .foregroundStyle(isToday ? Color.accentColor : isCurrentMonth ? .primary : .quiet)
            .padding(.horizontal, 8).padding(.top, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Color(uiColor: .secondarySystemBackground).opacity(isCurrentMonth ? 0 : 0.6))
            .overlay { Rectangle().stroke(Color(uiColor: .separator), lineWidth: 0.5) }
            .contentShape(Rectangle())
            .onTapGesture { model.show(day, as: .day) }
            .onLongPressGesture(minimumDuration: 0.45) { model.newEvent(start: day, isAllDay: true) }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : ""))
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { model.show(day, as: .day) }
            .accessibilityAction(named: "Add an all-day event") { model.newEvent(start: day, isAllDay: true) }
    }
}

/// Items as bars across one row of days, sized for fingers.
struct TouchBars: View {
    @Environment(AppModel.self) private var model
    let days: [Date]
    let items: [CalendarItem]
    let maxLanes: Int
    /// The distance between weeks, for dragging to another week. Nil when there is only one row.
    let weekHeight: CGFloat?
    @Binding var openEvent: CalendarEvent?
    @Binding var movingID: String?
    @State private var offset = CGSize.zero
    @State private var dragged: String?

    static let laneHeight: CGFloat = 26

    var body: some View {
        let spans = items.map { SpanLayout.span($0, days: days, model: model) }
        let lanes = DayLayout.lanes(spans)
        // One row is given up for the "more" links when not everything fits.
        let shown = (lanes.max() ?? -1) < maxLanes ? maxLanes : max(0, maxLanes - 1)
        GeometryReader { geometry in
            let width = geometry.size.width / CGFloat(days.count)
            ZStack(alignment: .topLeading) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    if lanes[index] < shown {
                        bar(item, dayWidth: width)
                            .frame(width: max(8, CGFloat(spans[index].count) * width - 4), height: Self.laneHeight - 2)
                            .offset(x: CGFloat(spans[index].lowerBound) * width + 2, y: CGFloat(lanes[index]) * Self.laneHeight)
                            .offset(dragged == item.id ? offset : .zero)
                            .zIndex(dragged == item.id ? 1 : 0)
                    }
                }
                ForEach(days.indices, id: \.self) { day in
                    let count = spans.indices.filter { lanes[$0] >= shown && spans[$0].contains(day) }.count
                    if count > 0 {
                        Button("\(count) more") { model.show(days[day], as: weekHeight == nil ? .agenda : .day) }
                            .buttonStyle(.plain).font(.caption).foregroundStyle(.quiet).padding(.horizontal, 6)
                            .frame(width: width, height: Self.laneHeight - 2, alignment: .leading).contentShape(Rectangle())
                            .offset(x: CGFloat(day) * width, y: CGFloat(shown) * Self.laneHeight)
                            .accessibilityLabel("\(count) more on \(days[day].formatted(date: .complete, time: .omitted))")
                    }
                }
            }
        }
    }

    @ViewBuilder private func bar(_ item: CalendarItem, dayWidth: CGFloat) -> some View {
        switch item {
        case .event(let event):
            HStack(spacing: 4) {
                if !event.spansDays {
                    CalendarDot(color: model.color(event.sourceID))
                    // A narrow day shows the title. The time is in the day view.
                    if dayWidth > 120 { Text(event.start.timeText).monospacedDigit().foregroundStyle(.quiet) }
                }
                Text(event.title).strikethrough(event.isDeclined)
            }
            .font(.caption).lineLimit(1).padding(.horizontal, 5)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .background { if event.spansDays || dragged == item.id {
                RoundedRectangle(cornerRadius: 5).fill(Color(uiColor: .systemBackground))
                RoundedRectangle(cornerRadius: 5).fill(model.color(event.sourceID).opacity(dragged == item.id ? 0.4 : 0.24))
            } }
            .contentShape(Rectangle())
            .hoverEffect()
            .onTapGesture { openEvent = event }
            .gesture(HoldAndDrag(isEnabled: event.canEdit) { size in
                dragged = item.id; movingID = item.id; offset = size
            } onEnd: { size in
                dragged = nil; movingID = nil; offset = .zero
                guard let size else { return }
                let weeks = weekHeight.map { Int((size.height / $0).rounded()) } ?? 0
                let shift = Int((size.width / dayWidth).rounded()) + weeks * 7
                model.move(event, start: model.day(shift, after: event.start), end: model.day(shift, after: event.end))
            })
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(event.title), \(timeRange(event)), \(model.source(event.sourceID)?.title ?? "")")
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { openEvent = event }
        case .task(let task):
            HStack(spacing: 0) {
                Button { model.toggle(task) } label: {
                    Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle").foregroundStyle(model.color(task.sourceID)).frame(width: 26, height: Self.laneHeight - 2).contentShape(Rectangle())
                }
                .accessibilityLabel(task.isCompleted ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
                Button { model.editor = .task(TaskDraft(task)) } label: {
                    Text(task.title).strikethrough(task.isCompleted).lineLimit(1).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading).contentShape(Rectangle())
                }
            }
            .font(.caption).buttonStyle(.plain).disabled(!task.canEdit)
        }
    }
}
