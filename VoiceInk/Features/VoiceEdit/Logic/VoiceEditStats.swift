import Foundation

struct VoiceEditStats: Equatable {
    var total = 0
    var lastSevenDays = 0
    var averageDuration: TimeInterval = 0
    var averageWordsBefore = 0
    var averageWordsAfter = 0
    /// Share of edits (0...1) that the user immediately corrected with another instruction.
    var redoRate: Double = 0

    static func compute(from events: [VoiceEditEvent], now: Date = Date()) -> VoiceEditStats {
        guard !events.isEmpty else { return VoiceEditStats() }

        let weekAgo = now.addingTimeInterval(-7 * 24 * 3600)
        let count = Double(events.count)

        return VoiceEditStats(
            total: events.count,
            lastSevenDays: events.filter { $0.timestamp >= weekAgo }.count,
            averageDuration: events.reduce(0) { $0 + $1.duration } / count,
            averageWordsBefore: Int((Double(events.reduce(0) { $0 + $1.originalWordCount }) / count).rounded()),
            averageWordsAfter: Int((Double(events.reduce(0) { $0 + $1.resultWordCount }) / count).rounded()),
            redoRate: Double(events.filter { $0.followUpInstruction != nil }.count) / count
        )
    }
}
