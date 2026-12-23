import AlmanakCore
import BackgroundTasks
import SwiftUI

@main
struct PhoneApp: App {
    @State private var model = AppModel.shared
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView().environment(model)
                #if DEBUG
                // For the tests' pictures. The app itself follows the phone.
                .preferredColorScheme(CommandLine.arguments.contains("--dark") ? .dark : nil)
                #endif
        }
            .onChange(of: phase) { _, phase in
                if phase == .active { model.refresh() }
                if phase == .background { Self.planNewsCheck() }
            }
            .backgroundTask(.appRefresh(Self.newsCheck)) {
                await Self.planNewsCheck()
                await AppModel.shared.lookForNews()
            }
    }

    private static let newsCheck = "id.almanak.phone.news"

    /// Looks for new invitations while the app is closed. iOS decides when, from how often the app is used.
    private static func planNewsCheck() {
        let request = BGAppRefreshTaskRequest(identifier: newsCheck)
        request.earliestBeginDate = Date(timeIntervalSinceNow: 15 * 60)
        // Fails where the system or the user has turned background refresh off. The widgets then keep their own schedule.
        try? BGTaskScheduler.shared.submit(request)
    }
}

private enum Screen: Hashable { case calendar, tasks, offer, settings, search }

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab = Screen.calendar
    @State private var addsEntry = false
    @Environment(\.horizontalSizeClass) private var width

    /// A full-size iPad window. A narrow one works like the phone.
    private var isWide: Bool { UIDevice.current.userInterfaceIdiom == .pad && width == .regular }

    var body: some View {
        @Bindable var model = model
        Group { if isWide { PadView(addsEntry: $addsEntry) } else { tabs } }
        .onChange(of: width, initial: true) {
            // The tabs have an agenda and a day view. The month is always one tap away above them.
            // On iPad the width is not known at first, and the chosen view must survive that.
            let usesTabs = UIDevice.current.userInterfaceIdiom != .pad || width == .compact
            if usesTabs, ![.agenda, .day].contains(model.mode) { model.mode = .agenda }
        }
        .tint(.link)
        .sheet(isPresented: $addsEntry) { EntrySheet().tint(.link) }
        .sheet(item: $model.editor) { item in
            switch item {
            case .event(let draft): EventEditor(draft: draft).tint(.link)
            case .task(let draft): TaskEditor(draft: draft).tint(.link)
            }
        }
        .confirmationDialog(
            model.pending.map { $0.isDelete ? "Delete “\($0.title)”?" : "“\($0.title)” repeats. What do you want to move?" } ?? "",
            isPresented: Binding(get: { model.pending != nil }, set: { if !$0 { model.pending = nil } }), titleVisibility: .visible, presenting: model.pending
        ) { change in
            let role: ButtonRole? = change.isDelete ? .destructive : nil
            if change.isRecurring {
                Button("This Event Only", role: role) { change.apply(.thisEvent) }
                Button("This and Future Events", role: role) { change.apply(.futureEvents) }
            } else {
                Button("Delete Event", role: role) { change.apply(.thisEvent) }
            }
        } message: { change in
            if change.isDelete { Text("Invited people may be told, and this can't be undone.") }
        }
        .alert("That didn't work", isPresented: Binding(get: { model.errorMessage != nil && !addsEntry }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(model.errorMessage ?? "") }
        .onOpenURL { url in
            if let day = model.dayToOpen(url) { model.show(day); tab = .calendar }
            else if let call = model.callToOpen(url) { model.openURL(call) }
            else if url.host() == "tasks" { tab = .tasks; model.showsTasks = true }
            else if url.host() == "new" { tab = .calendar; model.editor = nil; addsEntry = true }
        }
    }

    private var tabs: some View {
        TabView(selection: $tab) {
            Tab("Calendar", systemImage: "calendar", value: Screen.calendar) { CalendarScreen(addsEntry: $addsEntry) }
            Tab("Tasks", systemImage: "checklist", value: Screen.tasks) { TasksScreen() }
            Tab("Offer Times", systemImage: "clock", value: Screen.offer) { AvailabilityView() }
            Tab("Settings", systemImage: "gearshape", value: Screen.settings) { SettingsScreen() }
            Tab("Search", systemImage: "magnifyingglass", value: Screen.search, role: .search) { SearchScreen() }
        }
    }
}

/// Typing one line to add an event or a task.
struct EntrySheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @FocusState private var isFocused: Bool

    var body: some View {
        let entry = model.parse(text)
        let canAdd = entry.title.nonEmpty != nil
        NavigationStack {
            VStack(alignment: .leading, spacing: 16) {
                TextField("New event or task", text: $text, prompt: Text("Makan siang dengan Sam besok jam 1").foregroundStyle(.hint))
                    .accessibilityLabel("New event or task")
                    .font(.title3).focused($isFocused)
                    .submitLabel(.done)
                    .onSubmit { add(model.parse(text)) }
                Divider()
                if canAdd { EntryPreview(entry: entry) } else {
                    Text("Type in English or Indonesian. Start with “todo” or “ingatkan” for a task, and use /name to pick a calendar.").foregroundStyle(.quiet)
                }
                if let error = model.errorMessage { Text(error).foregroundStyle(.problem) }
                Spacer(minLength: 0)
                if canAdd {
                    Button("Edit Details") {
                        let item = model.editorItem(entry)
                        dismiss()
                        // The editor is a second sheet, so it waits for this one to leave.
                        Task { try? await Task.sleep(for: .milliseconds(500)); model.editor = item }
                    }
                    .buttonStyle(.bordered).controlSize(.large)
                }
            }
            .padding(20)
            .navigationTitle(entry.kind == .event ? "New Event" : "New Task")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button("Add") { add(entry) }.disabled(!canAdd) }
            }
        }
        .presentationDetents([.height(340), .large])
        // Typed text is only thrown away by Cancel.
        .interactiveDismissDisabled(canAdd)
        .onAppear { model.errorMessage = nil; isFocused = true }
    }

    private func add(_ entry: ParsedEntry) {
        if entry.title.nonEmpty != nil, model.add(entry) { dismiss() }
    }
}

/// The system blue is too faint for text on white and under white text, so buttons use these two.
extension ShapeStyle where Self == Color {
    static var link: Color { Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.36, green: 0.66, blue: 1, alpha: 1) : UIColor(red: 0, green: 0.36, blue: 0.8, alpha: 1) }) }
    /// Behind white text, in light and dark.
    static var action: Color { Color(red: 0, green: 0.38, blue: 0.84) }
}

@MainActor var deviceName: String { UIDevice.current.userInterfaceIdiom == .pad ? "iPad" : "iPhone" }

private struct SheetClose: ViewModifier {
    @Environment(\.dismiss) private var dismiss
    let isSheet: Bool

    func body(content: Content) -> some View {
        content.toolbar { if isSheet { ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } } } }
    }
}

extension View {
    /// A Close button for a screen that is a tab on the phone and a sheet on the iPad.
    func sheetClose(_ isSheet: Bool) -> some View { modifier(SheetClose(isSheet: isSheet)) }
}
