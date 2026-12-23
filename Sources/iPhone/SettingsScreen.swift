import AlmanakCore
import SwiftUI

struct SettingsScreen: View {
    var isSheet = false
    @Environment(AppModel.self) private var model
    @AppStorage(Keys.defaultEvents, store: AppModel.shared.defaults) private var defaultEvents = ""
    @AppStorage(Keys.defaultTasks, store: AppModel.shared.defaults) private var defaultTasks = ""
    @AppStorage(Keys.duration, store: AppModel.shared.defaults) private var duration = 60
    @AppStorage(Keys.dayFirst, store: AppModel.shared.defaults) private var dayFirst = true
    @State private var namesSet = false
    @State private var setName = ""

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            Form {
                if model.isDemo { Section { Text("Sample data. Your real calendars are not shown or changed.") } }
                Section {
                    Picker("Calendar set", selection: $model.activeSetID) {
                        Text("All calendars").tag(UUID?.none)
                        ForEach(model.sets) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    Button("Save Checked as Set") { setName = ""; namesSet = true }.disabled(model.sources.isEmpty)
                    if !model.sets.isEmpty { NavigationLink("Edit Sets") { SetsScreen() } }
                } footer: { Text("A set shows a group of calendars and task lists together, such as work or family.").foregroundStyle(.quiet) }
                ForEach(model.accounts, id: \.self) { account in
                    Section { ForEach(model.sources(.events).filter { $0.account == account }) { SourceToggle(source: $0) } } header: { heading(account) }
                }
                if !model.sources(.tasks).isEmpty { Section { ForEach(model.sources(.tasks)) { SourceToggle(source: $0) } } header: { heading("Task lists") } }
                Section {
                    Picker("Calendar", selection: $defaultEvents) {
                        Text("System default").tag("")
                        ForEach(model.sources(.events, writable: true)) { Text($0.title).tag($0.id) }
                    }
                    Picker("Task list", selection: $defaultTasks) {
                        Text("System default").tag("")
                        ForEach(model.sources(.tasks, writable: true)) { Text($0.title).tag($0.id) }
                    }
                    Picker("Event length", selection: $duration) { ForEach([15, 30, 45, 60, 90, 120], id: \.self) { Text("\($0) min").tag($0) } }
                    Picker("Read 5/12 as", selection: $dayFirst) { Text("5 December").tag(true); Text("May 12").tag(false) }
                } header: { heading("New items") }
                Section { WeatherSettings() } header: { heading("Weather in widgets") }
                Section {
                    Text("Google, work and other accounts come from this \(deviceName). Add them in Settings, under Apps, Calendar, Calendar Accounts.")
                    Button("Open Settings") { UIApplication.shared.open(URL(string: UIApplication.openSettingsURLString)!) }
                } header: { heading("Accounts") }
            }
            .navigationTitle("Settings")
            .sheetClose(isSheet)
        }
        .alert("Name this set", isPresented: $namesSet) {
            TextField("Name", text: $setName)
            Button("Save") { if let name = setName.nonEmpty { model.addSet(named: name) } }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It will show the calendars and lists that are checked now.") }
    }

    private func heading(_ text: String) -> some View { Text(text).foregroundStyle(.quiet) }
}

/// Shows or hides one calendar or task list.
struct SourceToggle: View {
    @Environment(AppModel.self) private var model
    let source: CalendarSource

    var body: some View {
        Toggle(isOn: Binding(get: { model.isVisible(source.id) }, set: { model.setVisible(source.id, $0) })) {
            HStack(spacing: 10) { CalendarDot(color: source.color); Text(source.title) }
        }
    }
}

private struct SetsScreen: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        List {
            ForEach($model.sets) { $set in
                TextField("Name", text: $set.name)
            }
            .onDelete { offsets in
                let removed = offsets.map { model.sets[$0].id }
                if let active = model.activeSetID, removed.contains(active) { model.activeSetID = nil }
                model.sets.remove(atOffsets: offsets)
            }
        }
        .overlay { if model.sets.isEmpty { ContentUnavailableView("No calendar sets", systemImage: "square.stack", description: Text("Go back and choose Save Checked as Set.").foregroundStyle(.quiet)) } }
        .navigationTitle("Edit Sets")
        .toolbar { EditButton() }
    }
}
