import Foundation

struct FetchWatch {
    static let tick: UInt64 = 300_000_000

    let board: StageBoard
    let source: String
    let total: Int
    let flight: Flight
    let report: ProgressReport

    func start(done: @escaping @Sendable () -> Int) -> Task<Void, Never> {
        let (board, source, total, flight, report, started) = (board, source, total, flight, report, Date())
        return Task {
            // Recent pace: a burst at the start skews an average.
            var pace = Pace()
            while !Task.isCancelled {
                let done = done()
                pace.note(done: done)
                board.detail(
                    .elevation,
                    FetchLine.text(
                        source: source,
                        done: done,
                        of: total,
                        received: flight.received,
                        elapsed: Date().timeIntervalSince(started),
                        secondsLeft: pace.secondsLeft(total - done)
                    )
                )
                report(Double(done) / Double(max(1, total)))
                try? await Task.sleep(nanoseconds: FetchWatch.tick)
            }
        }
    }
}
