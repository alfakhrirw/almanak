import AlmanakCore
import SwiftUI

struct TasksScreen: View {
    var body: some View {
        NavigationStack { TasksList().navigationTitle("Tasks") }
    }
}

/// The open tasks and the field that adds one. A screen on iPhone, a panel beside the calendar on iPad.
struct TasksList: View {
    @Environment(AppModel.self) private var model
    @State private var newTitle = ""

    var body: some View {
        if model.taskAccess == .allowed {
            List {
                ForEach(model.taskGroups, id: \.name) { group in
                    Section {
                        ForEach(group.tasks) { task in
                            TaskLine(task: task, showsDue: true)
                                .listRowInsets(EdgeInsets(top: 2, leading: 16, bottom: 2, trailing: 16))
                                .swipeActions { if task.canEdit { Button("Delete", role: .destructive) { model.delete(task) } } }
                        }
                    } header: { Text(group.name).foregroundStyle(.quiet).listRowInsets(EdgeInsets(top: 8, leading: 16, bottom: 8, trailing: 16)) }
                }
            }
            .listStyle(.plain)
            .overlay {
                if model.isLoading { ProgressView("Loading tasks") }
                else if model.taskGroups.isEmpty { ContentUnavailableView("No open tasks", systemImage: "checklist", description: Text("Add one below. Tasks are saved in Reminders.").foregroundStyle(.quiet)) }
            }
            .safeAreaInset(edge: .bottom) {
                HStack(spacing: 10) {
                    Image(systemName: "plus").foregroundStyle(.quiet).accessibilityHidden(true)
                    TextField("Add a task", text: $newTitle, prompt: Text("Add a task: bayar sewa besok").foregroundStyle(.hint))
                        .accessibilityLabel("Add a task")
                        .submitLabel(.done).onSubmit(add)
                }
                .padding(.horizontal, 14).frame(minHeight: 46)
                .background(Color(uiColor: .secondarySystemBackground), in: .rect(cornerRadius: 12))
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(.background)
            }
        } else if model.taskAccess == .notAsked {
            ContentUnavailableView {
                Label("Connect Reminders", systemImage: "checklist")
            } description: {
                Text("Almanak shows and saves tasks in the Reminders app.").foregroundStyle(.quiet)
            } actions: {
                Button("Allow Access") { Task { await model.requestAccess() } }.buttonStyle(.borderedProminent).tint(.action)
            }
        } else {
            AccessNeeded(title: "Reminders access is off", detail: "Almanak shows tasks from the Reminders app. Turn on access to Reminders for Almanak in Settings.")
        }
    }

    private func add() {
        var entry = model.parse("todo " + newTitle)
        entry.kind = .task
        if entry.title.nonEmpty != nil, model.add(entry) { newTitle = "" }
    }
}
