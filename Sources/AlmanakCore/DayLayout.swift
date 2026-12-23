import Foundation

/// Places overlapping events side by side.
public enum DayLayout {
    public struct Slot: Equatable, Sendable {
        public let index: Int
        public let column: Int
        public let columns: Int
    }

    /// `minimum` is the shortest duration an event is drawn with, so short events do not cover each other.
    public static func arrange(_ intervals: [DateInterval], minimum: TimeInterval = 20 * 60) -> [Slot] {
        let order = intervals.indices.sorted {
            (intervals[$0].start, -intervals[$0].duration, $0) < (intervals[$1].start, -intervals[$1].duration, $1)
        }
        var slots: [Slot] = []
        var cluster: [(index: Int, column: Int)] = []
        var columnEnds: [Date] = []
        var clusterEnd = Date.distantPast

        func flush() {
            slots += cluster.map { Slot(index: $0.index, column: $0.column, columns: columnEnds.count) }
            cluster = []
            columnEnds = []
        }

        for index in order {
            let start = intervals[index].start
            let end = max(intervals[index].end, start.addingTimeInterval(minimum))
            if start >= clusterEnd { flush() }
            if let free = columnEnds.firstIndex(where: { $0 <= start }) {
                columnEnds[free] = end
                cluster.append((index, free))
            } else {
                columnEnds.append(end)
                cluster.append((index, columnEnds.count - 1))
            }
            clusterEnd = max(clusterEnd, end)
        }
        flush()
        return slots.sorted { $0.index < $1.index }
    }
}

extension DayLayout {
    /// Gives each span of days the first row where it does not touch another span.
    public static func lanes(_ spans: [ClosedRange<Int>]) -> [Int] {
        var lanes = [Int](repeating: 0, count: spans.count)
        var rows: [[ClosedRange<Int>]] = []
        let order = spans.indices.sorted {
            (spans[$0].lowerBound, -spans[$0].count, $0) < (spans[$1].lowerBound, -spans[$1].count, $1)
        }
        for index in order {
            let span = spans[index]
            if let row = rows.firstIndex(where: { !$0.contains { $0.overlaps(span) } }) {
                rows[row].append(span)
                lanes[index] = row
            } else {
                rows.append([span])
                lanes[index] = rows.count - 1
            }
        }
        return lanes
    }
}
