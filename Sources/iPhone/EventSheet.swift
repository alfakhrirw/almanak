import AlmanakCore
import SwiftUI

struct EventSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let event: CalendarEvent

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text(event.title).font(.title2.weight(.semibold))
                        Text(timeRange(event)).monospacedDigit()
                        if event.isRecurring { Text(event.recurrence?.text ?? "Repeats on a custom schedule").foregroundStyle(.quiet) }
                        if let minutes = event.alertMinutes { Text("Alert: \(alertText(minutes))").foregroundStyle(.quiet) }
                        HStack(spacing: 6) {
                            CalendarDot(color: model.color(event.sourceID))
                            Text(model.source(event.sourceID)?.title ?? "Unknown calendar")
                        }
                        if event.isDeclined { Text("You declined this invitation").foregroundStyle(.quiet) }
                    }
                    if let link = event.link {
                        Button("Join \(link.service)") { model.join(event) }
                    } else if let url = event.url {
                        Button(url.absoluteString) { model.openURL(url) }.lineLimit(1)
                    }
                    if let location = event.location {
                        Button { openMap(location) } label: { LabeledContent(location) { Text("Open in Maps").foregroundStyle(.quiet) } }
                    }
                }
                if !event.attendees.isEmpty {
                    Section { ForEach(event.attendees, id: \.self) { Text($0) } } header: { Text("Invited").foregroundStyle(.quiet) }
                }
                if let notes = event.notes { Section { Text(notes).textSelection(.enabled) } header: { Text("Notes").foregroundStyle(.quiet) } }
                Section {
                    if event.canEdit {
                        Button("Delete Event", role: .destructive) { after { model.requestDelete(event) } }.foregroundStyle(.problem)
                    } else {
                        Text("This calendar or its organizer doesn't allow changes.").foregroundStyle(.quiet)
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
                if event.canEdit { ToolbarItem(placement: .primaryAction) { Button("Edit") { after { model.editor = .event(EventDraft(event)) } } } }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationBackground(Color(uiColor: .systemGroupedBackground))
    }

    /// The next sheet or question can only appear once this one has left.
    private func after(_ action: @escaping @MainActor () -> Void) {
        dismiss()
        Task { try? await Task.sleep(for: .milliseconds(500)); action() }
    }

    private func openMap(_ place: String) {
        var parts = URLComponents(string: "https://maps.apple.com/")!
        parts.queryItems = [URLQueryItem(name: "q", value: place)]
        parts.url.map(model.openURL)
    }
}
