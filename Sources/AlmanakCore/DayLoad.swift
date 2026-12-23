import Foundation

/// How full a day is, and when the next free spell begins or ends.
public enum DayLoad {
    public enum State: Equatable, Sendable {
        case busy(until: Date)
        /// Nil when nothing else is planned before the limit.
        case free(until: Date?)
    }

    /// Overlapping and touching intervals joined together, in order.
    public static func merged(_ intervals: [DateInterval]) -> [DateInterval] {
        intervals.filter { $0.duration > 0 }.sorted { $0.start < $1.start }.reduce(into: []) { result, next in
            if let last = result.last, next.start <= last.end {
                result[result.count - 1].end = max(last.end, next.end)
            } else {
                result.append(next)
            }
        }
    }

    /// Minutes taken on a day. Time with two events at once counts once.
    public static func minutes(_ intervals: [DateInterval], in day: DateInterval) -> Int {
        // `intersection` also returns empty overlaps for intervals that only touch.
        Int(merged(intervals.compactMap { $0.intersection(with: day) }).reduce(0) { $0 + $1.duration } / 60)
    }

    /// 0 for a free day, up to 4 for more than five hours.
    public static func level(minutes: Int) -> Int {
        switch minutes {
        case ...0: 0
        case ...90: 1
        case ...180: 2
        case ...300: 3
        default: 4
        }
    }

    public static func state(at now: Date, _ intervals: [DateInterval], before limit: Date) -> State {
        for block in merged(intervals) where block.end > now {
            if block.start <= now { return .busy(until: block.end) }
            return .free(until: block.start < limit ? block.start : nil)
        }
        return .free(until: nil)
    }
}
