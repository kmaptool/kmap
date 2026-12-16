import Foundation

/// Index 0 is an empty string reserved by the format.
struct StringTable {
    private(set) var words: [String] = [""]
    /// About the bytes of `words` in a block.
    private(set) var size = 0
    private var hashes: [UInt64] = [0]
    /// Open addressing, a power of 2 long. 0 is a free slot.
    private var slots = [Int32](repeating: 0, count: 256)

    /// Never 0.
    mutating func index(_ word: String) -> Int32 {
        let hash = StringHash.of(word)
        var at = Int(truncatingIfNeeded: hash) & (slots.count - 1)
        while true {
            let held = slots[at]
            if held == 0 { break }
            if hashes[Int(held)] == hash, words[Int(held)] == word { return held }
            at = (at + 1) & (slots.count - 1)
        }
        words.append(word)
        size += ProtoWriter.size(ofField: word.utf8.count)
        hashes.append(hash)
        let made = Int32(words.count - 1)
        slots[at] = made
        if words.count * 2 > slots.count { grow() }
        return made
    }

    private mutating func grow() {
        slots = [Int32](repeating: 0, count: slots.count * 2)
        for index in 1..<words.count {
            var at = Int(truncatingIfNeeded: hashes[index]) & (slots.count - 1)
            while slots[at] != 0 { at = (at + 1) & (slots.count - 1) }
            slots[at] = Int32(index)
        }
    }
}
