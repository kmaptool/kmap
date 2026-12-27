/// The entries of a sheet by the rules of ours that they replace.
struct SheetEntries {
    private(set) var rows: [String]

    init(_ rows: [String]) { self.rows = rows }

    /// The numbers that the rule draws by.
    func numbers(of line: DefaultRuleLine) -> Set<Int> {
        guard let entry = start(of: line) else { return line.number.map { [$0] } ?? [] }
        let drawn = rules(from: entry).filter { !SheetRuleText.isHidden($0) }
        return Set(drawn.compactMap { DefaultRuleLine(file: line.file, rule: $0)?.number })
    }

    /// The numbers that the rule draws by, and the zooms from the furthest to the closest.
    func bands(of line: DefaultRuleLine) -> [Int: ZoomBand] {
        let drawn =
            start(of: line).map { rules(from: $0).filter { !SheetRuleText.isHidden($0) } }
            ?? [line.continuation.map { [line.text, $0] } ?? [line.text]]
        return drawn.reduce(into: [:]) { bands, rule in
            guard let number = DefaultRuleLine(file: line.file, rule: rule)?.number,
                let band = SheetRuleText.band(of: rule)
            else { return }
            bands[number] = bands[number]?.joined(with: band) ?? band
        }
    }

    /// Whether a new rule for areas draws a meaning of the rule.
    func drawsAreas(of line: DefaultRuleLine) -> Bool {
        let areas = DefaultRuleBook.file(for: .area), meanings = Set(line.meanings)
        var file = ""
        return rows.contains { row in
            if row.hasPrefix("@@ ") { file = String(row.dropFirst(3)) }
            guard file == areas, row.hasPrefix("+ "), !SheetRuleText.isHidden([row]) else { return false }
            return DefaultRuleLine(file: file, text: String(row.dropFirst(2)))?.meanings.contains(
                where: meanings.contains
            )
                == true
        }
    }

    /// Where the new lines of the rule start.
    func start(of line: DefaultRuleLine) -> Int? {
        var file = ""
        for (at, row) in rows.enumerated() {
            if row.hasPrefix("@@ ") { file = String(row.dropFirst(3)) }
            if file == line.file, row == "- " + line.text { return at + (line.isSplit ? 2 : 1) }
        }
        return nil
    }

    /// The same, for a rule without an entry too: it gets one that changes nothing.
    mutating func made(for line: DefaultRuleLine) -> Int? {
        if start(of: line) == nil { rows += SheetRuleText.keptWhole(line) }
        return start(of: line)
    }

    /// Leaves the kinds out of the new lines, but for those that draw nothing.
    mutating func narrow(from entry: Int, without pairs: [String]) {
        let left = rules(from: entry)
            .compactMap { SheetRuleText.isHidden($0) ? $0 : DefaultRuleLine.without(pairs, $0) }.joined()
        rows.replaceSubrange(new(from: entry).indices, with: left.map { "+ " + $0 })
    }

    /// Asks more conditions of the new lines, but for those that draw nothing.
    mutating func narrow(from entry: Int, by conditions: [String]) {
        let narrowed = rules(from: entry)
            .flatMap { SheetRuleText.isHidden($0) ? $0 : DefaultRuleLine.narrowed($0, by: conditions) }
        rows.replaceSubrange(new(from: entry).indices, with: narrowed.map { "+ " + $0 })
    }

    mutating func insert(_ rule: [String], at entry: Int) {
        rows.insert(contentsOf: rule.map { "+ " + $0 }, at: entry)
    }

    private func rules(from entry: Int) -> [[String]] {
        RuleText.rules(in: new(from: entry).map { String($0.dropFirst(2)) })
    }

    private func new(from entry: Int) -> ArraySlice<String> { rows[entry...].prefix { $0.hasPrefix("+ ") } }
}
