import AlmanakCore
import SwiftUI

/// Filled with the calendar color at low strength, so primary text stays readable in light and dark.
struct EventButtonStyle: ButtonStyle {
    let color: Color
    var filled = true
    @State private var hovering = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                RoundedRectangle(cornerRadius: 4).fill(Color(nsColor: .textBackgroundColor)).opacity(filled ? 1 : 0)
                RoundedRectangle(cornerRadius: 4).fill(color.opacity((filled ? 0.24 : 0) + (configuration.isPressed ? 0.2 : hovering ? 0.1 : 0)))
            }
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
    }
}

struct EventDetails: View {
    @Environment(AppModel.self) private var model
    let event: CalendarEvent

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(event.title).font(.title3.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                Text(timeRange(event)).monospacedDigit()
                if event.isRecurring { Text(event.recurrence?.text ?? "Repeats on a custom schedule").foregroundStyle(.quiet) }
                if let minutes = event.alertMinutes { Text("Alert: \(alertText(minutes))").foregroundStyle(.quiet) }
                HStack(spacing: 6) {
                    CalendarDot(color: model.color(event.sourceID))
                    Text(model.source(event.sourceID)?.title ?? "Unknown calendar")
                }
                if event.isDeclined { Text("You declined this invitation").foregroundStyle(.quiet) }
            }
            if let location = event.location {
                Button(location) { openMap(location) }.buttonStyle(.link).multilineTextAlignment(.leading).keyboardShortcut("l").help("Show in Maps (⌘L)")
            }
            if let link = event.link {
                Button("Join \(link.service)") { model.join(event) }.buttonStyle(.borderedProminent).keyboardShortcut("j").help("Join (⌘J)")
            } else if let url = event.url {
                Button(url.absoluteString) { model.openURL(url) }.buttonStyle(.link).lineLimit(1).keyboardShortcut("j").help("Open link (⌘J)")
            }
            if !event.attendees.isEmpty {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Invited").font(.subheadline.weight(.semibold))
                    ForEach(event.attendees.prefix(8), id: \.self) { Text($0).lineLimit(1) }
                    if event.attendees.count > 8 { Text("and \(event.attendees.count - 8) more").foregroundStyle(.quiet) }
                }
            }
            if let notes = event.notes {
                ScrollView { Text(notes).textSelection(.enabled).frame(maxWidth: .infinity, alignment: .leading) }.frame(maxHeight: 140)
            }
            Divider()
            if event.canEdit {
                HStack {
                    Button("Delete", role: .destructive) { close(); model.requestDelete(event) }.keyboardShortcut(KeyEquivalent("\u{7f}")).help("Delete (⌘⌫)")
                    Spacer()
                    Button("Edit") { close(); model.editor = .event(EventDraft(event)) }.keyboardShortcut(.defaultAction)
                }
            } else {
                Text("This calendar or its organizer doesn't allow changes.").font(.callout).foregroundStyle(.quiet)
            }
        }
        .padding(16)
        .frame(width: 300, alignment: .leading)
    }

    private func close() { model.openEventKey = nil }

    private func openMap(_ place: String) {
        var parts = URLComponents(string: "https://maps.apple.com/")!
        parts.queryItems = [URLQueryItem(name: "q", value: place)]
        parts.url.map(model.openURL)
    }
}

extension View {
    /// Reachable with Tab and usable with Return or Space, even when the Mac's Keyboard navigation setting is off.
    /// `onFocus` runs only when a key press moved the focus here, not on a click.
    func keyboardAction(isEnabled: Bool = true, onFocus: @escaping () -> Void = {}, _ action: @escaping () -> Void) -> some View {
        modifier(KeyboardAction(isEnabled: isEnabled, onFocus: onFocus, action: action))
    }

    /// Opens the event's details. `key` is unique per place the event is drawn.
    func eventPopover(_ event: CalendarEvent, key: String, model: AppModel) -> some View {
        popover(isPresented: Binding(get: { model.openEventKey == key }, set: { if !$0, model.openEventKey == key { model.openEventKey = nil } }), arrowEdge: .trailing) {
            EventDetails(event: event).environment(model)
        }
    }
}

private struct KeyboardAction: ViewModifier {
    let isEnabled: Bool
    let onFocus: () -> Void
    let action: () -> Void
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content
            .focusable(isEnabled)
            .focused($isFocused)
            // The system ring is clipped by the scrolling grid, so the ring is drawn inside the edge.
            .focusEffectDisabled()
            .overlay { if isFocused { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.accentColor, lineWidth: 2) } }
            .onChange(of: isFocused) { _, focused in if focused, NSApp.currentEvent?.type == .keyDown { onFocus() } }
            .onKeyPress(keys: [.return, .space], phases: .down) { _ in
                guard isEnabled else { return .ignored }
                action()
                return .handled
            }
    }
}

struct TaskCheckbox: View {
    @Environment(AppModel.self) private var model
    @Environment(\.backgroundProminence) private var prominence
    let task: TaskItem
    var onFocus: () -> Void = {}

    var body: some View {
        Button { model.toggle(task) } label: {
            Image(systemName: task.isCompleted ? "checkmark.circle.fill" : "circle")
                .foregroundStyle(prominence == .increased ? .white : model.color(task.sourceID))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .keyboardAction(isEnabled: task.canEdit, onFocus: onFocus) { model.toggle(task) }
        .disabled(!task.canEdit)
        .accessibilityLabel(task.isCompleted ? "Mark \(task.title) as not done" : "Mark \(task.title) as done")
    }
}

extension NSView {
    func firstDescendant<T: NSView>(_ type: T.Type, where matches: (T) -> Bool = { _ in true }) -> T? {
        for view in subviews {
            if let match = view as? T, matches(match) { return match }
            if let match = view.firstDescendant(type, where: matches) { return match }
        }
        return nil
    }
}
