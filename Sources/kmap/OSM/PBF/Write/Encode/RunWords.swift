import Foundation

struct RunWords {
    /// The index in the table by that in the run, or -1.
    private var known: [Int32] = []

    mutating func open(_ strings: [String]) {
        known.removeAll(keepingCapacity: true)
        known.append(contentsOf: repeatElement(-1, count: strings.count))
    }

    @inline(__always)
    mutating func index(_ word: Int32, of strings: [String], in table: inout StringTable) -> Int32 {
        let word = Int(word)
        if known[word] < 0 { known[word] = table.index(strings[word]) }
        return known[word]
    }
}
