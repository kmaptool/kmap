import Foundation

struct BlockRebuilder {
    let tables: RewriteTables
    let labels: LabelRules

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
            guard tags != nil || tables.changes(node: row.id) else { continue }
            edit.open(at, tags: tags)
            if let kind = tables.barriers[row.id] {
                edit.set(KmapTag.barrier, kind)
                tally.barriers += 1
            }
            if tables.ferrataEnds.contains(row.id) {
                edit.set(KmapTag.ferrataEnd, "yes")
                tally.ferrataEnds += 1
            }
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
            let isRepeated = tables.isRepeatedVenue(row.id)
            let tags = changedTags(of: run, at, in: block, &tally) { tags in
                RepeatedDescription.keepsKind(refs: refs ?? Array(run.refs[run.refRange(at: at)]), tags: tags)
            }
            guard refs != nil || tags != nil || isRepeated else { continue }
            edit.open(at, tags: tags)
            if isRepeated {
                edit.set(KmapTag.repeatedVenue, "yes")
                tally.repeatedVenues += 1
            }
            edit.out.append(row.id, refs?[...] ?? run.refs[run.refRange(at: at)])
        }
        return edit.finish()
    }

    private func relations(of block: RewriteBlock, _ tally: inout RewriteTally) -> RelationRun? {
        var edit = RunEdit(block.relations)
        for at in block.relations.rows.indices {
            guard let tags = changedTags(of: block.relations, at, in: block, &tally) else { continue }
            edit.open(at, tags: tags)
            edit.out.appendRow(of: block.relations, at: at)
        }
        return edit.finish()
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
