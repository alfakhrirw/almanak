import AlmanakCore
import SwiftUI

struct MenuBarLabel: View {
    let model: AppModel
    @AppStorage(Keys.menuTitle, store: AppModel.shared.defaults) private var showsNext = true

    var body: some View {
        // Only events within 12 hours, so the menu bar stays short.
        if showsNext, let event = model.nextEvent, event.start.timeIntervalSince(model.now) < 12 * 3600 {
            let title = event.title.count > 24 ? event.title.prefix(23) + "…" : Substring(event.title)
            Image(systemName: "calendar")
            Text("\(title) \(countdown(to: event.start, from: model.now))")
        } else {
            Image(systemName: "calendar").accessibilityLabel("Almanak")
        }
    }
}

struct MenuBarView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(model.now.formatted(.dateTime.day())).font(.system(size: 40, weight: .light)).monospacedDigit()
                VStack(alignment: .leading, spacing: 0) {
                    Text(model.now.formatted(.dateTime.weekday(.wide))).font(.headline)
                    Text(model.now.formatted(.dateTime.month(.wide).year())).foregroundStyle(.quiet)
                }
                Spacer()
                Button("Add") { dismiss(); QuickEntryPanel.toggle() }.help("New event or task")
            }
            .padding(16)
            Divider()
            content
            Divider()
            HStack {
                Button("Open Almanak") { dismiss(); AppDelegate.showMainWindow() }
                Spacer()
                SettingsLink { Text("Settings") }.simultaneousGesture(TapGesture().onEnded { NSApp.activate(ignoringOtherApps: true) })
                Button("Quit") { NSApp.terminate(nil) }
            }
            .buttonStyle(.link)
            .padding(12)
        }
        .frame(width: 330)
    }

    @ViewBuilder private var content: some View {
        if model.eventAccess != .allowed {
            VStack(alignment: .leading, spacing: 8) {
                Text("Almanak can't see your calendars yet.")
                Button("Set Up Access") { dismiss(); AppDelegate.showMainWindow() }
            }
            .padding(16)
        } else if model.isLoading {
            ProgressView("Loading events").controlSize(.small).frame(maxWidth: .infinity).padding(24)
        } else {
            let events = Array(model.upcoming.prefix(8)), tasks = dueTasks
            if events.isEmpty && tasks.isEmpty {
                Text("Nothing in the next 7 days. Choose Add to plan something.").foregroundStyle(.quiet).padding(16)
            } else {
                ScrollView {
                    VStack(alignment: .leading, spacing: 10) {
                        if !tasks.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text("Tasks due").font(.subheadline.weight(.semibold))
                                ForEach(tasks) { TaskRow(task: $0, showsDue: false) }
                            }
                        }
                        ForEach(days(events), id: \.0) { day, events in
                            VStack(alignment: .leading, spacing: 4) {
                                Text(name(day)).font(.subheadline.weight(.semibold))
                                ForEach(events) { row($0) }
                            }
                        }
                    }
                    .padding(16)
                }
                .frame(maxHeight: 380)
            }
        }
    }

    private var dueTasks: [TaskItem] {
        let tomorrow = model.day(1, after: model.calendar.startOfDay(for: model.now))
        return Array(model.tasks.filter { !$0.isCompleted && ($0.due.map { $0 < tomorrow } ?? false) }.prefix(5))
    }

    private func days(_ events: [CalendarEvent]) -> [(Date, [CalendarEvent])] {
        let today = model.calendar.startOfDay(for: model.now)
        let groups = Dictionary(grouping: events) { max(today, model.calendar.startOfDay(for: $0.start)) }
        return groups.keys.sorted().map { ($0, groups[$0]!) }
    }

    private func name(_ day: Date) -> String {
        if model.calendar.isDateInToday(day) { return "Today" }
        if model.calendar.isDateInTomorrow(day) { return "Tomorrow" }
        return day.formatted(.dateTime.weekday(.wide).day().month())
    }

    private func row(_ event: CalendarEvent) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Button { dismiss(); model.show(event.start, as: .day); AppDelegate.showMainWindow() } label: {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    CalendarDot(color: model.color(event.sourceID))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(event.title).lineLimit(1)
                        Text(event.spansDays ? "All day" : "\(event.start.timeText) to \(event.end.timeText)").font(.caption).monospacedDigit().foregroundStyle(.quiet)
                    }
                }
                .padding(4)
            }
            .buttonStyle(EventButtonStyle(color: .primary, filled: false))
            if let link = event.link { Button("Join") { dismiss(); model.join(event) }.controlSize(.small).accessibilityLabel("Join \(event.title) on \(link.service)") }
        }
        .fixedSize(horizontal: false, vertical: true)
    }
}
