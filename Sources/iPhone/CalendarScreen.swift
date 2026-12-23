import AlmanakCore
import SwiftUI

struct CalendarScreen: View {
    @Environment(AppModel.self) private var model
    @Binding var addsEntry: Bool
    @State private var openEvent: CalendarEvent?
    @Environment(\.dynamicTypeSize) private var textSize
    @AppStorage("showsWholeMonth", store: AppModel.shared.defaults) private var showsMonth = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            content
                .navigationTitle(model.selectedDate.formatted(.dateTime.month(textSize.isAccessibilitySize ? .abbreviated : .wide).year()))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) { Button("Today") { model.goToToday() } }
                    ToolbarItemGroup(placement: .topBarTrailing) {
                        Menu {
                            Picker("View", selection: $model.mode) {
                                Label("Agenda", systemImage: "list.bullet").tag(ViewMode.agenda)
                                Label("Day", systemImage: "calendar.day.timeline.left").tag(ViewMode.day)
                            }
                            Toggle("Whole Month", isOn: $showsMonth)
                        } label: { Label("View", systemImage: model.mode == .day ? "calendar.day.timeline.left" : "list.bullet") }
                        Button { addsEntry = true } label: { Label("Add", systemImage: "plus") }.disabled(model.eventAccess != .allowed && model.taskAccess != .allowed)
                    }
                }
        }
        .sheet(item: $openEvent) { EventSheet(event: $0) }
    }

    private var content: some View {
        CalendarAccess {
            VStack(spacing: 0) {
                DayPicker(showsMonth: $showsMonth)
                Divider()
                if model.isLoading {
                    ProgressView("Loading events").frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if model.mode == .day {
                    DayGrid(days: [model.selectedDate], openEvent: $openEvent).id(model.selectedDate)
                } else {
                    AgendaList(openEvent: $openEvent)
                }
            }
        }
    }
}

/// The calendar, or how to give access to it.
struct CalendarAccess<Content: View>: View {
    @Environment(AppModel.self) private var model
    @ViewBuilder let content: Content

    var body: some View {
        switch model.eventAccess {
        case .notAsked:
            ContentUnavailableView {
                Label("Connect your calendars", systemImage: "calendar")
            } description: {
                Text("Almanak shows the accounts already on this \(deviceName), such as iCloud, Google and Exchange, plus tasks from Reminders. You will be asked to allow each one. Nothing is sent anywhere else.").foregroundStyle(.quiet)
            } actions: {
                Button("Allow Access") { Task { await model.requestAccess() } }.buttonStyle(.borderedProminent).tint(.action)
            }
        case .denied:
            AccessNeeded(title: "Calendar access is off", detail: "Turn on full access to Calendars for Almanak in Settings.")
        case .allowed: content
        }
    }
}

/// One week, or the whole month, to choose a day from. Swipe sideways for the next one.
struct DayPicker: View {
    @Environment(AppModel.self) private var model
    @Binding var showsMonth: Bool
    /// The iPad's sidebar always shows the month.
    var canFold = true

    private var days: [Date] {
        let grid = model.monthGrid
        if showsMonth {
            // A sixth week that belongs entirely to the next month is left out.
            let isNeeded = model.calendar.isDate(grid[35], equalTo: model.selectedDate, toGranularity: .month)
            return Array(grid.prefix(isNeeded ? 42 : 35))
        }
        let start = model.calendar.dateInterval(of: .weekOfYear, for: model.selectedDate)!.start
        return (0..<7).map { model.day($0, after: start) }
    }

    var body: some View {
        let days = days, events = model.events
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { Text($0.formatted(.dateTime.weekday(.narrow))).font(.caption).foregroundStyle(.quiet).frame(maxWidth: .infinity) }
            }
            .accessibilityHidden(true)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(days, id: \.self) { day in cell(day, hasEvents: events.contains { model.occurs($0, on: day) }) }
            }
            if canFold { Button { showsMonth.toggle() } label: {
                Image(systemName: showsMonth ? "chevron.up" : "chevron.down").font(.footnote.weight(.semibold)).foregroundStyle(.quiet)
                    .frame(maxWidth: .infinity, minHeight: 28).contentShape(Rectangle())
            }
            .accessibilityLabel(showsMonth ? "Show one week" : "Show the whole month") }
        }
        .padding(.horizontal, 8)
        .contentShape(Rectangle())
        // Takes over from the buttons below it, so a swipe never also presses a day.
        .highPriorityGesture(DragGesture(minimumDistance: 25).onEnded { value in
            guard abs(value.translation.width) > 50, abs(value.translation.width) > abs(value.translation.height) * 1.5 else { return }
            move(value.translation.width < 0 ? 1 : -1)
        })
        .accessibilityAction(named: showsMonth ? "Next month" : "Next week") { move(1) }
        .accessibilityAction(named: showsMonth ? "Previous month" : "Previous week") { move(-1) }
    }

    private func move(_ direction: Int) {
        model.show(model.calendar.date(byAdding: showsMonth ? .month : .weekOfYear, value: direction, to: model.selectedDate)!)
    }

    private func cell(_ day: Date, hasEvents: Bool) -> some View {
        let isToday = model.calendar.isDate(day, inSameDayAs: model.now), isSelected = day == model.selectedDate
        let isCurrent = !showsMonth || model.calendar.isDate(day, equalTo: model.selectedDate, toGranularity: .month)
        return Button { model.show(day) } label: {
            VStack(spacing: 2) {
                Text(day.formatted(.dateTime.day())).font(.title3.weight(isToday ? .bold : .regular)).monospacedDigit()
                    .foregroundStyle(isToday ? .today : isCurrent ? .primary : .quiet)
                // Marks a day that has events.
                Circle().fill(.secondary).frame(width: 4, height: 4).opacity(hasEvents ? 1 : 0)
            }
            .frame(maxWidth: .infinity, minHeight: 44)
            .background { if isSelected { RoundedRectangle(cornerRadius: 8).fill(.quaternary) } }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : "") + (hasEvents ? ", has events" : ""))
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

// MARK: Agenda

struct AgendaList: View {
    @Environment(AppModel.self) private var model
    @Binding var openEvent: CalendarEvent?

    var body: some View {
        let days = (0..<30).map { model.day($0, after: model.selectedDate) }.map { day in
            (day, model.events.filter { model.occurs($0, on: day) }.sorted { ($0.spansDays ? 0 : 1, $0.start) < ($1.spansDays ? 0 : 1, $1.start) },
             model.tasks.filter { $0.due.map { model.calendar.isDate($0, inSameDayAs: day) } ?? false })
        }.filter { !$0.1.isEmpty || !$0.2.isEmpty }
        if days.isEmpty {
            ContentUnavailableView("Nothing in the next 30 days", systemImage: "calendar", description: Text("Events and tasks from \(model.activeSet?.name ?? "your checked calendars") appear here. Tap + to add one.").foregroundStyle(.quiet))
        } else {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(days, id: \.0) { day, events, tasks in
                        DaySection(day: day) {
                            ForEach(events) { EventRow(event: $0, day: day, openEvent: $openEvent) }
                            ForEach(tasks) { TaskLine(task: $0) }
                        }
                    }
                }
            }
            // A new day starts at the top again.
            .id(model.selectedDate)
        }
    }
}

struct SearchScreen: View {
    @Environment(AppModel.self) private var model
    @State private var openEvent: CalendarEvent?

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Group {
                if model.eventAccess != .allowed {
                    ContentUnavailableView("Nothing to search yet", systemImage: "magnifyingglass", description: Text("Allow access to your calendars in the Calendar tab first.").foregroundStyle(.quiet))
                } else if model.searchText.nonEmpty == nil {
                    ContentUnavailableView("Search your events", systemImage: "magnifyingglass", description: Text("Type part of a title, a place or a note. Search covers one year back and one year ahead.").foregroundStyle(.quiet))
                } else {
                    SearchList(openEvent: $openEvent)
                }
            }
            .navigationTitle("Search")
            .searchable(text: $model.searchText, prompt: "Search events")
        }
        .sheet(item: $openEvent) { EventSheet(event: $0) }
    }
}

struct SearchList: View {
    @Environment(AppModel.self) private var model
    @Binding var openEvent: CalendarEvent?
    @State private var results: [CalendarEvent]?

    var body: some View {
        Group {
            if let results {
                if results.isEmpty {
                    ContentUnavailableView("No events match “\(model.searchText)”", systemImage: "magnifyingglass", description: Text("Search covers titles, places and notes, one year back and one year ahead, in the checked calendars.").foregroundStyle(.quiet))
                } else {
                    let groups = Dictionary(grouping: results) { model.calendar.startOfDay(for: $0.start) }
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 0) {
                            ForEach(groups.keys.sorted(), id: \.self) { day in
                                DaySection(day: day, showsYear: true) { ForEach(groups[day]!) { EventRow(event: $0, day: day, openEvent: $openEvent) } }
                            }
                        }
                    }
                }
            } else {
                ProgressView("Searching events").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: model.searchText) {
            // Wait for a pause in typing.
            guard (try? await Task.sleep(for: .milliseconds(250))) != nil else { return }
            let found = await model.search(model.searchText)
            if !Task.isCancelled { results = found }
        }
    }
}

/// The date numeral at the side, what happens that day next to it.
private struct DaySection<Rows: View>: View {
    @Environment(AppModel.self) private var model
    let day: Date
    var showsYear = false
    @ViewBuilder let rows: Rows

    var body: some View {
        let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
        HStack(alignment: .top, spacing: 8) {
            VStack(alignment: .leading, spacing: 0) {
                Text(day.formatted(.dateTime.day())).font(.system(.largeTitle, weight: isToday ? .medium : .light)).monospacedDigit()
                    .foregroundStyle(isToday ? Color.accentColor : .primary)
                Text(day.formatted(.dateTime.weekday(.abbreviated))).font(.subheadline)
                Text(day.formatted(showsYear ? .dateTime.month(.abbreviated).year() : .dateTime.month(.abbreviated))).font(.subheadline).foregroundStyle(.quiet).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(width: 64, alignment: .leading)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            VStack(alignment: .leading, spacing: 0) { rows }.padding(.top, 4)
        }
        .padding(.leading, 16).padding(.trailing, 12).padding(.vertical, 8)
        Divider().padding(.leading, 16)
    }
}

private struct EventRow: View {
    @Environment(AppModel.self) private var model
    let event: CalendarEvent
    let day: Date
    @Binding var openEvent: CalendarEvent?

    var body: some View {
        HStack(spacing: 8) {
            Button { openEvent = event } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    // As wide as a task's circle, so the titles line up.
                    CalendarDot(color: model.color(event.sourceID)).frame(width: 20)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(event.title).strikethrough(event.isDeclined).lineLimit(2)
                        Text(details).font(.subheadline).monospacedDigit().foregroundStyle(.quiet).lineLimit(2)
                    }
                    Spacer(minLength: 0)
                }
                .padding(.vertical, 6).frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(event.title), \(timeRange(event)), \(model.source(event.sourceID)?.title ?? "")\(event.isDeclined ? ", declined" : "")")
            // Only for the call that is on now or next, so the list stays calm.
            if event.id == model.nextMeeting?.id, let link = event.link {
                Button("Join") { model.join(event) }.buttonStyle(.bordered).accessibilityLabel("Join \(event.title) on \(link.service)")
            }
        }
        .contextMenu {
            if event.canEdit {
                Button("Edit", systemImage: "pencil") { model.editor = .event(EventDraft(event)) }
                Button("Delete", systemImage: "trash", role: .destructive) { model.requestDelete(event) }
            }
        }
    }

    private var details: String {
        let time = event.spansDays ? "All day" : model.calendar.isDate(event.start, inSameDayAs: day) ? "\(event.start.timeText) to \(event.end.timeText)" : "Until \(event.end.timeText)"
        return [time, event.location].compactMap { $0 }.joined(separator: ", ")
    }
}

/// A task with a full-size checkbox.
struct TaskLine: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    var showsDue = false

    var body: some View {
        HStack(spacing: 0) {
            Button { model.toggle(task) } label: {
                Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle").font(.title3).dynamicTypeSize(...DynamicTypeSize.xLarge).foregroundStyle(model.color(task.sourceID))
                    .frame(width: 44, height: 44).contentShape(Rectangle())
            }
            // The tap area is wider than the circle it is drawn around.
            .padding(.leading, -12).padding(.trailing, -4)
            .accessibilityLabel(task.isCompleted ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
            Button { model.editor = .task(TaskDraft(task)) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text((task.priority == 1 ? "Important: " : "") + task.title).strikethrough(task.isCompleted).lineLimit(2)
                    if let due { Text(due).font(.subheadline).monospacedDigit().foregroundStyle(.quiet) }
                }
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading).contentShape(Rectangle())
            }
        }
        .buttonStyle(.plain)
        .disabled(!task.canEdit)
    }

    private var due: String? {
        guard let due = task.due else { return nil }
        let time = task.dueHasTime ? due.timeText : nil
        return showsDue ? [due.formatted(.dateTime.weekday().day().month()), time].compactMap { $0 }.joined(separator: ", ") : time.map { "Due \($0)" }
    }
}

struct AccessNeeded: View {
    let title: String
    let detail: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "lock")
        } description: {
            Text(detail).foregroundStyle(.quiet)
        } actions: {
            Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }.buttonStyle(.borderedProminent).tint(.action)
        }
    }
}
