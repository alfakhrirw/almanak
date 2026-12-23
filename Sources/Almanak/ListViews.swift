import AlmanakCore
import SwiftUI

struct AgendaView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let days = model.visibleDays.map { ($0, CalendarItem.items(model, on: [$0])) }.filter { !$0.1.isEmpty }
        if days.isEmpty {
            ContentUnavailableView {
                Label("Nothing in the next 30 days", systemImage: "calendar")
            } description: {
                Text("Events and tasks from \(model.activeSet?.name ?? "your checked calendars") appear here.")
            } actions: {
                Button("Add an Event") { model.newEvent() }
            }
        } else {
            DayList(days: days)
        }
    }
}

struct SearchResults: View {
    @Environment(AppModel.self) private var model
    @State private var results: [CalendarEvent]?

    var body: some View {
        Group {
            if let results {
                if results.isEmpty {
                    ContentUnavailableView("No events match “\(model.searchText)”", systemImage: "magnifyingglass", description: Text("Search covers titles, places and notes, one year back and one year ahead, in the checked calendars."))
                } else {
                    let groups = Dictionary(grouping: results) { model.calendar.startOfDay(for: $0.start) }
                    DayList(days: groups.keys.sorted().map { ($0, groups[$0]!.map(CalendarItem.event)) }, showsYear: true)
                }
            } else {
                ProgressView("Searching events").frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .task(id: model.searchText) {
            // Wait for a pause in typing.
            guard (try? await Task.sleep(for: .milliseconds(200))) != nil else { return }
            let found = await model.search(model.searchText)
            if !Task.isCancelled { results = found }
        }
    }
}

private struct DayList: View {
    @Environment(AppModel.self) private var model
    let days: [(Date, [CalendarItem])]
    var showsYear = false
    /// The row that Tab just reached, to bring it into view.
    @State private var focusedRow: String?

    var body: some View {
        ScrollViewReader { proxy in
            list.onChange(of: focusedRow) { _, row in
                guard let row else { return }
                proxy.scrollTo(row, anchor: .center)
                focusedRow = nil
            }
        }
    }

    private var list: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(days, id: \.0) { day, items in
                    HStack(alignment: .top, spacing: 16) {
                        heading(day)
                        VStack(alignment: .leading, spacing: 2) { ForEach(items) { row($0, day: day) } }
                    }
                    .padding(.vertical, 12)
                    Divider()
                }
            }
            .padding(.horizontal, 20)
        }
    }

    private func heading(_ day: Date) -> some View {
        let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
        return VStack(alignment: .leading, spacing: 0) {
            Text(day.formatted(.dateTime.day())).font(.system(size: 32, weight: isToday ? .medium : .light)).monospacedDigit()
                .foregroundStyle(isToday ? Color.accentColor : .primary)
            Text(isToday ? "Today" : day.formatted(.dateTime.weekday(.wide))).font(.callout)
            Text(day.formatted(showsYear ? .dateTime.month().year() : .dateTime.month(.wide))).font(.callout).foregroundStyle(.quiet)
        }
        .frame(width: 96, alignment: .leading)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func row(_ item: CalendarItem, day: Date) -> some View {
        switch item {
        case .event(let event):
            let key = "\(event.id)#list\(day.timeIntervalSinceReferenceDate)"
            HStack(spacing: 8) {
                Button { model.openEventKey = key } label: {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(event.spansDays ? "All day" : event.start.timeText).monospacedDigit().foregroundStyle(.quiet).frame(width: 64, alignment: .trailing)
                        CalendarDot(color: model.color(event.sourceID))
                        Text(event.title).strikethrough(event.isDeclined)
                        if let location = event.location { Text(location).foregroundStyle(.quiet).lineLimit(1) }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 5).padding(.horizontal, 6)
                }
                .buttonStyle(EventButtonStyle(color: .primary, filled: false))
                .keyboardAction(onFocus: { focusedRow = key }) { model.openEventKey = key }
                .accessibilityLabel("\(event.title), \(timeRange(event)), \(model.source(event.sourceID)?.title ?? "")")
                .eventPopover(event, key: key, model: model)
                if let link = event.link, event.end > model.now, !event.isDeclined {
                    Button("Join \(link.service)") { model.join(event) }.controlSize(.small)
                }
            }
            .id(key)
        case .task(let task):
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(task.dueHasTime ? task.due!.timeText : "Task").monospacedDigit().foregroundStyle(.quiet).frame(width: 64, alignment: .trailing)
                TaskRow(task: task, showsDue: false, onFocus: { focusedRow = item.id })
            }
            .padding(.vertical, 5).padding(.horizontal, 6)
            .id(item.id)
        }
    }
}

struct TaskRow: View {
    @Environment(AppModel.self) private var model
    let task: TaskItem
    var showsDue = true
    var onFocus: () -> Void = {}

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            TaskCheckbox(task: task, onFocus: onFocus)
            Button { model.editor = .task(TaskDraft(task)) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text((task.priority == 1 ? "Important: " : "") + task.title).strikethrough(task.isCompleted)
                    if showsDue, let due = task.due {
                        Text(due.formatted(.dateTime.weekday().day().month()) + (task.dueHasTime ? ", " + due.timeText : "")).font(.caption).monospacedDigit().foregroundStyle(.quiet)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .keyboardAction(isEnabled: task.canEdit, onFocus: onFocus) { model.editor = .task(TaskDraft(task)) }
            .disabled(!task.canEdit)
        }
        .contextMenu {
            if task.canEdit {
                Button("Edit") { model.editor = .task(TaskDraft(task)) }
                Button("Delete", role: .destructive) { model.delete(task) }
            }
        }
    }
}

struct TasksPanel: View {
    @Environment(AppModel.self) private var model
    @State private var newTitle = ""
    @State private var selection: String?

    var body: some View {
        if model.taskAccess == .allowed {
            VStack(spacing: 0) {
                List(selection: $selection) {
                    ForEach(model.taskGroups, id: \.name) { name, tasks in
                        Section { ForEach(tasks) { TaskRow(task: $0) } } header: { Text(name).foregroundStyle(.quiet) }
                    }
                }
                // Tab stops at the list as a whole. The arrow keys pick a task, Space checks it and Return edits it.
                .onKeyPress(keys: [.space, .return], phases: .down) { press in
                    guard let task = model.tasks.first(where: { $0.id == selection }), task.canEdit else { return .ignored }
                    if press.key == .space { model.toggle(task) } else { model.editor = .task(TaskDraft(task)) }
                    return .handled
                }
                .overlay {
                    if model.taskGroups.isEmpty { ContentUnavailableView("No open tasks", systemImage: "checklist", description: Text("Add one below. Tasks are saved in Reminders.")) }
                }
                Divider()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Add a task").font(.caption).foregroundStyle(.quiet)
                    TextField("Add a task", text: $newTitle, prompt: Text("Pay rent on the 5th")).onSubmit(add)
                }
                .padding(12)
            }
        } else {
            AccessHelp(title: "Reminders access is off", detail: "Almanak shows tasks from the Reminders app. Turn on access to see and edit them here.", pane: "Privacy_Reminders")
        }
    }

    private func add() {
        var entry = model.parse("todo " + newTitle)
        entry.kind = .task
        if entry.title.nonEmpty != nil, model.add(entry) { newTitle = "" }
    }
}

struct AccessHelp: View {
    let title: String
    let detail: String
    let pane: String

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: "lock")
        } description: {
            Text(detail)
        } actions: {
            Button("Open Privacy Settings") { NSWorkspace.shared.open(URL(string: "x-apple.systempreferences:com.apple.preference.security?\(pane)")!) }
        }
    }
}
