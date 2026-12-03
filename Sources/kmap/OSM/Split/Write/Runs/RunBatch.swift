import Foundation

/// Runs gathered into batches. Small ones are copied into a run of the batch's own: a tile can
/// be handed thousands of 1 or 2 elements.
struct RunBatch<Run: ElementRun> {
    typealias Slice = (chunk: Run, range: Range<Int>)

    private let limit: Int
    private var slices: [Slice] = []
    private var count = 0
    /// Whether the last slice is the batch's own run.
    private var isGathering = false
    /// In the batch's own run, by the number in the run being copied; or -1.
    private var numbers: [Int32] = []

    init(limit: Int) {
        self.limit = limit
    }

    /// A shorter run is small.
    static var leastKeptWhole: Int { 64 }

    var isEmpty: Bool { count == 0 }

    mutating func add(_ run: Run, write: ([Slice]) -> Void) {
        let isSmall = run.count < Self.leastKeptWhole
        if !isSmall { isGathering = false }
        var at = 0
        while at < run.count {
            let taken = at..<min(run.count, at + limit - count)
            if isSmall { gather(run, taken) } else { slices.append((run, taken)) }
            count += taken.count
            at = taken.upperBound
            if count >= limit { flush(write: write) }
        }
    }

    mutating func flush(write: ([Slice]) -> Void) {
        isGathering = false
        guard count > 0 else { return }
        write(slices)
        slices.removeAll(keepingCapacity: true)
        count = 0
    }

    private mutating func gather(_ run: Run, _ taken: Range<Int>) {
        if !isGathering { slices.append((Run(), 0..<0)) }
        isGathering = true
        numbers.removeAll(keepingCapacity: true)
        numbers.append(contentsOf: repeatElement(-1, count: run.strings.count))
        // Taken out of the list while it fills, or it would be copied.
        let last = slices.count - 1
        var own = slices[last].chunk
        slices[last].chunk = Run()
        for at in taken {
            own.appendBody(of: run, at: at)
            for tag in run.tagRange(at: at) {
                own.tags.append(number(of: Int(run.tags[tag]), in: run.strings, among: &own.strings))
            }
            own.tagEnds.append(Int32(own.tags.count))
        }
        slices[last] = (own, 0..<own.count)
    }

    private mutating func number(of string: Int, in strings: [String], among own: inout [String]) -> Int32 {
        if numbers[string] < 0 {
            numbers[string] = Int32(own.count)
            own.append(strings[string])
        }
        return numbers[string]
    }
}
