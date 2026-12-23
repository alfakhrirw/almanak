import Foundation

public struct MeetingLink: Equatable, Hashable, Sendable {
    public let service: String
    public let url: URL

    private static let services: [(name: String, host: String, path: String)] = [
        ("Zoom", "zoom.us", "/"),
        ("Zoom", "zoomgov.com", "/"),
        ("Google Meet", "meet.google.com", "/"),
        ("Teams", "teams.microsoft.com", "/"),
        ("Teams", "teams.live.com", "/"),
        ("Webex", "webex.com", "/"),
        ("FaceTime", "facetime.apple.com", "/"),
        ("Whereby", "whereby.com", "/"),
        ("Slack", "app.slack.com", "/huddle"),
    ]

    /// Returns the first video call link found, checking the fields in the order given.
    public static func find(in fields: [String?]) -> MeetingLink? {
        guard let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) else { return nil }
        for case let field? in fields {
            let range = NSRange(location: 0, length: (field as NSString).length)
            for match in detector.matches(in: field, range: range) {
                if let url = match.url, let link = classify(url) { return link }
            }
        }
        return nil
    }

    static func classify(_ url: URL) -> MeetingLink? {
        guard url.scheme == "https", let host = url.host()?.lowercased(), url.path().count > 1 else { return nil }
        for service in services where host == service.host || host.hasSuffix("." + service.host) {
            if url.path().hasPrefix(service.path) { return MeetingLink(service: service.name, url: url) }
        }
        return nil
    }
}
