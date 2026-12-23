import AlmanakCore
import SwiftUI

/// Shows how the typed text was understood, before it is added.
struct EntryPreview: View {
    @Environment(AppModel.self) private var model
    let entry: ParsedEntry

    var body: some View {
        let item = model.editorItem(entry)
        let sourceID: String = switch item {
        case .event(let draft): draft.sourceID
        case .task(let draft): draft.sourceID
        }
        var details = [when(entry)]
        if let location = entry.location { details.append(location) }
        if let recurrence = entry.recurrence { details.append(recurrence.text) }
        if let alert = entry.alertMinutes { details.append("Alert \(alertText(alert).lowercased())") }
        return VStack(alignment: .leading, spacing: 4) {
            Text(entry.title).font(.headline).lineLimit(1)
            Text(details.joined(separator: ", ")).monospacedDigit().lineLimit(2)
            HStack(spacing: 6) {
                CalendarDot(color: model.color(sourceID))
                Text(model.source(sourceID)?.title ?? "No calendar available").foregroundStyle(.quiet)
                if let hint = entry.calendarHint, model.hintedSource(entry) == nil {
                    Text("Nothing starts with “\(hint)”, so the default is used.").foregroundStyle(.quiet)
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func when(_ entry: ParsedEntry) -> String {
        guard let start = entry.start else { return "No due date" }
        let day = start.formatted(.dateTime.weekday(.wide).day().month(.wide))
        if entry.kind == .task { return entry.isAllDay ? "Due \(day)" : "Due \(day), \(start.timeText)" }
        return timeRange(CalendarEvent(eventID: "", sourceID: "", title: "", start: start, end: entry.end ?? start, isAllDay: entry.isAllDay))
    }
}
