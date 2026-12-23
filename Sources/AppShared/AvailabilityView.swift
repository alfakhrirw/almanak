import AlmanakCore
import SwiftUI

/// Finds open times and turns the chosen ones into a message to send.
struct AvailabilityView: View {
    @Environment(AppModel.self) private var model
    @State private var subject = ""
    @State private var minutes = 60
    @State private var firstDay = Calendar.current.startOfDay(for: Date())
    @State private var days = 5
    @State private var startHour = 9
    @State private var endHour = 17
    @State private var includeWeekends = false
    @State private var indonesian = Locale.preferredLanguages.first?.hasPrefix("id") ?? false
    @State private var slots: [DateInterval]?
    @State private var chosen: Set<DateInterval> = []
    @State private var copied = false
    #if os(macOS)
    @State private var selection: DateInterval?
    #else
    var isSheet = false
    @State private var showsOptions = false
    #endif

    private struct Query: Equatable {
        let minutes, days, startHour, endHour: Int
        let firstDay, minute: Date
        let weekends: Bool
        let events: [CalendarEvent]
    }

    private var query: Query {
        Query(minutes: minutes, days: days, startHour: startHour, endHour: endHour, firstDay: firstDay,
              minute: model.calendar.dateInterval(of: .minute, for: model.now)!.start, weekends: includeWeekends, events: model.events)
    }

    private var message: String {
        Availability.message(for: chosen.sorted { $0.start < $1.start }, title: subject, calendar: model.calendar, indonesian: indonesian)
    }

    var body: some View {
        layout
        .task(id: query) {
            let query = query
            let busy = await model.busy(from: query.firstDay, days: query.days)
            guard !Task.isCancelled else { return }
            let finder = Availability(calendar: model.calendar, startHour: query.startHour, endHour: query.endHour, includeWeekends: query.weekends)
            let found = finder.slots(from: query.firstDay, days: query.days, duration: Double(query.minutes) * 60, busy: busy, now: model.now)
            slots = found
            chosen.formIntersection(found)
        }
        .onChange(of: message) { copied = false }
    }

    #if os(macOS)
    private var layout: some View {
        HSplitView {
            Form { options }
                .formStyle(.grouped)
                .frame(minWidth: 280, idealWidth: 300, maxWidth: 340)

            VStack(spacing: 0) {
                times
                Divider()
                VStack(alignment: .leading, spacing: 10) {
                    if chosen.isEmpty {
                        Text("Check the times you want to offer. The message appears here.").foregroundStyle(.quiet)
                    } else {
                        ScrollView { Text(message).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }
                    }
                    Spacer(minLength: 0)
                    HStack {
                        if copied { Text("Copied").foregroundStyle(.quiet) }
                        Spacer()
                        Button("Copy Message") { copied = model.copy(message) }
                            .keyboardShortcut(.defaultAction).disabled(chosen.isEmpty)
                    }
                }
                .padding(16)
                .frame(height: 210)
            }
            .frame(minWidth: 360, maxWidth: .infinity)
        }
        .frame(minWidth: 680, minHeight: 520)
    }
    #else
    private var layout: some View {
        NavigationStack {
            times
                .navigationTitle("Offer Times")
                .sheetClose(isSheet)
                .toolbar {
                    ToolbarItem(placement: .primaryAction) { Button("Options") { showsOptions = true } }
                }
                .safeAreaInset(edge: .bottom) { if !chosen.isEmpty { sendBar } }
                .sheet(isPresented: $showsOptions) {
                    NavigationStack {
                        Form { options }
                            .navigationTitle("Options").navigationBarTitleDisplayMode(.inline)
                            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { showsOptions = false } } }
                    }
                }
        }
    }

    private var sendBar: some View {
        HStack(spacing: 12) {
            Text(chosen.count == 1 ? "1 time chosen" : "\(chosen.count) times chosen").monospacedDigit()
            Spacer()
            Button(copied ? "Copied" : "Copy") { copied = model.copy(message) }.buttonStyle(.bordered)
            ShareLink("Send", item: message).buttonStyle(.borderedProminent).tint(.action)
        }
        .controlSize(.large)
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(.bar)
    }
    #endif

    @ViewBuilder private var options: some View {
        LabeledField(title: "Meeting about", text: $subject, prompt: "Optional")
        Picker("Length", selection: $minutes) { ForEach([15, 30, 45, 60, 90, 120], id: \.self) { Text("\($0) min").tag($0) } }
        DatePicker("From", selection: $firstDay, in: model.calendar.startOfDay(for: model.now)..., displayedComponents: .date)
        Stepper("Look ahead: \(days) \(days == 1 ? "day" : "days")", value: $days, in: 1...30)
        Picker("Earliest", selection: $startHour) { ForEach(0..<24, id: \.self) { Text(hour($0)).tag($0) } }
        Picker("Latest", selection: $endHour) { ForEach(1...24, id: \.self) { Text(hour($0)).tag($0) } }
        Toggle("Include weekends", isOn: $includeWeekends)
        Picker("Message in", selection: $indonesian) { Text("English").tag(false); Text("Indonesian").tag(true) }
    }

    @ViewBuilder private var times: some View {
        if model.eventAccess != .allowed {
            #if os(macOS)
            AccessHelp(title: "Calendar access is off", detail: "Almanak needs your calendars to know when you are busy.", pane: "Privacy_Calendars")
            #else
            AccessNeeded(title: "Calendar access is off", detail: "Offer Times reads your calendars to find free time. Turn on full access to Calendars for Almanak in Settings.")
            #endif
        } else if let slots {
            if slots.isEmpty {
                ContentUnavailableView("No open times", systemImage: "clock", description: Text(endHour <= startHour ? "The latest hour must be after the earliest hour." : "Try a shorter length, more days or wider hours.").foregroundStyle(.quiet))
            } else {
                let groups = Dictionary(grouping: slots) { model.calendar.startOfDay(for: $0.start) }
                #if os(macOS)
                List(selection: $selection) { rows(groups) }
                    // Return is left for Copy Message.
                    .onKeyPress(.space) {
                        guard let selection, slots.contains(selection) else { return .ignored }
                        chosen.formSymmetricDifference([selection])
                        return .handled
                    }
                #else
                List { rows(groups) }.listStyle(.plain)
                #endif
            }
        } else {
            ProgressView("Checking your calendars").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func rows(_ groups: [Date: [DateInterval]]) -> some View {
        ForEach(groups.keys.sorted(), id: \.self) { day in
            Section {
                ForEach(groups[day]!, id: \.self) { slot in
                    let label = "\(slot.start.timeText) to \(slot.end.timeText)"
                    #if os(macOS)
                    Toggle(label, isOn: Binding(get: { chosen.contains(slot) }, set: { _ in chosen.formSymmetricDifference([slot]) })).monospacedDigit().tag(slot)
                    #else
                    Button { chosen.formSymmetricDifference([slot]) } label: {
                        HStack {
                            Text(label).monospacedDigit().foregroundStyle(Color.primary)
                            Spacer()
                            Image(systemName: chosen.contains(slot) ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(chosen.contains(slot) ? AnyShapeStyle(.tint) : AnyShapeStyle(.quiet))
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(chosen.contains(slot) ? .isSelected : [])
                    #endif
                }
            } header: {
                Text(day.formatted(.dateTime.weekday(.wide).day().month(.wide))).foregroundStyle(.quiet)
            }
        }
    }

    private func hour(_ hour: Int) -> String {
        hour == 24 ? "Midnight" : model.calendar.date(bySettingHour: hour, minute: 0, second: 0, of: firstDay)!.timeText
    }
}
