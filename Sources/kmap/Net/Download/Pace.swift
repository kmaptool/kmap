import Foundation

/// The time left of a job of many small parts, by the rate over the last window. Parts may come in
/// batches, so the window is longer than the time between 2 of them.
struct Pace {
    let window: TimeInterval
    /// No rate before the samples cover this time.
    let settlesAfter: TimeInterval
    /// No rate before this many parts in the window.
    let minimumParts: Int

    private var samples: [(at: Date, done: Int)] = []

    init(window: TimeInterval = 60, settlesAfter: TimeInterval = 20, minimumParts: Int = 8) {
        self.window = window
        self.settlesAfter = settlesAfter
        self.minimumParts = minimumParts
    }

    mutating func note(done: Int, at now: Date = Date()) {
        samples.append((now, done))
        let cutoff = now.addingTimeInterval(-window)
        // The last one before the window stays: the window begins at it.
        if let last = samples.lastIndex(where: { $0.at < cutoff }), last > 0 {
            samples.removeFirst(last)
        }
    }

    /// Parts per second. Nil for too few samples.
    func rate(at now: Date = Date()) -> Double? {
        guard let first = samples.first, let last = samples.last else { return nil }
        let span = last.at.timeIntervalSince(first.at)
        let parts = last.done - first.done
        guard span >= settlesAfter, parts >= minimumParts else { return nil }
        let rate = Double(parts) / span
        return rate > 0 ? rate : nil
    }

    /// Nil where there is no rate yet.
    func secondsLeft(_ remaining: Int, at now: Date = Date()) -> Double? {
        guard remaining > 0, let rate = rate(at: now) else { return nil }
        let seconds = Double(remaining) / rate
        return seconds.isFinite ? seconds : nil
    }
}
