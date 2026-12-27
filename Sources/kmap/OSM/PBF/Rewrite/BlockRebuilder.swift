import Foundation

struct BlockRebuilder {
    let tables: RewriteTables
    let labels: LabelRules

    var mayChangeRelations: Bool { !labels.isEmpty || tables.hasRelations || tables.hasMerges }

    /// Nil where nothing changes.
    func rebuild(_ block: RewriteBlock) -> RebuiltBlock? {
        var tally = RewriteTally()
        let nodes = nodes(of: block, &tally), ways = ways(of: block, &tally)
        let relations = relations(of: block, &tally)
        guard nodes != nil || ways != nil || relations != nil else { return nil }
        return RebuiltBlock(
            nodes: nodes ?? block.nodes,
            ways: ways ?? block.ways,
            relations: relations ?? block.relations,
            tally: tally
        )
    }

    private func nodes(of block: RewriteBlock, _ tally: inout RewriteTally) -> NodeRun? {
        var edit = RunEdit(block.nodes)
        for (at, row) in block.nodes.rows.enumerated() {
            let tags = changedTags(of: block.nodes, at, in: block, &tally)
            let contact = lacking(tables.venueContacts(node: row.id), of: block.nodes, at)
            guard tags != nil || contact != nil || tables.changes(node: row.id) else { continue }
            edit.open(at, tags: tags)
            if let kind = tables.barriers[row.id] {
                edit.set(KmapTag.barrier, kind.word)
                tally.barriers += 1
            }
            if tables.ferrataEnds.contains(row.id) {
                edit.set(KmapTag.ferrataEnd, "yes")
                tally.ferrataEnds += 1
            }
            add(contact, to: &edit, &tally)
            let place = tables.moves[row.id] ?? (row.lat, row.lon)
            edit.out.append(row.id, place.lat, place.lon)
        }
        return edit.finish()
    }

    private func ways(of block: RewriteBlock, _ tally: inout RewriteTally) -> WayRun? {
        let run = block.ways, repair = WayRepair(tables: tables)
        var edit = RunEdit(run)
        for (at, row) in run.rows.enumerated() {
            let refs = repair.refs(of: run, at)
            let isRepeated = tables.isRepeatedVenue(way: row.id)
            let tags = changedTags(of: run, at, in: block, &tally) { tags in
                RepeatedDescription.keepsKind(refs: refs ?? Array(run.refs[run.refRange(at: at)]), tags: tags)
            }
            let contact = lacking(tables.venueContacts(way: row.id), of: run, at)
            guard refs != nil || tags != nil || contact != nil || isRepeated else { continue }
            edit.open(at, tags: tags)
            if isRepeated {
                edit.set(KmapTag.repeatedVenue, "yes")
                tally.repeatedVenues += 1
            }
            add(contact, to: &edit, &tally)
            edit.out.append(row.id, refs?[...] ?? run.refs[run.refRange(at: at)])
        }
        return edit.finish()
    }

    private func relations(of block: RewriteBlock, _ tally: inout RewriteTally) -> RelationRun? {
        let repair = RelationRepair(tables: tables)
        var edit = RunEdit(block.relations)
        for (at, row) in block.relations.rows.enumerated() {
            let tags = changedTags(of: block.relations, at, in: block, &tally)
            let isRepeated = tables.isRepeatedVenue(relation: row.id)
            let contact = lacking(tables.venueContacts(relation: row.id), of: block.relations, at)
            let members = repair.members(of: block.relations, at)
            guard members != nil || tags != nil || contact != nil || isRepeated else { continue }
            edit.open(at, tags: tags)
            if isRepeated {
                edit.set(KmapTag.repeatedVenue, "yes")
                tally.repeatedVenues += 1
            }
            add(contact, to: &edit, &tally)
            edit.out.members.append(
                contentsOf: members?[...] ?? block.relations.members[block.relations.memberRange(at: at)]
            )
            edit.out.append(row.id)
        }
        return edit.finish()
    }

    /// What an element lacks of the contacts. Nil for nothing.
    @inline(__always)
    private func lacking<Run: ElementRun>(_ contacts: [VenueContact]?, of run: Run, _ at: Int) -> VenueContact? {
        guard let contacts else { return nil }
        let lacking = VenueContact(run.pairs(at: at)).lacking(of: contacts)
        return lacking.isEmpty ? nil : lacking
    }

    private func add<Run: ElementRun>(
        _ contact: VenueContact?,
        to edit: inout RunEdit<Run>,
        _ tally: inout RewriteTally
    ) {
        guard let contact else { return }
        for (key, value) in contact.tags { edit.set(key, value) }
        if contact.hasHouseNumber { edit.set(KmapTag.movedNumber, "yes") }
        tally.venueContacts += 1
    }

    @inline(__always)
    private func changedTags<Run: ElementRun>(
        of run: Run,
        _ at: Int,
        in block: RewriteBlock,
        _ tally: inout RewriteTally,
        keepsKind: ([(String, String)]) -> Bool = { _ in false }
    ) -> [(String, String)]? {
        let found = block.traits(of: run, at: at)
        guard !found.isEmpty else { return nil }
        var tags = run.pairs(at: at)
        return labels.apply(to: &tags, found, keepsKind: keepsKind(tags), &tally) ? tags : nil
    }
}
