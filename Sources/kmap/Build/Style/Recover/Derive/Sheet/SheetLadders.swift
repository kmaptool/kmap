/// How the rules on each number are painted over, for the rules that too few objects tell of.
struct SheetLadders {
    private typealias Look = (strokes: [SheetStroke], weight: Int, isOwn: Bool)

    /// By file and number.
    private var looks: [String: [Look]] = [:]

    /// - Parameter type: the number that the rule comes out with.
    mutating func note(_ line: DefaultRuleLine, on type: Int, _ strokes: [SheetStroke], weight: Int) {
        looks[Self.key(line.file, type), default: []].append((strokes, weight, line.emits(type)))
    }

    /// The strokes of the rule that most objects tell of, but for those that another well seen rule
    /// is without: these belong to objects, not to the number.
    /// - Parameter keptOnly: of the rules that keep their number.
    func strokes(over type: Int, in file: String, keptOnly: Bool = false) -> [SheetStroke] {
        let looks = (looks[Self.key(file, type)] ?? []).filter { !keptOnly || $0.isOwn }
        let telling = looks.filter { $0.weight >= DeriveThresholds.fewestOutright }
        let painted = looks.filter { !$0.strokes.isEmpty }
        guard let most = painted.map(\.weight).max(), let first = painted.first(where: { $0.weight == most })
        else { return [] }
        return first.strokes.filter { stroke in
            telling.allSatisfy { $0.strokes.contains { $0.type == stroke.type } }
        }
    }

    private static func key(_ file: String, _ type: Int) -> String { file + ":" + String(type, radix: 16) }
}
