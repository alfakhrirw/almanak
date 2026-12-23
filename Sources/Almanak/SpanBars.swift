import AlmanakCore
import SwiftUI

/// Items drawn as bars across one row of days. Used by the all-day strip and each week of the month view.
struct SpanBars: View {
    @Environment(AppModel.self) private var model
    let days: [Date]
    let items: [CalendarItem]
    let maxLanes: Int
    let laneHeight: CGFloat
    /// The distance between weeks, for dragging to another week. Nil when there is only one row.
    let dayHeight: CGFloat?

    @State private var drag: (id: String, translation: CGSize)?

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
                        bar(item, columnWidth: width)
                            .frame(width: max(8, CGFloat(spans[index].count) * width - 4), height: laneHeight - 2)
                            .offset(x: CGFloat(spans[index].lowerBound) * width + 2, y: CGFloat(lanes[index]) * laneHeight)
                            .offset(drag?.id == item.id ? drag!.translation : .zero)
                            .zIndex(drag?.id == item.id ? 1 : 0)
                    }
                }
                ForEach(days.indices, id: \.self) { day in
                    let count = spans.indices.filter { lanes[$0] >= shown && spans[$0].contains(day) }.count
                    if count > 0 {
                        Button("\(count) more") { model.show(days[day], as: dayHeight == nil ? .agenda : .day) }
                            .buttonStyle(.plain).font(.caption).foregroundStyle(.quiet)
                            .padding(.horizontal, 5)
                            .frame(width: width, height: laneHeight - 2, alignment: .leading)
                            .keyboardAction { model.show(days[day], as: dayHeight == nil ? .agenda : .day) }
                            .offset(x: CGFloat(day) * width + 2, y: CGFloat(shown) * laneHeight)
                            .accessibilityLabel("\(count) more on \(days[day].formatted(date: .complete, time: .omitted))")
                    }
                }
            }
        }
    }

    @ViewBuilder private func bar(_ item: CalendarItem, columnWidth: CGFloat) -> some View {
        switch item {
        case .event(let event):
            let key = "\(event.id)#bar\(days[0].timeIntervalSinceReferenceDate)"
            Button { model.openEventKey = key } label: {
                HStack(spacing: 4) {
                    if !event.spansDays {
                        CalendarDot(color: model.color(event.sourceID))
                        Text(event.start.timeText).monospacedDigit().foregroundStyle(.quiet)
                    }
                    Text(event.title).strikethrough(event.isDeclined)
                }
                .font(.caption).lineLimit(1).padding(.horizontal, 5).frame(maxHeight: .infinity)
            }
            .buttonStyle(EventButtonStyle(color: model.color(event.sourceID), filled: event.spansDays))
            .keyboardAction { model.openEventKey = key }
            .help("\(event.title)\n\(timeRange(event))")
            .accessibilityLabel("\(event.title), \(timeRange(event)), \(model.source(event.sourceID)?.title ?? "")")
            .highPriorityGesture(
                DragGesture(minimumDistance: 4, coordinateSpace: .global)
                    .onChanged { drag = (item.id, $0.translation) }
                    .onEnded { value in
                        drag = nil
                        let weeks = dayHeight.map { Int((value.translation.height / $0).rounded()) } ?? 0
                        let offset = Int((value.translation.width / columnWidth).rounded()) + weeks * 7
                        model.move(event, start: model.day(offset, after: event.start), end: model.day(offset, after: event.end))
                    },
                isEnabled: event.canEdit
            )
            .eventPopover(event, key: key, model: model)
        case .task(let task):
            HStack(spacing: 4) {
                TaskCheckbox(task: task)
                Button { model.editor = .task(TaskDraft(task)) } label: {
                    Text(task.title).strikethrough(task.isCompleted).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .keyboardAction(isEnabled: task.canEdit) { model.editor = .task(TaskDraft(task)) }
                .disabled(!task.canEdit)
                .help(task.title)
            }
            .font(.caption).padding(.horizontal, 4)
        }
    }
}

struct MonthView: View {
    @Environment(AppModel.self) private var model
    private let laneHeight: CGFloat = 20

    var body: some View {
        let days = model.monthGrid
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { day in
                    Text(day.formatted(.dateTime.weekday())).font(.callout).foregroundStyle(.quiet)
                        .frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 8)
                }
            }
            .padding(.vertical, 6)
            GeometryReader { geometry in
                let height = geometry.size.height / 6
                VStack(spacing: 0) {
                    ForEach(0..<6, id: \.self) { week in
                        row(Array(days[week * 7..<week * 7 + 7]), height: height).zIndex(Double(6 - week))
                    }
                }
            }
        }
    }

    private func row(_ days: [Date], height: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            HStack(spacing: 0) { ForEach(days, id: \.self) { cell($0) } }
            SpanBars(days: days, items: CalendarItem.items(model, on: days), maxLanes: max(1, Int((height - 32) / laneHeight)), laneHeight: laneHeight, dayHeight: height)
                .padding(.top, 30)
        }
        .frame(height: height)
    }

    private func cell(_ day: Date) -> some View {
        let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
        let isCurrentMonth = model.calendar.isDate(day, equalTo: model.selectedDate, toGranularity: .month)
        return VStack(alignment: .leading, spacing: 0) {
            Button { model.show(day, as: .day) } label: {
                Text(day.formatted(.dateTime.day())).font(.system(size: 18, weight: isToday ? .semibold : .light)).monospacedDigit()
                    .foregroundStyle(isToday ? Color.accentColor : isCurrentMonth ? .primary : .quiet)
                    .padding(.horizontal, 8).padding(.top, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : ""))
            .help("Show this day")
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background { Color(nsColor: .controlBackgroundColor).opacity(isCurrentMonth ? 1 : 0.35) }
        .overlay { Rectangle().stroke(Color(nsColor: .separatorColor), lineWidth: 0.5) }
        .contentShape(Rectangle())
        .onTapGesture(count: 2) { model.newEvent(start: day, isAllDay: true) }
        .help("Double-click to add an all-day event")
    }
}
