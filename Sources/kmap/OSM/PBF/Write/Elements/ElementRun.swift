import Foundation

/// Elements with tags numbered among the strings of the run, each of which is then looked up once
/// for a block.
protocol ElementRun: Sendable {
    associatedtype Row: TaggedRow
    typealias Slice = (run: Self, range: Range<Int>)

    var rows: [Row] { get set }
    /// Keys and values in turn.
    var tags: [Int32] { get set }
    var strings: [String] { get set }

    init()

    /// After its tags.
    mutating func appendRow(of run: Self, at: Int)

    /// `run` is to have the same strings.
    mutating func append(_ run: Self, _ range: Range<Int>)
}

extension ElementRun {
    var count: Int { rows.count }

    func tagRange(at: Int) -> Range<Int> {
        (at == 0 ? 0 : Int(rows[at - 1].tagEnd))..<Int(rows[at].tagEnd)
    }

    mutating func append(_ run: Self, _ range: Range<Int>) {
        for at in range {
            tags.append(contentsOf: run.tags[run.tagRange(at: at)])
            appendRow(of: run, at: at)
        }
    }

    func pairs(at: Int) -> [(String, String)] {
        let range = tagRange(at: at)
        return stride(from: range.lowerBound, to: range.upperBound, by: 2).map {
            (strings[Int(tags[$0])], strings[Int(tags[$0 + 1])])
        }
    }

    /// For the next element.
    mutating func add(_ key: String, _ value: String) {
        tags.append(Int32(strings.count))
        tags.append(Int32(strings.count + 1))
        strings.append(key)
        strings.append(value)
    }
}
