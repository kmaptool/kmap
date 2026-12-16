import Foundation

struct RebuiltBlock {
    let nodes: NodeRun
    let ways: WayRun
    let relations: RelationRun
    let tally: RewriteTally

    init(nodes: NodeRun, ways: WayRun, relations: RelationRun, tally: RewriteTally) {
        self.nodes = nodes
        self.ways = ways
        self.relations = relations
        self.tally = tally
    }

    /// Unchanged.
    init(_ block: RewriteBlock) {
        self.init(nodes: block.nodes, ways: block.ways, relations: block.relations, tally: RewriteTally())
    }
}
