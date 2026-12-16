import Foundation

struct RelationBlock: ElementBlock, ~Copyable {
    private var strings = StringTable()
    private var group = ProtoWriter()
    private var count = 0
    /// Of 1 relation.
    private var keys = ProtoWriter()
    private var values = ProtoWriter()
    private var roles = ProtoWriter()
    private var ids = ProtoWriter()
    private var kinds = ProtoWriter()

    init(count: Int) {}

    var isEmpty: Bool { count == 0 }
    var isFull: Bool { PrimitiveBlock.isFull(elements: count, bytes: strings.size + group.count) }

    mutating func add(_ run: RelationRun, _ range: Range<Int>, _ words: inout RunWords) -> Int {
        for at in range {
            let tags = run.tagRange(at: at)
            for tag in stride(from: tags.lowerBound, to: tags.upperBound, by: 2) {
                keys.varint(UInt64(words.index(run.tags[tag], of: run.strings, in: &strings)))
                values.varint(UInt64(words.index(run.tags[tag + 1], of: run.strings, in: &strings)))
            }
            var lastID: Int64 = 0
            for member in run.members[run.memberRange(at: at)] {
                roles.varint(UInt64(words.index(member.role, of: run.strings, in: &strings)))
                ids.zigzag(member.ref &- lastID)
                lastID = member.ref
                kinds.varint(UInt64(UInt32(bitPattern: member.kind)))
            }
            close(run.rows[at].id)
            if isFull { return at + 1 }
        }
        return range.upperBound
    }

    borrowing func blob() -> BlobPiece { PrimitiveBlock.blob(strings: strings, group: group) }

    private mutating func close(_ id: Int64) {
        group.message(PBFSchema.groupRelations) { body in
            body.varintField(PBFSchema.elementID, id)
            if !keys.isEmpty {
                body.bytesField(PBFSchema.elementKeys, keys)
                body.bytesField(PBFSchema.elementVals, values)
            }
            guard !roles.isEmpty else { return }
            body.bytesField(PBFSchema.memberRoles, roles)
            body.bytesField(PBFSchema.memberIDs, ids)
            body.bytesField(PBFSchema.memberKinds, kinds)
        }
        keys.reset()
        values.reset()
        roles.reset()
        ids.reset()
        kinds.reset()
        count += 1
    }
}
