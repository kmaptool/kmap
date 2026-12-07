import Foundation

final class StageTimings: Sendable {
    private let marks = Locked<[StageMark]>([])

    func measure<T>(_ stage: StageID, _ name: String, _ work: () async throws -> T) async rethrows -> T {
        let started = Date()
        let result = try await work()
        record(stage, name, Date().timeIntervalSince(started))
        return result
    }

    func lines(of stages: [BuildStage]) -> [String] {
        let ran = stages.filter { $0.seconds > 0 }
        let marks = marks.withLock { $0 }
        let total = ran.reduce(0.0) { $0 + $1.seconds }
        guard total > 1 else { return [] }
        let longest = max(ran.map(\.id.title.count).max() ?? 0, marks.map { $0.name.count + 2 }.max() ?? 0)
        func padded(_ text: String) -> String {
            text + String(repeating: " ", count: max(1, longest + 2 - text.count))
        }

        var out = ["", "where the time went"]
        for stage in ran {
            let share = Int((stage.seconds / total * 100).rounded())
            out.append(
                "  " + padded(stage.id.title)
                    + String(format: "%6.1f s  %3d%%   up to %@", stage.seconds, share, Fmt.bytes(stage.peakBytes))
            )
            for mark in marks where mark.stage == stage.id && mark.seconds >= 0.05 {
                out.append("    " + padded("· " + mark.name) + String(format: "%6.1f s", mark.seconds))
            }
        }
        return out + ["  " + padded("in all") + String(format: "%6.1f s", total)]
    }

    private func record(_ stage: StageID, _ name: String, _ seconds: Double) {
        marks.withLock { marks in
            if let at = marks.firstIndex(where: { $0.stage == stage && $0.name == name }) {
                marks[at].seconds += seconds
            } else {
                marks.append(StageMark(stage: stage, name: name, seconds: seconds))
            }
        }
    }
}
