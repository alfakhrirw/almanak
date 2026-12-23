import AlmanakCore
import SwiftUI

struct MainView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.openWindow) private var openWindow
    /// Too little room for the four-part view switcher, so it becomes a menu instead of leaving the toolbar.
    @State private var isCompact = false

    var body: some View {
        @Bindable var model = model
        NavigationSplitView {
            Sidebar().navigationSplitViewColumnWidth(min: 220, ideal: 240, max: 320)
        } detail: {
            detail
                .frame(minWidth: 480, minHeight: 400)
                .onGeometryChange(for: Bool.self) { $0.size.width < 860 } action: { isCompact = $0 }
                .navigationTitle(title)
                .toolbar { toolbar }
                .searchable(text: $model.searchText, isPresented: $model.isSearching, prompt: "Search events")
        }
        .inspector(isPresented: $model.showsTasks) { TasksPanel().inspectorColumnWidth(min: 220, ideal: 260, max: 360) }
        .sheet(item: $model.editor) { item in
            switch item {
            case .event(let draft): EventEditor(draft: draft)
            case .task(let draft): TaskEditor(draft: draft)
            }
        }
        .confirmationDialog(
            model.pending.map { $0.isDelete ? "Delete “\($0.title)”?" : "“\($0.title)” repeats. What do you want to move?" } ?? "",
            isPresented: Binding(get: { model.pending != nil }, set: { if !$0 { model.pending = nil } }), presenting: model.pending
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
        .onOpenURL { url in
            if let day = model.dayToOpen(url) { model.show(day, as: .day) }
            else if let call = model.callToOpen(url) { model.openURL(call) }
            else if url.host() == "tasks" { model.showsTasks = true }
            else if url.host() == "new" { QuickEntryPanel.toggle() }
        }
        .alert("That didn't work", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK") {}
        } message: { Text(model.errorMessage ?? "") }
    }

    private var title: String {
        if model.mode == .day { return model.selectedDate.formatted(.dateTime.weekday(.wide).day().month(.wide).year()) }
        return model.selectedDate.formatted(.dateTime.month(.wide).year())
    }

    @ViewBuilder private var detail: some View {
        switch model.eventAccess {
        case .notAsked:
            ContentUnavailableView {
                Label("Connect your calendars", systemImage: "calendar")
            } description: {
                Text("Almanak shows the accounts already on this Mac, such as iCloud, Google and Exchange, plus tasks from Reminders. macOS will ask you to allow each one. Nothing is sent anywhere else.")
            } actions: {
                Button("Allow Access") { Task { await model.requestAccess() } }.buttonStyle(.borderedProminent)
            }
        case .denied:
            AccessHelp(title: "Calendar access is off", detail: "Turn on full access for Almanak in Privacy & Security, under Calendars. This window updates by itself.", pane: "Privacy_Calendars")
        case .allowed:
            if model.isLoading {
                ProgressView("Loading events").frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if model.searchText.nonEmpty != nil {
                SearchResults()
            } else {
                switch model.mode {
                case .day, .week: TimeGridView(days: model.visibleDays).id(model.mode)
                case .month: MonthView()
                case .agenda: AgendaView()
                }
            }
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        @Bindable var model = model
        ToolbarItemGroup(placement: .navigation) {
            Button { model.step(-1) } label: { Label("Previous", systemImage: "chevron.left") }.help("Previous (⌘[)")
            Button("Today") { model.goToToday() }.help("Go to today (⌘T)")
            Button { model.step(1) } label: { Label("Next", systemImage: "chevron.right") }.help("Next (⌘])")
        }
        ToolbarItem(placement: .principal) {
            let picker = Picker("View", selection: $model.mode) { ForEach(ViewMode.allCases) { Text($0.title).tag($0) } }
            if isCompact { picker.pickerStyle(.menu) } else { picker.pickerStyle(.segmented) }
        }
        ToolbarItemGroup(placement: .primaryAction) {
            Button { QuickEntryPanel.toggle() } label: { Label("Add", systemImage: "plus") }.help("New event or task (⌘N)")
            Toggle(isOn: $model.showsTasks) { Label("Tasks", systemImage: "checklist") }.help("Show tasks (⌥⌘T)")
            Button { openWindow(id: "availability") } label: { Label("Offer Times", systemImage: "clock") }.help("Find open times to send someone")
        }
    }
}

struct Sidebar: View {
    @Environment(AppModel.self) private var model
    @State private var namesSet = false
    @State private var setName = ""
    /// A calendar or list ID, or `saveRow`.
    @State private var selection: String?
    private static let saveRow = "save-set-button"

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            MiniMonth().padding(.horizontal, 14).padding(.vertical, 8)
            // Tab stops at the list as a whole. The arrow keys pick a row and Space uses it.
            List(selection: $selection) {
                Section {
                    Picker("Calendar set", selection: $model.activeSetID) {
                        Text("All calendars").tag(UUID?.none)
                        ForEach(model.sets) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                    .labelsHidden()
                    .selectionDisabled()
                    Button("Save Checked as Set") { nameSet() }.buttonStyle(.link).disabled(model.sources.isEmpty).tag(Self.saveRow)
                } header: { heading("Calendar set") }
                ForEach(model.accounts, id: \.self) { account in
                    Section { ForEach(model.sources(.events).filter { $0.account == account }) { row($0) } } header: { heading(account) }
                }
                if !model.sources(.tasks).isEmpty { Section { ForEach(model.sources(.tasks)) { row($0) } } header: { heading("Task lists") } }
            }
            .listStyle(.sidebar)
            .onKeyPress(keys: [.space, .return], phases: .down) { _ in
                guard let selection, !model.sources.isEmpty else { return .ignored }
                if selection == Self.saveRow { nameSet() } else { model.setVisible(selection, !model.isVisible(selection)) }
                return .handled
            }
            if model.isDemo {
                Text("Sample data. Your real calendars are not shown or changed.").font(.callout).padding(12).frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .alert("Name this set", isPresented: $namesSet) {
            // Return in the field doesn't press Save by itself.
            TextField("Name", text: $setName).onSubmit { saveSet(); namesSet = false }
            Button("Save") { saveSet() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("It will show the calendars and lists that are checked now.") }
    }

    private func heading(_ text: String) -> some View { Text(text).foregroundStyle(.quiet) }

    private func row(_ source: CalendarSource) -> some View {
        Toggle(isOn: Binding(get: { model.isVisible(source.id) }, set: { model.setVisible(source.id, $0) })) {
            HStack(spacing: 6) { CalendarDot(color: source.color); Text(source.title).lineLimit(1) }
        }
        .toggleStyle(.checkbox)
        .tag(source.id)
    }

    private func nameSet() { setName = ""; namesSet = true }

    private func saveSet() {
        if let name = setName.nonEmpty { model.addSet(named: name) }
        setName = ""
    }
}

struct MiniMonth: View {
    @Environment(AppModel.self) private var model
    @FocusState private var isFocused: Bool

    var body: some View {
        let days = model.monthGrid
        let events = model.events
        VStack(spacing: 4) {
            Text(model.selectedDate.formatted(.dateTime.month(.wide).year())).font(.headline).frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 6)
            HStack(spacing: 0) {
                ForEach(days.prefix(7), id: \.self) { Text($0.formatted(.dateTime.weekday(.narrow))).font(.caption).foregroundStyle(.quiet).accessibilityHidden(true).frame(maxWidth: .infinity) }
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 0) {
                ForEach(days, id: \.self) { day in
                    let hasEvents = events.contains { model.occurs($0, on: day) }
                    let isToday = model.calendar.isDate(day, inSameDayAs: model.now)
                    let isSelected = day == model.selectedDate
                    Button { model.show(day) } label: {
                        VStack(spacing: 1) {
                            Text(day.formatted(.dateTime.day())).font(.callout.weight(isToday ? .bold : .regular)).monospacedDigit()
                                .foregroundStyle(isToday ? .today : model.calendar.isDate(day, equalTo: model.selectedDate, toGranularity: .month) ? .primary : .quiet)
                            // Marks a day that has events.
                            Circle().fill(.secondary).frame(width: 3, height: 3).opacity(hasEvents ? 1 : 0)
                        }
                        .frame(maxWidth: .infinity, minHeight: 27)
                        .background { if isSelected { RoundedRectangle(cornerRadius: 5).fill(.quaternary) } }
                        .overlay { if isSelected, isFocused { RoundedRectangle(cornerRadius: 5).strokeBorder(Color.accentColor, lineWidth: 2) } }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(day.formatted(date: .complete, time: .omitted) + (isToday ? ", today" : "") + (hasEvents ? ", has events" : ""))
                    .accessibilityAddTraits(isSelected ? .isSelected : [])
                }
            }
            // One Tab stop for the whole month, instead of 42. The arrow keys move the selected day.
            .focusable()
            .focused($isFocused)
            .focusEffectDisabled()
            .onKeyPress(keys: [.leftArrow, .rightArrow, .upArrow, .downArrow], phases: [.down, .repeat]) { press in
                let offset = switch press.key {
                case .leftArrow: -1
                case .rightArrow: 1
                case .upArrow: -7
                default: 7
                }
                model.show(model.day(offset, after: model.selectedDate))
                return .handled
            }
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                model.show(model.selectedDate, as: .day)
                return .handled
            }
        }
    }
}
