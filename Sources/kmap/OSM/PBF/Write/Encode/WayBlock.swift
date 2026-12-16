import Foundation

struct WayBlock: ElementBlock, ~Copyable {
    private static let bytesPerWay = 64

    private var strings = StringTable()
    private var group: ProtoWriter
    private var count = 0
    /// Of 1 way.
    private var keys = ProtoWriter()
    private var values = ProtoWriter()
    private var refs = ProtoWriter()

    init(count: Int) {
        group = ProtoWriter(capacity: min(count, PrimitiveBlock.mostElements) * Self.bytesPerWay)
    }

    var isEmpty: Bool { count == 0 }
    var isFull: Bool { PrimitiveBlock.isFull(elements: count, bytes: strings.size + group.count) }

    mutating func add(_ run: WayRun, _ range: Range<Int>, _ words: inout RunWords) -> Int {
        var tag = run.tagRange(at: range.lowerBound).lowerBound
        var ref = run.refRange(at: range.lowerBound).lowerBound
        return run.refs.withUnsafeBufferPointer { all in
            for at in range {
                let row = run.rows[at]
                while tag < row.tagEnd {
                    keys.varint(UInt64(words.index(run.tags[tag], of: run.strings, in: &strings)))
                    values.varint(UInt64(words.index(run.tags[tag + 1], of: run.strings, in: &strings)))
                    tag += 2
                }
                refs.zigzagSteps(UnsafeBufferPointer(rebasing: all[ref..<Int(row.refEnd)]))
                ref = Int(row.refEnd)
                close(row.id)
                if isFull { return at + 1 }
            }
            return range.upperBound
        }
    }

    borrowing func blob() -> BlobPiece { PrimitiveBlock.blob(strings: strings, group: group) }

    private mutating func close(_ id: Int64) {
        var size = 1 + ProtoWriter.size(of: UInt64(bitPattern: id)) + ProtoWriter.size(ofField: refs.count)
        if !keys.isEmpty { size += ProtoWriter.size(ofField: keys.count) + ProtoWriter.size(ofField: values.count) }
        group.key(PBFSchema.groupWays, Wire.lengthDelimited)
        group.varint(UInt64(size))
        group.varintField(PBFSchema.elementID, id)
        if !keys.isEmpty {
            group.bytesField(PBFSchema.elementKeys, keys)
            group.bytesField(PBFSchema.elementVals, values)
        }
        group.bytesField(PBFSchema.wayRefs, refs)
        keys.reset()
        values.reset()
        refs.reset()
        count += 1
    }
}
