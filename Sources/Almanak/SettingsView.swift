import AlmanakCore
import ServiceManagement
import SwiftUI

struct SettingsView: View {
    var body: some View {
        TabView {
            GeneralSettings().tabItem { Label("General", systemImage: "gearshape") }
            SetSettings().tabItem { Label("Calendar Sets", systemImage: "square.stack") }
        }
        .frame(width: 480, height: 500)
    }
}

private struct GeneralSettings: View {
    @Environment(AppModel.self) private var model
    @AppStorage(Keys.defaultEvents, store: AppModel.shared.defaults) private var defaultEvents = ""
    @AppStorage(Keys.defaultTasks, store: AppModel.shared.defaults) private var defaultTasks = ""
    @AppStorage(Keys.duration, store: AppModel.shared.defaults) private var duration = 60
    @AppStorage(Keys.dayFirst, store: AppModel.shared.defaults) private var dayFirst = true
    @AppStorage(Keys.menuTitle, store: AppModel.shared.defaults) private var showsNext = true
    @AppStorage(Keys.shortcuts, store: AppModel.shared.defaults) private var shortcuts = true
    @AppStorage(Keys.secondZone, store: AppModel.shared.defaults) private var secondZone = ""
    @State private var opensAtLogin = SMAppService.mainApp.status == .enabled
    @State private var loginError: String?
    @State private var shortcutsFailed = false

    var body: some View {
        Form {
            Section("New items") {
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
            }
            Section("Day and week views") {
                Picker("Second time zone", selection: $secondZone) {
                    Text("None").tag("")
                    ForEach(TimeZone.knownTimeZoneIdentifiers, id: \.self) { Text($0.replacingOccurrences(of: "_", with: " ")).tag($0) }
                }
            }
            Section("System") {
                Toggle("Show the next event in the menu bar", isOn: $showsNext)
                Toggle("Global shortcuts", isOn: $shortcuts)
                Text("⌃⌥N adds an event or task and ⌃⌥J joins the next call, from any app.").font(.callout).foregroundStyle(.quiet)
                if shortcutsFailed { Text("Another app already uses one of these shortcuts.").foregroundStyle(.problem) }
                Toggle("Open at login", isOn: $opensAtLogin)
                if let loginError { Text(loginError).foregroundStyle(.problem) }
            }
            Section("Weather in widgets") { WeatherSettings() }
        }
        .formStyle(.grouped)
        .onChange(of: shortcuts) { shortcutsFailed = !AppDelegate.updateHotKeys() }
        .onChange(of: opensAtLogin) { _, on in
            guard on != (SMAppService.mainApp.status == .enabled) else { return }
            do {
                if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
                loginError = nil
            } catch {
                loginError = "Could not change this: \(error.localizedDescription)"
                opensAtLogin = SMAppService.mainApp.status == .enabled
            }
        }
    }
}

private struct SetSettings: View {
    @Environment(AppModel.self) private var model
    @State private var selection: UUID?

    var body: some View {
        @Bindable var model = model
        if model.sets.isEmpty {
            ContentUnavailableView {
                Label("No calendar sets", systemImage: "square.stack")
            } description: {
                Text("A set shows a group of calendars and task lists together, such as work or family.")
            } actions: {
                Button("Create a Set from Checked Calendars") { model.addSet(named: "New set"); selection = model.sets.last?.id }
            }
        } else {
            VStack(spacing: 0) {
                Form {
                    Picker("Set", selection: Binding(get: { selection ?? model.sets[0].id }, set: { selection = $0 })) {
                        ForEach(model.sets) { Text($0.name).tag($0.id) }
                    }
                    if let index = model.sets.firstIndex(where: { $0.id == selection ?? model.sets[0].id }) {
                        TextField("Name", text: $model.sets[index].name)
                        Section("Shown in this set") {
                            ForEach(model.sources) { source in
                                Toggle(isOn: Binding(get: { model.sets[index].sourceIDs.contains(source.id) }, set: { on in
                                    if on { model.sets[index].sourceIDs.insert(source.id) } else { model.sets[index].sourceIDs.remove(source.id) }
                                })) {
                                    HStack { CalendarDot(color: source.color); Text(source.title); Text(source.kind == .tasks ? "Tasks" : source.account).foregroundStyle(.quiet) }
                                }
                            }
                        }
                    }
                }
                .formStyle(.grouped)
                Divider()
                HStack {
                    Button("Delete Set", role: .destructive) {
                        let id = selection ?? model.sets[0].id
                        selection = nil
                        if model.activeSetID == id { model.activeSetID = nil }
                        model.sets.removeAll { $0.id == id }
                    }
                    Spacer()
                    Button("New Set") { model.addSet(named: "New set"); selection = model.sets.last?.id }
                }
                .padding(12)
            }
        }
    }
}
