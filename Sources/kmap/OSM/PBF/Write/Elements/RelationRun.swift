import Foundation

struct RelationRun: ElementRun {
    var rows: [RelationRow] = []
    var members: [MemberRow] = []
    var tags: [Int32] = []
    var strings: [String] = []

    init() {}

    init(_ relations: [PBFRelation]) {
        for relation in relations {
            for (key, value) in relation.tags { add(key, value) }
            for member in relation.members {
                members.append(MemberRow(kind: member.kind, role: Int32(strings.count), ref: member.ref))
                strings.append(member.role)
            }
            append(relation.id)
        }
    }

    func memberRange(at: Int) -> Range<Int> {
        (at == 0 ? 0 : Int(rows[at - 1].memberEnd))..<Int(rows[at].memberEnd)
    }

    /// After its members and tags.
    mutating func append(_ id: Int64) {
        rows.append(RelationRow(id: id, memberEnd: Int32(members.count), tagEnd: Int32(tags.count)))
    }

    mutating func appendRow(of run: Self, at: Int) {
        members.append(contentsOf: run.members[run.memberRange(at: at)])
        append(run.rows[at].id)
    }
}
