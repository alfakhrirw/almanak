import AlmanakCore
import SwiftUI
import WidgetKit

// MARK: Up Next

struct AgendaView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        switch family {
        #if os(iOS)
        case .accessoryInline:
            if let event = entry.nextEvent { Text("\(event.start.timeText) \(event.title)") } else { Text(emptyText) }
        case .accessoryCircular:
            VStack(spacing: -2) {
                Text(entry.date.formatted(.dateTime.weekday(.abbreviated))).font(.caption2)
                Text(entry.date.formatted(.dateTime.day())).font(.title2.weight(.medium)).monospacedDigit()
            }
            .widgetURL(AlmanakLink.day(entry.date))
        case .accessoryRectangular:
            VStack(alignment: .leading, spacing: 0) {
                if let event = entry.nextEvent {
                    Text(event.title).font(.headline).lineLimit(1).widgetAccentable()
                    Text(time(event)).monospacedDigit().lineLimit(1)
                    if let location = event.location { Text(location).lineLimit(1) }
                } else {
                    Text(emptyText)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(AlmanakLink.day(entry.nextEvent?.start ?? entry.date))
        #endif
        case .systemSmall:
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Numeral(day: entry.date)
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated))).font(.headline).foregroundStyle(palette.accent)
                    Spacer(minLength: 0)
                    if let weather = entry.weather?[entry.today] { WeatherSymbol(weather: weather).font(.body) }
                }
                Spacer(minLength: 4)
                if let event = entry.nextEvent ?? entry.upcoming.first {
                    Text(event.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                    HStack(spacing: 5) {
                        Dot(color: entry.color(event.sourceID))
                        Text(time(event)).font(.caption).monospacedDigit().foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.8)
                    }
                } else {
                    Text(emptyText).font(.subheadline).foregroundStyle(.quiet)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .widgetURL(AlmanakLink.day(entry.nextEvent?.start ?? entry.date))
        default:
            HStack(alignment: .top, spacing: 14) {
                VStack(alignment: .leading, spacing: 0) {
                    Numeral(day: entry.date).padding(.top, -6)
                    Text(entry.date.formatted(.dateTime.weekday(.abbreviated))).font(.headline).foregroundStyle(palette.accent)
                    Text(entry.date.formatted(.dateTime.month(.abbreviated))).font(.subheadline).foregroundStyle(.quiet)
                    if family == .systemLarge, let weather = entry.weather?[entry.today] {
                        VStack(alignment: .leading, spacing: 2) {
                            WeatherSymbol(weather: weather).font(.title3)
                            Text(weather.highText).font(.subheadline.weight(.medium)).monospacedDigit()
                            Text(weather.lowText).font(.subheadline).monospacedDigit().foregroundStyle(.quiet)
                        }
                        .padding(.top, 14)
                    }
                    Spacer(minLength: 0)
                    Link(destination: AlmanakLink.new) {
                        Image(systemName: "plus").font(.body.weight(.medium)).foregroundStyle(palette.accent).frame(width: 44, height: 32, alignment: .leading).contentShape(Rectangle())
                    }
                    .accessibilityLabel("New event or task")
                }
                .frame(width: 56, alignment: .leading)
                EventList(entry: entry, limit: family == .systemLarge ? 12 : 5)
            }
        }
    }

    private var emptyText: String { entry.eventAccess == .allowed ? "Nothing in the next 14 days" : entry.emptyText }

    private func time(_ event: CalendarEvent) -> String {
        let day = dayName(max(entry.today, entry.calendar.startOfDay(for: event.start)), from: entry.today)
        if event.spansDays { return "\(day), all day" }
        return day == "Today" ? "\(event.start.timeText) to \(event.end.timeText)" : "\(day), \(event.start.timeText)"
    }
}

// MARK: Tasks

struct TasksView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.palette) private var palette
    let entry: AlmanakEntry

    var body: some View {
        let tasks = entry.openTasks
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text("Tasks").font(.headline).foregroundStyle(palette.accent)
                Spacer()
                if !tasks.isEmpty { Text("\(tasks.count) open").font(.caption).monospacedDigit().foregroundStyle(.quiet) }
            }
            if entry.taskAccess != .allowed {
                Text(AlmanakEntry.askForAccess).font(.subheadline).foregroundStyle(.quiet)
            } else if tasks.isEmpty {
                Text("No open tasks").font(.subheadline).foregroundStyle(.quiet)
            } else {
                ViewThatFits(in: .vertical) {
                    ForEach((1...min(tasks.count, 10)).reversed(), id: \.self) { count in VStack(alignment: .leading, spacing: 4) { ForEach(tasks.prefix(count)) { row($0) } } }
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(AlmanakLink.tasks)
    }

    private func row(_ task: TaskItem) -> some View {
        HStack(spacing: 2) {
            Button(intent: CompleteTask(task)) {
                Image(systemName: "circle").foregroundStyle(palette.style == .color ? .white : entry.color(task.sourceID)).frame(width: 26, height: 30, alignment: .leading).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(!task.canEdit)
            .accessibilityLabel("Mark \(task.title) as done")
            VStack(alignment: .leading, spacing: 0) {
                Text(task.title).font(.subheadline).lineLimit(1)
                if let due = task.due {
                    let day = entry.calendar.startOfDay(for: due), isLate = day < entry.today
                    Text(isLate ? "Overdue" : dayName(day, from: entry.today) + (task.dueHasTime ? ", \(due.timeText)" : ""))
                        .font(.caption2).monospacedDigit().foregroundStyle(isLate ? palette.problem : .quiet).lineLimit(1)
                }
            }
        }
    }
}
