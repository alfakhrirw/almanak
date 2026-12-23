import SwiftUI

/// The full-size iPad window: the month and the calendars at the side, one of four views, and the tasks when asked for.
struct PadView: View {
    @Environment(AppModel.self) private var model
    @Binding var addsEntry: Bool
    @State private var openEvent: CalendarEvent?
    @State private var showsOffer = false
    @State private var showsSettings = false
    /// Too little room in the bar for the view switcher, so it gets a row of its own.
    @State private var isTight = false
    @State private var columns = NavigationSplitViewVisibility.automatic

    var body: some View {
        @Bindable var model = model
        NavigationSplitView(columnVisibility: $columns) {
            PadSidebar(showsSettings: $showsSettings).navigationSplitViewColumnWidth(min: 280, ideal: 320, max: 360)
        } detail: {
            NavigationStack {
                HStack(spacing: 0) {
                    VStack(spacing: 0) {
                        heading
                        CalendarAccess { detail }.frame(maxWidth: .infinity, maxHeight: .infinity)
                    }
                    // Not an inspector: the system opens that by itself when the sidebar's column changes.
                    if model.showsTasks {
                        Divider()
                        VStack(alignment: .leading, spacing: 0) {
                            Text("Tasks").font(.headline).accessibilityAddTraits(.isHeader).padding(.horizontal, 16).padding(.vertical, 12)
                            TasksList()
                        }
                        .frame(width: 300)
                    }
                }
                    .onGeometryChange(for: Bool.self) { $0.size.width < Self.roomForSwitcher } action: { isTight = $0 }
                    .navigationTitle(title).navigationBarTitleDisplayMode(.inline).toolbar(removing: isTight || model.isSearching ? .title : nil)
                    .toolbar { toolbar }
                    .searchable(text: $model.searchText, isPresented: $model.isSearching, prompt: "Search events")
                    .modifier(SearchButton())
            }
        }
        // Held upright, the sidebar would squeeze the days until event names are cut to a few letters.
        .onGeometryChange(for: Bool.self) { $0.size.width < $0.size.height } action: { columns = $0 ? .detailOnly : .all }
        .sheet(item: $openEvent) { EventSheet(event: $0) }
        .sheet(isPresented: $showsOffer) { AvailabilityView(isSheet: true).tint(.link) }
        .sheet(isPresented: $showsSettings) { SettingsScreen(isSheet: true).tint(.link) }
    }

    /// Without the search field in the bar, the switcher fits in most windows.
    private static var roomForSwitcher: CGFloat { if #available(iOS 26, *) { 800 } else { 900 } }

    private var title: String {
        model.mode == .day ? model.selectedDate.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated).year()) : model.selectedDate.formatted(.dateTime.month(.wide).year())
    }

    @ViewBuilder private var detail: some View {
        if model.isLoading {
            ProgressView("Loading events").frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if model.searchText.nonEmpty != nil {
            SearchList(openEvent: $openEvent)
        } else {
            switch model.mode {
            case .day, .week: DayGrid(days: model.visibleDays, openEvent: $openEvent).id(model.visibleDays)
            case .month: PadMonth(openEvent: $openEvent)
            case .agenda: AgendaList(openEvent: $openEvent)
            }
        }
    }

    /// What the bar and a hidden sidebar leave out: the month's name and, in a narrow window, the switcher.
    @ViewBuilder private var heading: some View {
        if !model.isSearching, isTight || columns == .detailOnly {
            HStack(spacing: 16) {
                if columns == .detailOnly { Text(title).font(.title2.weight(.semibold)).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader) }
                if isTight { switcher } else { Spacer(minLength: 0) }
            }
            .padding(.horizontal, 16).padding(.vertical, 8)
        }
    }

    private var switcher: some View {
        @Bindable var model = model
        return Picker("View", selection: $model.mode) { ForEach(ViewMode.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .topBarLeading) {
            Button { model.step(-1) } label: { Label("Previous", systemImage: "chevron.left") }.keyboardShortcut("[")
            Button("Today") { model.goToToday() }.keyboardShortcut("t")
            Button { model.step(1) } label: { Label("Next", systemImage: "chevron.right") }.keyboardShortcut("]")
        }
        // The search field needs the room, and its results are the same in every view.
        if !isTight, !model.isSearching { ToolbarItem(placement: .principal) { switcher.frame(width: 300) } }
        ToolbarItemGroup(placement: .topBarTrailing) {
            Button { addsEntry = true } label: { Label("Add", systemImage: "plus") }.keyboardShortcut("n").disabled(model.eventAccess != .allowed && model.taskAccess != .allowed)
            Button { model.showsTasks.toggle() } label: { Label(model.showsTasks ? "Hide Tasks" : "Show Tasks", systemImage: "checklist") }.keyboardShortcut("t", modifiers: [.command, .option])
            Button { showsOffer = true } label: { Label("Offer Times", systemImage: "clock") }.keyboardShortcut("o", modifiers: [.command, .shift])
        }
    }
}

private struct PadSidebar: View {
    @Environment(AppModel.self) private var model
    @Binding var showsSettings: Bool

    var body: some View {
        @Bindable var model = model
        List {
            Section {
                DayPicker(showsMonth: .constant(true), canFold: false).listRowInsets(EdgeInsets()).listRowBackground(Color.clear)
            } header: {
                // The day and agenda titles don't always name the month shown here.
                Text(model.selectedDate.formatted(.dateTime.month(.wide).year())).font(.headline).foregroundStyle(Color.primary)
            }
            if model.isDemo { Section { Text("Sample data. Your real calendars are not shown or changed.").font(.callout) } }
            if !model.sources.isEmpty {
                Section {
                    Picker("Calendar set", selection: $model.activeSetID) {
                        Text("All calendars").tag(UUID?.none)
                        ForEach(model.sets) { Text($0.name).tag(UUID?.some($0.id)) }
                    }
                }
                ForEach(model.accounts, id: \.self) { account in
                    Section { ForEach(model.sources(.events).filter { $0.account == account }) { SourceToggle(source: $0) } } header: { heading(account) }
                }
                if !model.sources(.tasks).isEmpty { Section { ForEach(model.sources(.tasks)) { SourceToggle(source: $0) } } header: { heading("Task lists") } }
            }
        }
        .listStyle(.sidebar)
        .navigationTitle("Almanak").navigationBarTitleDisplayMode(.inline)
        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button { showsSettings = true } label: { Label("Settings", systemImage: "gearshape") }.keyboardShortcut(",") } }
    }

    private func heading(_ text: String) -> some View { Text(text).foregroundStyle(.quiet) }
}

/// Search is a button until it is used, which leaves the bar to the view switcher.
private struct SearchButton: ViewModifier {
    func body(content: Content) -> some View {
        if #available(iOS 26, *) { content.searchToolbarBehavior(.minimize) } else { content }
    }
}
