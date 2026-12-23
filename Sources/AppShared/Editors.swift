import AlmanakCore
import SwiftUI

/// The buttons around an editor: a footer on the Mac, the navigation bar on iPhone.
private struct EditorFrame<Fields: View>: View {
    let title: String
    let saveTitle: String
    let canSave: Bool
    let size: CGSize
    let save: () -> Void
    let delete: (() -> Void)?
    @ViewBuilder let fields: Fields
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        #if os(macOS)
        VStack(spacing: 0) {
            Form { fields }.formStyle(.grouped)
            Divider()
            HStack {
                if let delete { Button("Delete", role: .destructive, action: delete).keyboardAction(delete) }
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }.keyboardShortcut(.cancelAction)
                Button(saveTitle, action: save).keyboardShortcut(.defaultAction).disabled(!canSave)
            }
            .padding(16)
        }
        .frame(width: size.width, height: size.height)
        #else
        NavigationStack {
            Form {
                fields
                if let delete { Section { Button("Delete", role: .destructive, action: delete).foregroundStyle(.problem).frame(maxWidth: .infinity) } }
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(saveTitle, action: save).disabled(!canSave) }
            }
        }
        .interactiveDismissDisabled(canSave)
        #endif
    }
}

struct EventEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: EventDraft
    @State private var asksScope = false
    @FocusState private var titleFocused: Bool

    private var isValid: Bool { draft.title.nonEmpty != nil && rangeIsValid && !draft.sourceID.isEmpty }
    private var rangeIsValid: Bool {
        draft.isAllDay ? Calendar.current.startOfDay(for: draft.end) >= Calendar.current.startOfDay(for: draft.start) : draft.end > draft.start
    }
    private var hasCustomRule: Bool { draft.existing?.isRecurring == true && draft.existing?.recurrence == nil }

    var body: some View {
        EditorFrame(
            title: draft.existing == nil ? "New Event" : "Edit Event", saveTitle: draft.existing == nil ? "Add Event" : "Save",
            canSave: isValid, size: CGSize(width: 460, height: 580),
            save: { if draft.existing?.isRecurring == true { asksScope = true } else { save(.thisEvent) } },
            delete: draft.existing.map { event in { dismiss(); model.requestDelete(event) } }
        ) {
            LabeledField(title: "Title", text: $draft.title).focused($titleFocused)
            LabeledField(title: "Location", text: $draft.location)
            Section {
                Toggle("All day", isOn: $draft.isAllDay)
                DatePicker("Starts", selection: $draft.start, displayedComponents: draft.isAllDay ? .date : [.date, .hourAndMinute])
                DatePicker("Ends", selection: $draft.end, displayedComponents: draft.isAllDay ? .date : [.date, .hourAndMinute])
                if !rangeIsValid { Text("The event must end after it starts.").foregroundStyle(.problem) }
                if hasCustomRule {
                    LabeledContent("Repeats", value: "Custom, edit it in Calendar")
                } else {
                    RepeatPicker(recurrence: $draft.recurrence, start: draft.start)
                }
                Picker("Alert", selection: $draft.alertMinutes) {
                    Text("None").tag(Int?.none)
                    ForEach(alertChoices, id: \.self) { Text(alertText($0)).tag(Int?.some($0)) }
                }
            }
            Section {
                SourcePicker(title: "Calendar", kind: .events, selection: $draft.sourceID)
                LabeledField(title: "Link", text: $draft.url, prompt: "https://").webAddressField()
                LabeledField(title: "Notes", text: $draft.notes, axis: .vertical).lineLimit(3...6)
            }
        }
        .onAppear { titleFocused = draft.existing == nil || EditorKeyboard.isPhysical }
        .onChange(of: draft.start) { old, new in draft.end = draft.end.addingTimeInterval(new.timeIntervalSince(old)) }
        .onChange(of: draft.isAllDay) { _, allDay in
            if !allDay, draft.end <= draft.start { draft.end = draft.start.addingTimeInterval(model.defaultDuration) }
        }
        .confirmationDialog("This event repeats. What do you want to change?", isPresented: $asksScope) {
            // A new rule always applies to the rest of the series.
            if draft.recurrence == draft.existing?.recurrence { Button("This Event Only") { save(.thisEvent) } }
            Button("This and Future Events") { save(.futureEvents) }
        }
    }

    private var alertChoices: [Int] {
        let common = [0, 5, 10, 15, 30, 60, 120, 1440]
        guard let current = draft.alertMinutes, !common.contains(current) else { return common }
        return (common + [current]).sorted()
    }

    private func save(_ scope: EventScope) {
        do { _ = try draft.url.webAddress() } catch { model.errorMessage = error.localizedDescription; return }
        if model.save(draft, scope: scope) { dismiss() }
    }
}

struct TaskEditor: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State var draft: TaskDraft
    @FocusState private var titleFocused: Bool

    var body: some View {
        EditorFrame(
            title: draft.existing == nil ? "New Task" : "Edit Task", saveTitle: draft.existing == nil ? "Add Task" : "Save",
            canSave: draft.title.nonEmpty != nil && !draft.sourceID.isEmpty, size: CGSize(width: 440, height: 480),
            save: { if model.save(draft) { dismiss() } },
            delete: draft.existing.map { task in { model.delete(task); dismiss() } }
        ) {
            LabeledField(title: "Title", text: $draft.title).focused($titleFocused)
            Section {
                Toggle("Due date", isOn: Binding(get: { draft.due != nil }, set: { on in
                    draft.due = on ? model.selectedDate : nil
                    if !on { draft.dueHasTime = false; draft.recurrence = nil }
                }))
                if let due = draft.due {
                    Toggle("Due time", isOn: $draft.dueHasTime)
                    DatePicker("Due", selection: Binding(get: { due }, set: { draft.due = $0 }), displayedComponents: draft.dueHasTime ? [.date, .hourAndMinute] : .date)
                    if draft.existing == nil {
                        RepeatPicker(recurrence: $draft.recurrence, start: due)
                    } else if draft.existing?.isRecurring == true {
                        LabeledContent("Repeats", value: "Edit the schedule in Reminders")
                    }
                }
                Picker("Priority", selection: $draft.priority) {
                    Text("None").tag(0)
                    Text("Low").tag(9)
                    Text("Medium").tag(5)
                    Text("High").tag(1)
                    if ![0, 1, 5, 9].contains(draft.priority) { Text("Custom (\(draft.priority))").tag(draft.priority) }
                }
            }
            Section {
                SourcePicker(title: "List", kind: .tasks, selection: $draft.sourceID)
                LabeledField(title: "Notes", text: $draft.notes, axis: .vertical).lineLimit(3...6)
            }
        }
        .onAppear { titleFocused = draft.existing == nil || EditorKeyboard.isPhysical }
    }
}

struct SourcePicker: View {
    @Environment(AppModel.self) private var model
    let title: String
    let kind: CalendarSource.Kind
    @Binding var selection: String

    var body: some View {
        Picker(title, selection: $selection) {
            if model.sources(kind, writable: true).isEmpty { Text("None available").tag(selection) }
            ForEach(model.sources(kind, writable: true)) { Text("\($0.title) (\($0.account))").tag($0.id) }
        }
    }
}

struct RepeatPicker: View {
    @Binding var recurrence: Recurrence?
    let start: Date

    /// The rule without its end date, which has its own control.
    private var rule: Binding<Recurrence?> {
        Binding(get: { recurrence.map { Recurrence($0.frequency, interval: $0.interval, weekdays: $0.weekdays) } },
                set: { recurrence = $0.map { Recurrence($0.frequency, interval: $0.interval, weekdays: $0.weekdays, until: recurrence?.until) } })
    }

    private var choices: [Recurrence] {
        let common = [Recurrence(.daily), Recurrence(.weekly, weekdays: [2, 3, 4, 5, 6]), Recurrence(.weekly), Recurrence(.weekly, interval: 2), Recurrence(.monthly), Recurrence(.yearly)]
        guard let current = rule.wrappedValue, !common.contains(current) else { return common }
        return common + [current]
    }

    var body: some View {
        Picker("Repeats", selection: rule) {
            Text("Never").tag(Recurrence?.none)
            ForEach(choices, id: \.self) { Text($0.text).tag(Recurrence?.some($0)) }
        }
        if recurrence != nil {
            Toggle("Stop repeating", isOn: Binding(get: { recurrence?.until != nil }, set: { recurrence?.until = $0 ? Calendar.current.date(byAdding: .month, value: 3, to: start) : nil }))
            if let until = recurrence?.until {
                DatePicker("Last date", selection: Binding(get: { until }, set: { recurrence?.until = $0 }), in: start..., displayedComponents: .date)
            }
        }
    }
}

private enum EditorKeyboard {
    /// On iPhone the keyboard would cover the form, so it only opens for a new item.
    #if os(macOS)
    static let isPhysical = true
    #else
    static let isPhysical = false
    #endif
}

/// A field whose label stays visible while it holds text. Mac forms do this on their own.
struct LabeledField: View {
    let title: String
    @Binding var text: String
    var prompt: String?
    var axis = Axis.horizontal

    var body: some View {
        #if os(macOS)
        TextField(title, text: $text, prompt: prompt.map { Text($0) }, axis: axis)
        #else
        if axis == .vertical {
            VStack(alignment: .leading, spacing: 6) { Text(title).accessibilityHidden(true); TextField(title, text: $text, prompt: Text(prompt ?? ""), axis: axis).accessibilityLabel(title) }
        } else {
            HStack(spacing: 16) {
                Text(title).accessibilityHidden(true)
                TextField(title, text: $text, prompt: Text(prompt ?? "").foregroundStyle(.hint)).accessibilityLabel(title).multilineTextAlignment(.trailing)
            }
        }
        #endif
    }
}

private extension View {
    @ViewBuilder func webAddressField() -> some View {
        #if os(macOS)
        self
        #else
        keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
        #endif
    }
}
