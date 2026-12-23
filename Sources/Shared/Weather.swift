import Foundation

/// The city the user picked for weather. Its location is rounded to about a kilometer.
struct WeatherPlace: Codable, Hashable, Identifiable {
    let id: Int
    let name: String
    let region: String
    let latitude: Double
    let longitude: Double
}

struct DayWeather: Codable, Hashable {
    /// WMO weather code.
    let code: Int
    let high: Double
    let low: Double

    var symbol: String {
        switch code {
        case 0: "sun.max.fill"
        case 1, 2: "cloud.sun.fill"
        case 45, 48: "cloud.fog.fill"
        case 51...57: "cloud.drizzle.fill"
        case 65, 82: "cloud.heavyrain.fill"
        case 66, 67: "cloud.sleet.fill"
        case 61, 63, 80, 81: "cloud.rain.fill"
        case 71...77, 85, 86: "cloud.snow.fill"
        case 95...99: "cloud.bolt.rain.fill"
        default: "cloud.fill"
        }
    }

    var name: String {
        switch code {
        case 0: "Sunny"
        case 1, 2: "Partly cloudy"
        case 45, 48: "Fog"
        case 51...57: "Drizzle"
        case 65, 82: "Heavy rain"
        case 66, 67: "Sleet"
        case 61, 63, 80, 81: "Rain"
        case 71...77, 85, 86: "Snow"
        case 95...99: "Thunderstorm"
        default: "Cloudy"
        }
    }

    var highText: String { Self.text(high) }
    var lowText: String { Self.text(low) }

    /// In the unit the person uses on this device.
    private static func text(_ celsius: Double) -> String {
        Measurement(value: celsius, unit: UnitTemperature.celsius).formatted(.measurement(width: .narrow, usage: .weather, hidesScaleName: true, numberFormatStyle: .number.precision(.fractionLength(0))))
    }
}

struct Weather: Codable {
    let placeID: Int
    let fetched: Date
    /// By date, such as "2026-12-31".
    let days: [String: DayWeather]

    subscript(day: Date) -> DayWeather? {
        let parts = Calendar(identifier: .gregorian).dateComponents([.year, .month, .day], from: day)
        return days[String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)]
    }
}

/// Open-Meteo.com: free for apps without ads or subscriptions, no account. It is sent the chosen city and nothing else.
enum WeatherService {
    static let website = URL(string: "https://open-meteo.com/")!

    static func search(_ name: String) async throws -> [WeatherPlace] {
        struct Reply: Decodable {
            struct Place: Decodable { let id: Int, name: String, latitude: Double, longitude: Double, admin1: String?, country: String? }
            let results: [Place]?
        }
        let reply: Reply = try await get("https://geocoding-api.open-meteo.com/v1/search", ["name": name, "count": "10", "language": Locale.current.language.languageCode?.identifier ?? "en"])
        return (reply.results ?? []).map {
            WeatherPlace(id: $0.id, name: $0.name, region: [$0.admin1, $0.country].compactMap(\.self).filter { !$0.isEmpty }.joined(separator: ", "),
                         latitude: ($0.latitude * 100).rounded() / 100, longitude: ($0.longitude * 100).rounded() / 100)
        }
    }

    static func forecast(for place: WeatherPlace) async throws -> Weather {
        struct Reply: Decodable {
            struct Daily: Decodable { let time: [String], weather_code: [Int?], temperature_2m_max: [Double?], temperature_2m_min: [Double?] }
            let daily: Daily
        }
        let reply: Reply = try await get("https://api.open-meteo.com/v1/forecast", [
            "latitude": "\(place.latitude)", "longitude": "\(place.longitude)", "timezone": "auto", "forecast_days": "8",
            "daily": "weather_code,temperature_2m_max,temperature_2m_min",
        ])
        let daily = reply.daily
        var days: [String: DayWeather] = [:]
        for (index, day) in daily.time.enumerated() where [daily.weather_code.count, daily.temperature_2m_max.count, daily.temperature_2m_min.count].allSatisfy({ $0 > index }) {
            if let code = daily.weather_code[index], let high = daily.temperature_2m_max[index], let low = daily.temperature_2m_min[index] { days[day] = DayWeather(code: code, high: high, low: low) }
        }
        return Weather(placeID: place.id, fetched: Date(), days: days)
    }

    private static func get<Reply: Decodable>(_ address: String, _ query: [String: String]) async throws -> Reply {
        var parts = URLComponents(string: address)!
        parts.queryItems = query.map { URLQueryItem(name: $0.key, value: $0.value) }
        let (data, response) = try await URLSession.shared.data(for: URLRequest(url: parts.url!, timeoutInterval: 10))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw URLError(.badServerResponse) }
        return try JSONDecoder().decode(Reply.self, from: data)
    }
}

/// Keeps the last forecast, so several widgets share one request every three hours.
actor WeatherStore {
    static let shared = WeatherStore()
    private var request: (place: Int, task: Task<Weather?, Never>)?

    func weather(for place: WeatherPlace, cache: UserDefaults) async -> Weather? {
        let saved = cache.data(forKey: Keys.weather).flatMap { try? JSONDecoder().decode(Weather.self, from: $0) }.flatMap { $0.placeID == place.id ? $0 : nil }
        if let saved, abs(saved.fetched.timeIntervalSinceNow) < 3 * 3600 { return saved }
        if let request, request.place == place.id { return await request.task.value }
        let task = Task { try? await WeatherService.forecast(for: place) }
        request = (place.id, task)
        let fresh = await task.value
        request = nil
        if let fresh { cache.set(try? JSONEncoder().encode(fresh), forKey: Keys.weather) }
        // Without a connection, an older forecast is better than none for a day.
        return fresh ?? saved.flatMap { abs($0.fetched.timeIntervalSinceNow) < 86400 ? $0 : nil }
    }
}
