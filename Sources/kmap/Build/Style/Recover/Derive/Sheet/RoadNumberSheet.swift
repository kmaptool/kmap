/// The roads without a claim, as few objects tell of a roundabout: each takes the number that drew most
/// of its own objects, with what is painted over that number. One that their map leaves out keeps its
/// number unless their TYP has a picture of another thing for it.
struct RoadNumberSheet {
    let rules: DefaultRuleBook
    let witnesses: RuleWitnesses
    let undrawn: UndrawnRules
    let ladders: SheetLadders
    var paint = TheirPaint(typDefined: [:])
    var typ: TypSource?

    private var roads: [DefaultRuleLine] {
        (rules.allLines(forKind: DefaultRuleBook.file(for: .line)) + rules.unopened(.line)).filter(\.isRoad)
    }

    /// - Parameter already: the rules that are rewritten or claimed.
    func lines(already: Set<String>) -> [String] {
        let file = DefaultRuleBook.file(for: .line)
        let roads = roads
        return roads.filter { !already.contains($0.text) }.flatMap { line in
            let isLeftOut = undrawn.isLeftOut(line, .line)
            guard let number = isLeftOut ? instead(of: line, among: roads) : drawn(line), !line.emits(number)
            else { return [String]() }
            let strokes =
                isLeftOut
                ? []
                : ladders.strokes(over: number, in: file).filter { !GarminStandard.routable($0.type) }
                    .map { SheetRuleText.banded(line, to: $0.type, resolutions: $0.resolutions) }
            let rule = line.continuation.map { [line.text, $0] } ?? [line.text]
            return ["@@ \(file)"] + rule.map { "- \($0)" }
                + SheetRuleText.keeping(line.replacement(to: number), under: strokes)
        }
    }

    /// The squares that their map leaves out are apart from the road: they are routed by a number that
    /// shows nothing, and go on to their areas where the sheet has a rule for them.
    func withoutSquares(in sheet: [String]) -> [String] {
        var sheet = SheetEntries(sheet)
        let roads = roads
        for line in roads where undrawn.leavesOutSquares(of: line) {
            guard let own = line.number else { continue }
            let number = look(own) == .picture ? unseen(like: line, among: roads) ?? own : own
            guard sheet.numbers(of: line) != [number], let entry = sheet.made(for: line) else { continue }
            let squares = DefaultRuleLine.narrowed(line.replacement(to: number), by: [RuleCondition.squaresOnly])
            sheet.narrow(from: entry, by: [RuleCondition.squaresAside])
            sheet.insert(sheet.drawsAreas(of: line) ? SheetRuleText.goingOn(squares) : squares, at: entry)
        }
        return sheet.rows
    }

    /// Fewer objects will do where the number of the rule is a picture of another thing.
    private func drawn(_ line: DefaultRuleLine) -> Int? {
        witnesses.roadNumber(of: line)
            ?? (isOfAnother(line) ? witnesses.roadNumber(of: line, fewest: DeriveThresholds.fewestWitnesses) : nil)
    }

    /// A road is routed though it is left out: by the number of those of its objects that are drawn, else
    /// by one of our roads that shows nothing in their TYP, else by one that the receiver draws.
    private func instead(of line: DefaultRuleLine, among roads: [DefaultRuleLine]) -> Int? {
        guard isOfAnother(line) else { return nil }
        return witnesses.ownRoadNumber(of: line) ?? unseen(like: line, among: roads)
    }

    /// One of our roads that shows nothing in their TYP, else one that the receiver draws.
    private func unseen(like line: DefaultRuleLine, among roads: [DefaultRuleLine]) -> Int? {
        // The receiver draws a road by its class.
        func rank(_ road: DefaultRuleLine) -> (Int, Int, Int)? {
            guard let number = road.number, GarminStandard.routable(number), look(number) != .picture else {
                return nil
            }
            let distance = abs((road.roadClass ?? 0) - (line.roadClass ?? 0))
            return (look(number) == .blank ? 0 : 1, distance, number)
        }
        return roads.compactMap(rank).min(by: <)?.2
    }

    private func isOfAnother(_ line: DefaultRuleLine) -> Bool {
        guard let number = line.number else { return false }
        return paint.covers(number, .line) && !paint.stands(number, .line) && look(number) == .picture
    }

    private func look(_ number: Int) -> TheirLook { TheirLook(.line, number, in: typ) }
}
