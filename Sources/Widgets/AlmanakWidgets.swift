import AlmanakCore
import SwiftUI
import WidgetKit

@main
struct AlmanakWidgets: WidgetBundle {
    var body: some Widget {
        TodayWidget()
        AgendaWidget()
        DayCardWidget()
        BusyWidget()
        MonthWidget()
        WeekWidget()
        DayLineWidget()
        CountdownWidget()
        TasksWidget()
    }
}

private let homeSizes: [WidgetFamily] = [.systemSmall, .systemMedium, .systemLarge]
#if os(iOS)
private let lockSizes: [WidgetFamily] = [.accessoryRectangular, .accessoryInline, .accessoryCircular]
#else
private let lockSizes: [WidgetFamily] = []
#endif

@MainActor private func widget(_ kind: String, _ name: LocalizedStringKey, _ description: LocalizedStringKey, sizes: [WidgetFamily] = homeSizes, @ViewBuilder view: @escaping (AlmanakEntry) -> some View) -> some WidgetConfiguration {
    AppIntentConfiguration(kind: kind, intent: LookIntent.self, provider: AlmanakProvider()) { entry in
        Styled(look: entry.look) { view(entry) }
    }
    .configurationDisplayName(name)
    .description(description)
    .supportedFamilies(sizes)
}

struct TodayWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakToday", "Today", "The date, the weather and one bead for each event.") { TodayView(entry: $0) } }
}
struct AgendaWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakAgenda", "Up Next", "Today's date and what comes next.", sizes: homeSizes + lockSizes) { AgendaView(entry: $0) } }
}
struct DayCardWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakDayCard", "Day Card", "The plan for today, and the days after it in larger sizes.") { DayCardView(entry: $0) } }
}
struct BusyWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakBusy", "Busy Days", "The month at a glance. The stronger the color, the fuller the day.") { BusyView(entry: $0) } }
}
struct MonthWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakMonth", "Month", "This month, with a mark on days that have events.") { MonthView(entry: $0) } }
}
struct WeekWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakWeek", "Week Ahead", "The next seven days as a skyline. Taller days are fuller.") { WeekView(entry: $0) } }
}
struct DayLineWidget: Widget {
    #if os(iOS)
    private let sizes = homeSizes + [.accessoryRectangular]
    #else
    private let sizes = homeSizes
    #endif
    var body: some WidgetConfiguration { widget("AlmanakDayLine", "Day Line", "Your day as a line, and how long you are free.", sizes: sizes) { DayLineView(entry: $0) } }
}
struct CountdownWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakCountdown", "Countdown", "The time left until your next event.") { CountdownView(entry: $0) } }
}
struct TasksWidget: Widget {
    var body: some WidgetConfiguration { widget("AlmanakTasks", "Tasks", "Open tasks by due date. Check them off here.") { TasksView(entry: $0) } }
}
