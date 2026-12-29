/// The rules of ours that their map draws nothing with. A rule is judged by its own objects, one that
/// has too few by all of its number.
struct UndrawnRules {
    var numbers: [MapElementKind: UndrawnNumbers] = [:]
    var rules = RuleCounts()

    /// Not a road, which is routed all the same.
    func contains(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool { !line.isRoad && isLeftOut(line, kind) }

    /// Also a road: its line stays, and no picture of theirs goes over it.
    func isLeftOut(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool {
        guard let number = line.number else { return false }
        let kind = kind.onMap, meanings = line.meanings
        guard let own = rules.of(line, kind) else {
            guard let undrawn = numbers[kind] else { return false }
            return undrawn.numbers.contains(number) || undrawn.isLeftOut(number, of: meanings)
        }
        let meant = own.filter { Self.isMeant($0.key, by: meanings) }
        let told = meant.values.reduce(GroundCount(), +)
        return (told.isTelling ? told : own.values.reduce(GroundCount(), +)).isLeftOut(kind)
            && !meant.values.contains { $0.isDrawn(kind) }
    }

    /// Whether the squares of a road are left out, though it is not.
    func leavesOutSquares(of line: DefaultRuleLine) -> Bool {
        line.isRoad && !isLeftOut(line, .line) && rules.leavesOutSquares(of: line)
    }

    /// Whether most objects of a tag that no rule of ours draws are left out.
    func contains(withoutRule tag: String, _ kind: ElementKind) -> Bool {
        rules.withoutRule(tag, kind.onMap)?.isMostlyNowhere == true
    }

    /// How many objects a tag has that no rule of ours draws, those that the map leaves out too.
    func count(withoutRule tag: String, _ kind: ElementKind) -> Int? {
        rules.withoutRule(tag, kind.onMap).flatMap { $0.isTelling ? $0.drawnCount + $0.absent.count : nil }
    }

    /// Whether the map leaves out close up what a rule of ours draws only further out. To draw it there
    /// too, most of it has to be there.
    func isLeftOutClosest(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool {
        !line.isRoad && !line.isDrawnClosest && rules.leavesOutClosest(line, kind.onMap)
    }

    /// The meanings that are drawn, of objects that have the tag of the rule too: a rule below tells
    /// of them.
    func drawnOtherwise(by line: DefaultRuleLine, _ kind: ElementKind) -> [String] {
        return (rules.of(line, kind.onMap) ?? [:])
            .filter { !Self.isMeant($0.key, by: line.meanings) && $0.value.isDrawn(kind.onMap) }.keys.sorted()
    }

    /// The alternatives that are left out, though the rule is not. Of a family those that are drawn
    /// nowhere: a kind with too few objects is judged with the others of the sort.
    func leftOut(of line: DefaultRuleLine, _ kind: ElementKind) -> [String] {
        guard !line.isRoad, let own = rules.of(line, kind.onMap) else { return [] }
        if let (pairs, _) = RuleNarrowing.leadingGroup(of: line.text) {
            return pairs.filter { own[$0]?.isLeftOut(kind.onMap) == true }
        }
        guard let head = RuleNarrowing.wildcardHead(of: line.text) else { return [] }
        let kinds = own.filter { $0.key.hasPrefix(head.dropLast()) }
        let rare = kinds.filter { !$0.value.isTelling }
        let areRareNowhere = rare.values.reduce(GroundCount(), +).isMostlyNowhere
        return kinds.filter { $0.value.isNowhere || areRareNowhere && rare[$0.key] != nil && $0.value.isUnseen }
            .keys.sorted()
    }

    /// How many objects of each kind of a family rule are drawn close up.
    func drawnKinds(of line: DefaultRuleLine, _ kind: ElementKind) -> [String: Int] {
        guard let head = RuleNarrowing.wildcardHead(of: line.text), let own = rules.of(line, kind.onMap) else {
            return [:]
        }
        return own.filter { $0.key.hasPrefix(head.dropLast()) }.mapValues(\.drawnCount)
    }

    /// Whether the objects of the rule are drawn only further out. Nil where too few tell.
    func endsFurtherOut(_ line: DefaultRuleLine, _ kind: ElementKind) -> Bool? {
        guard !line.isRoad, let number = line.number else { return false }
        guard let own = rules.of(line, kind.onMap) else {
            return numbers[kind.onMap]?.isDrawnOnlyFurtherOut(number)
        }
        return own.values.reduce(GroundCount(), +).isDrawnOnlyFurtherOut(kind.onMap)
    }

    private static func isMeant(_ tag: String, by meanings: [String]) -> Bool {
        meanings.contains(tag) || meanings.contains("\(DeriveKeys.key(of: tag))=*")
    }
}
