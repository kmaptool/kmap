import Foundation

struct NodeBlock: ElementBlock, ~Copyable {
    private var strings = StringTable()
    private var ids: ProtoWriter
    private var lats: ProtoWriter
    private var lons: ProtoWriter
    private var tags: ProtoWriter
    private var count = 0
    private var lastID: Int64 = 0
    private var lastLat: Int64 = 0
    private var lastLon: Int64 = 0

    init(count: Int) {
        // The most that any ids and places take. Unused memory costs nothing.
        let room = min(count, PrimitiveBlock.mostElements)
        ids = ProtoWriter(capacity: room * ProtoWriter.longestVarint)
        lats = ProtoWriter(capacity: room * ProtoWriter.longestVarint)
        lons = ProtoWriter(capacity: room * ProtoWriter.longestVarint)
        tags = ProtoWriter(capacity: room)
    }

    var isEmpty: Bool { count == 0 }
    var isFull: Bool {
        PrimitiveBlock.isFull(
            elements: count,
            bytes: strings.size + ids.count + lats.count + lons.count + tags.count
        )
    }

    mutating func add(_ run: NodeRun, _ range: Range<Int>, _ words: inout RunWords) -> Int {
        var tag = run.tagRange(at: range.lowerBound).lowerBound
        let range = range.prefix(PrimitiveBlock.mostElements - count)
        for at in range {
            let row = run.rows[at]
            let isTagged = tag < row.tagEnd
            while tag < row.tagEnd {
                tags.varint(UInt64(words.index(run.tags[tag], of: run.strings, in: &strings)))
                tag += 1
            }
            close(row)
            // Nodes without tags do not reach the size limit.
            if isTagged, isFull { return at + 1 }
        }
        return range.upperBound
    }

    borrowing func blob() -> BlobPiece {
        let size =
            ProtoWriter.size(ofField: ids.count) + ProtoWriter.size(ofField: lats.count)
            + ProtoWriter.size(ofField: lons.count) + ProtoWriter.size(ofField: tags.count)
        var group = ProtoWriter(capacity: ProtoWriter.size(ofField: size))
        group.key(PBFSchema.groupDense, Wire.lengthDelimited)
        group.varint(UInt64(size))
        group.bytesField(PBFSchema.denseID, ids)
        group.bytesField(PBFSchema.denseLat, lats)
        group.bytesField(PBFSchema.denseLon, lons)
        group.bytesField(PBFSchema.denseKeysVals, tags)
        return PrimitiveBlock.blob(strings: strings, group: group)
    }

    @inline(__always)
    private mutating func close(_ row: NodeRow) {
        let lat = Int64((row.lat * PBFSchema.coordinateScale).rounded())
        let lon = Int64((row.lon * PBFSchema.coordinateScale).rounded())
        ids.zigzagInRoom(row.id &- lastID)
        lats.zigzagInRoom(lat - lastLat)
        lons.zigzagInRoom(lon - lastLon)
        tags.varint(0)
        (lastID, lastLat, lastLon) = (row.id, lat, lon)
        count += 1
    }
}
