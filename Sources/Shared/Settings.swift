import AlmanakCore
import Foundation

enum Keys {
    static let mode = "viewMode", hidden = "hiddenSources", sets = "calendarSets", activeSet = "activeSet"
    static let defaultEvents = "defaultEventCalendar", defaultTasks = "defaultTaskList", duration = "defaultDuration"
    static let dayFirst = "dayFirst", menuTitle = "menuBarShowsNext", shortcuts = "globalShortcuts", secondZone = "secondTimeZone"
    static let weatherPlace = "weatherPlace", weather = "weatherForecast", widgetMark = "widgetMark"
}

extension UserDefaults {
    /// The app's settings. The widgets read the checked calendars and the chosen set from here.
    static let almanak: UserDefaults = {
        #if os(iOS)
        // Without the shared group, which signing may leave out, iOS would not keep what is saved under its name.
        guard let group = Bundle.main.object(forInfoDictionaryKey: "AlmanakGroup") as? String,
              FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group) != nil else { return .standard }
        return UserDefaults(suiteName: group) ?? .standard
        #else
        // The widget is a separate, sandboxed process that may only read the app's settings.
        return Bundle.main.bundleIdentifier == "id.almanak.mac" ? .standard : UserDefaults(suiteName: "id.almanak.mac") ?? .standard
        #endif
    }()

    var weatherPlace: WeatherPlace? { data(forKey: Keys.weatherPlace).flatMap { try? JSONDecoder().decode(WeatherPlace.self, from: $0) } }
    var calendarSets: [CalendarSet] { data(forKey: Keys.sets).flatMap { try? JSONDecoder().decode([CalendarSet].self, from: $0) } ?? [] }
}
