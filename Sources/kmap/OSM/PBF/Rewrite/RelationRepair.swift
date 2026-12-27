struct RelationRepair {
    /// Of the node where the roads of a restriction or of a through route meet.
    private static let crossings: Set<String> = ["via", "junction"]

    let tables: RewriteTables

    /// Nil where they are the same.
    func members(of run: RelationRun, _ at: Int) -> [MemberRow]? {
        let members = run.members[run.memberRange(at: at)]
        guard tables.hasMerges, members.contains(where: { standing(for: $0, in: run) != nil }) else { return nil }
        return members.map { standing(for: $0, in: run) ?? $0 }
    }

    private func standing(for member: MemberRow, in run: RelationRun) -> MemberRow? {
        guard member.kind == OSMMemberKind.node.rawValue, let kept = tables.merged(member.ref),
            Self.crossings.contains(run.strings[Int(member.role)])
        else { return nil }
        return MemberRow(kind: member.kind, role: member.role, ref: kept)
    }
}
